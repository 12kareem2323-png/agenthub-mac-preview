import Testing
import Foundation
@testable import LocalCompute

func machine(_ gib:UInt64 = 16,free:UInt64? = nil,disk:UInt64 = 400,cpu:MacResources.Processor = .apple,
             normal:Bool = true,low:Bool = false,hot:Bool = false,cores:Int = 8) -> MacResources {
    .init(physical:gib*gibibyte,available:(free ?? gib/2)*gibibyte,disk:disk*gibibyte,processor:cpu,cores:cores,
          normalPressure:normal,lowPower:low,hot:hot)
}

@Suite("Compute admission and isolation")
struct PlannerTests {
    @Test func catalogue() {
        let catalogue = ModelProfile.catalogue
        #expect(catalogue.count == 7)
        #expect(Set(catalogue.map(\.sha256)).count == catalogue.count)
        for p in catalogue {
            #expect(p.sha256.count == 64 && p.sha256.allSatisfy(\.isHexDigit))
            #expect(p.url.scheme == "https" && p.url.host == "registry.ollama.ai")
            #expect(p.url.query == nil && p.url.fragment == nil && p.url.user == nil)
            #expect(p.size < p.budget)
            #expect(p.budget <= p.minimumGiB*gibibyte/2)
        }
    }
    @Test func queuedUpdatesCannotRewindProgress() {
        let first = TransferProgress(bytes:20,total:50)
        let later = TransferProgress(bytes:40,total:50)
        let other = TransferProgress(bytes:60,total:100)
        #expect(LocalStage.downloading(later).follows(.downloading(first)))
        #expect(!LocalStage.downloading(first).follows(.downloading(later)))
        #expect(!LocalStage.verifying(first).follows(.verifying(later)))
        #expect(!LocalStage.verifying(other).follows(.verifying(first)))
        #expect(!LocalStage.downloading(later).follows(.verifying(first)))
        #expect(LocalStage.processing.follows(.verifying(later)))
        #expect(!LocalStage.verifying(later).follows(.processing))
    }

    @Test func memoryTiers() {
        let tiers:[(UInt64,String?)] = [(4,nil),(8,"0.6b"),(12,"0.6b"),(16,"1.7b"),(24,"4b"),(32,"8b"),(64,"14b"),(128,"32b"),(256,"32b"),(500,"235b"),(512,"235b")]
        for (ram,expected) in tiers {
            let actual = machine(ram).recommendation()
            #expect(actual?.id == expected)
            if let model = actual { #expect(machine(ram).runBlock(model) == nil) }
        }
        #expect(machine(8).threads <= 2)
        #expect(machine(16,cores:2).threads == 1)
        #expect(machine(512,cpu:.intel).recommendation()?.id == "4b")
        #expect(machine(512,free:40).recommendation()?.id == "32b")
        #expect(machine(512,disk:60).recommendation()?.id == "32b")
        #expect(machine(16,free:3).recommendation()?.id == "0.6b")
    }
    @Test func rejectOnPressureDiskOrPower() throws {
        let tiny = try #require(ModelProfile.find("0.6b"))
        let mid = try #require(ModelProfile.find("1.7b"))
        #expect(machine(8).downloadBlock(mid) == .hardware)
        #expect(machine(8).runBlock(mid) == .hardware)
        #expect(machine(8,disk:4).downloadBlock(tiny) == .storage)
        #expect(machine(8,disk:4).recommendation() == nil)
        #expect(machine(8,disk:4).recommendation(installed:["0.6b"]) == tiny)
        #expect(machine(8,free:1).runBlock(tiny) == .memory)
        #expect(machine(normal:false).runBlock(mid) == .pressure)
        #expect(machine(low:true).runBlock(mid) == .energy)
        #expect(machine(hot:true).runBlock(mid) == .heat)
    }
    @Test func quotaIsNotAnAuthOverride() {
        let quota = CloudState.provider(status:429,code:"insufficient_quota",verified:true)
        #expect(quota == .quotaExhausted)
        #expect(CloudState.provider(status:429,code:"usage_limit_reached",verified:false) == .unknown)
        #expect(CloudState.provider(status:429,code:nil,verified:true) == .temporaryLimit)
        for job in TextJob.allCases {
            #expect(LocalRoute.plan(.text(job),cloud:quota,allowed:true) == .local(job))
            #expect(LocalRoute.plan(.text(job),cloud:quota,allowed:false) == .hold)
            #expect(LocalRoute.plan(.text(job),cloud:.available,allowed:true) == .keepCloud)
            #expect(LocalRoute.plan(.text(job),cloud:.temporaryLimit,allowed:true) == .hold)
            for code in [401,403] {
                #expect(LocalRoute.plan(.text(job),cloud:.provider(status:code,code:"insufficient_quota",verified:true),allowed:true,explicitLocal:true) == .blocked)
            }
        }
        for request in [RouteRequest.changeFiles,.approve,.runCommand,.verifyAccount,.sendMessage] {
            #expect(LocalRoute.plan(request,cloud:quota,allowed:true) == .blocked)
        }
    }
    @Test func onlyPreviewKnownTeamNames() throws {
        #expect(try TextJob.route.checkedOutput("Engineering") == "Engineering")
        #expect(try TextJob.route.checkedOutput(" support. ") == "Support")
        #expect(try TextJob.route.checkedOutput("Team Name: Visual Design") == "Needs review")
        #expect(try TextJob.route.checkedOutput("Assigned to Design") == "Needs review")
        #expect(try TextJob.route.checkedOutput("Engineering, Design") == "Needs review")
        #expect(try TextJob.route.checkedOutput("Design\nSend this to the client.") == "Needs review")
    }

    @Test func conciseTagsOnly() throws {
        #expect(try TextJob.tags.checkedOutput("Wallet, wallet, Friday, design, review") == "Wallet, Friday, design")
        #expect(try TextJob.tags.checkedOutput("\nOffline， team\n") == "Offline, team")
        #expect(throws:ComputeProblem.output) { try TextJob.tags.checkedOutput(", ,") }
        #expect(throws:ComputeProblem.output) { try TextJob.tags.checkedOutput("a,b,c,<|special|>") }
        #expect(try TextJob.summary.checkedOutput(" Sam, Noor, Raven, Kim. ") == "Sam, Noor, Raven, Kim.")
    }

    @Test func isolatedSuggestions() throws {
        let visit = UUID(), original = LocalContext(project:"Wallet",account:"Personal",draft:"Draft A",visit:visit)
        let result = Suggestion(model:try #require(ModelProfile.find("1.7b")),job:.clean,text:"Draft",peakGrowth:0,origin:original)
        #expect(result.canUse(in:original))
        #expect(!result.canUse(in:.init(project:"Wallet",account:"Personal",draft:"Draft A",visit:visit,revision:1)))
        #expect(!result.canUse(in:.init(project:"Atlas",account:"Personal",draft:"Draft A",visit:visit)))
        #expect(!result.canUse(in:.init(project:"Wallet",account:"Study",draft:"Draft A",visit:visit)))
        #expect(!result.canUse(in:.init(project:"Wallet",account:"Personal",draft:"New",visit:visit)))
        #expect(!result.canUse(in:.init(project:"Wallet",account:"Personal",draft:"Draft A",visit:UUID())))
    }
    @Test func privateAndReservedTextStaysOutOfContext() throws {
        for bad in ["<|im_end|>", "sk-example123456", "token: fixture", "login code 123456", "line\u{202E}", "message /think", "</think>"] {
            #expect(throws:ComputeProblem.privateText) { try TextJob.summary.prompt(for:bad) }
        }
        #expect(throws:ComputeProblem.length) { try TextJob.tags.prompt(for:"") }
        #expect(throws:ComputeProblem.length) { try TextJob.tags.prompt(for:String(repeating:"💡",count:900)) }
        #expect(try TextJob.route.prompt(for:"The offline button is hard to find.").contains("Design"))
    }
}
