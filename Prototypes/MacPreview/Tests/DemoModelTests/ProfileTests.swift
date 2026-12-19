import Testing
import Foundation
import CryptoKit
@testable import DemoModel

@Suite("Project identities")
struct ProfileTests {
    @Test func safeNameList() throws {
        let names = try AccountLabel.parse("Home | Family\r\nStudy | Lab\nالعربية\n")
        #expect(names.map(\.caption) == ["Home · Family","Study · Lab","العربية"])
        for bad in ["","A|B|C","user@example.com","sk-fixture1234567890","Password: test","asdf\u{202e}ghi","A\u{0}b","Bearer value","https://example.org", String(repeating:"a",count:37)] {
            #expect(throws:ProfileIssue.self) { try AccountLabel.parse(bad) }
        }
        #expect(throws:ProfileIssue.self) { try ProfileBook().changing(.add(AccountLabel.parse("Desk\nDESK"))) }
        #expect(throws:ProfileIssue.self) { try AccountLabel.parse(String(repeating:"A\n",count:33)) }
    }
    @Test func perProjectOnly() throws {
        let names = try AccountLabel.parse("First\nSecond")
        let a = try ProjectLink(label:"App",folder:"/Users/demo/Work/Workspace")
        let b = try ProjectLink(label:"Same path",folder:a.folder,thread:UUID())
        let book = try ProfileBook().changing(.add(names)).changing(.select(names[0].id,nil))
            .changing(.select(names[1].id,a))
        #expect(book.active(a) == names[1].id)
        #expect(book.active(b) == names[0].id)
        let both = try book.changing(.select(names[0].id,a)).changing(.select(names[1].id,a))
        #expect(both.routing.directoryRules.first?.accountIDs == [names[1].id,names[0].id])
        let removed = try both.changing(.remove(names[1].id))
        #expect(removed.active(a) == nil)
        #expect(try removed.changing(.inherit(a)).active(a) == names[0].id)
        #expect(throws:ProfileIssue.self) { try book.changing(.select(UUID(),a)) }
        #expect(try book.changing(.select(nil,b)).active(b) == nil)
        #expect(try book.changing(.rename(.init(id:names[1].id,name:"Renamed"))).active(a) == names[1].id)
    }
    @Test func bulkNamesCannotStoreRecoveryWordsOrCodes() throws {
        let words = "one two three four five six seven eight nine ten eleven twelve"
        for input in [words.replacingOccurrences(of:" ",with:"\n"), words.replacingOccurrences(of:" ",with:"\r\n"),
                      "Design\nlogin code 123456", "Finance | Verification code 123456", "Login code\n123456"] {
            #expect(throws:ProfileIssue.self) { try AccountLabel.parse(input) }
        }
        #expect(throws:ProfileIssue.self) { try AccountLabel(name:"Login code 123456") }
        #expect(try AccountLabel.parse("Research | Team 1\nStudy | Lab 3").count == 2)
    }

    @Test func equivalentProjectNamesShareAnAccountAcrossLegacySpellings() throws {
        let names = try AccountLabel.parse("Personal\nWork")
        let path = "/Users/demo/Projects/Caf\u{00e9}"
        let oldPath = path.decomposedStringWithCanonicalMapping
        let a = try ProjectLink(label:"One",folder:path)
        let b = try ProjectLink(label:"Two",folder:oldPath)
        let other = try ProjectLink(label:"Other",folder:path,thread:UUID())
        #expect(a.sharesAccountRoute(with:b) && !a.sharesAccountRoute(with:other))
        #expect(a.routeKey == b.routeKey)
        try ProjectLink.validate([a,b,other])
        let book = try ProfileBook().changing(.add(names)).changing(.select(names[0].id,nil)).changing(.select(names[1].id,b))
        #expect(book.active(a) == names[1].id && book.active(b) == names[1].id)
        #expect(book.active(other) == names[0].id && !book.hasAccountRule(for:other))
        let oldRule = DirectoryAccountRule(id:UUID(),directory:Self.legacyKey(oldPath),accountIDs:[names[1].id])
        let old = try Self.legacyBook(names,[oldRule])
        #expect(old.active(a) == names[1].id && old.hasAccountRule(for:a))
        let switched = try old.changing(.select(names[0].id,a))
        #expect(switched.active(b) == names[0].id)
        #expect(switched.routing.directoryRules.map(\.id) == [oldRule.id])
        #expect(switched.routing.directoryRules.map(\.directory) == [oldRule.directory])
        let none = try old.changing(.select(nil,a))
        #expect(none.active(b) == nil && none.hasAccountRule(for:b))
        #expect(try none.changing(.inherit(a)).active(b) == names[0].id)
    }

    @Test func contradictoryLegacyRoutesNeedAnExplicitChoice() throws {
        let names = try AccountLabel.parse("Personal\nWork")
        let path = "/Users/demo/Projects/Caf\u{00e9}"
        let oldPath = path.decomposedStringWithCanonicalMapping
        let a = try ProjectLink(label:"One",folder:path)
        let b = try ProjectLink(label:"Two",folder:oldPath)
        for alternative in [[names[0].id],[]] {
            let rules = [DirectoryAccountRule(id:UUID(),directory:Self.legacyKey(path),accountIDs:[names[1].id]),
                         DirectoryAccountRule(id:UUID(),directory:Self.legacyKey(oldPath),accountIDs:alternative)]
            let book = try Self.legacyBook(names,rules)
            #expect(book.hasRoutingConflict(for:a) && book.hasRoutingConflict(for:b))
            #expect(book.active(a) == nil && book.active(b) == nil)
            let selected = try book.changing(.select(names[1].id,b))
            #expect(!selected.hasRoutingConflict(for:a) && selected.active(a) == names[1].id)
            #expect(selected.routing.directoryRules.map(\.id) == rules.map(\.id))
            let reset = try book.changing(.inherit(a))
            #expect(!reset.hasAccountRule(for:b) && reset.active(b) == names[0].id)
        }
    }
    private static func legacyKey(_ folder:String) -> String {
        SHA256.hash(data:Data((folder + "\u{0}").utf8)).map { String(format:"%02x",$0) }.joined()
    }
    private static func legacyBook(_ names:[AccountLabel],_ rules:[DirectoryAccountRule]) throws -> ProfileBook {
        struct Stored:Codable {
            let items:[AccountLabel]
            let routing:AccountRoutingConfiguration
        }
        let stored = Stored(items:names,routing:.init(defaultAccountIDs:[names[0].id],directoryRules:rules))
        let book = try JSONDecoder().decode(ProfileBook.self,from:JSONEncoder().encode(stored))
        try book.validate()
        return book
    }
    @Test func privacyAndCompactMenu() throws {
        let names = try AccountLabel.parse("Home\nStudy\nTesting\nStudio\nWorkshop")
        let masked = CodexAccountSwitcherLabeling.labels(for:names,hidePersonalInfo:true)
        #expect(masked == CodexAccountSwitcherLabeling.labels(for:Array(names.reversed()),hidePersonalInfo:true))
        #expect(Set(masked.values).count == 5 && masked.values.allSatisfy { $0.starts(with:"Account ") })
        let plan = AccountMenuLayoutPlanner.plan(accounts:names,selected:names[3].id,expanded:false)
        #expect(plan.first == .card(names[3].id))
        #expect(plan.last == .collapsed(count:2))
        #expect(AccountMenuLayoutPlanner.plan(accounts:names,selected:nil,expanded:true).count == 6)
    }
    @Test func independentAccountStore() async throws {
        let directory = URL.temporaryDirectory.appending(path:"agenthub-fixture-" + UUID().uuidString)
        let vault = ProfileVault(testDirectory:directory)
        let other = ProfileVault(testDirectory:directory)
        let project = try ProjectLink(label:"Private",folder:"/Users/example/Code/Client")
        let name = try AccountLabel(name:"School")
        let book = try ProfileBook().changing(.add([name])).changing(.select(name.id,project))
        let proposal = try ProfileChangeSet(before:.empty,after:book)
        #expect(try await vault.load() == .empty)
        let saved = try await vault.approve(proposal)
        #expect(try await other.load().book.active(project) == name.id)
        await #expect(throws:ProfileIssue.self) { try await other.approve(proposal) }
        let url = directory.appending(path:"Accounts.json")
        let raw = try String(contentsOf:url,encoding:.utf8)
        for blocked in ["/Users","Client","Private","email","access_token","client_id","id_token","refresh_token"] {
            #expect(!raw.contains(blocked))
        }
        let attributes = try FileManager.default.attributesOfItem(atPath:url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
        #expect(try await ShortcutVault(testDirectory:directory).snapshot() == .empty)
        let undo = try ProfileChangeSet(before:saved,after:saved.previous!,undo:true)
        #expect(try await vault.approve(undo).book.items.isEmpty)
    }
}
