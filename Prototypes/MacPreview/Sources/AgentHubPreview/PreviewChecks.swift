#if PREVIEW_QA
import AppKit
import SwiftUI
import DemoModel
import ChatLogin
import MobileUI

/// Separate test build. Captures only this app's own in-memory examples through its NSView.
/// Writes framed PNG bytes to the test driver. No files, screen capture grant or other apps.
@MainActor struct PreviewChecks {
    let window: NSWindow
    let studio: Studio

    func log(_ value: String) {
        FileHandle.standardError.write(Data((value + "\n").utf8))
    }

    func settle(_ ms: Int = 290) async {
        try? await Task.sleep(for: .milliseconds(ms))
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
    }

    func snap(_ name: String, sheet: Bool = false) {
        autoreleasepool {
            let target = sheet ? window.attachedSheet : window
            guard let view = target?.contentView else { log("MISSING \(name)"); return }
            view.layoutSubtreeIfNeeded()
            let rect = view.bounds
            guard let image = view.bitmapImageRepForCachingDisplay(in: rect) else { log("NO BITMAP"); return }
            view.cacheDisplay(in: rect, to: image)
            guard let png = image.representation(using: .png,properties: [:]) else { log("NO PNG"); return }
            let output = FileHandle.standardOutput
            output.write(Data("FRAME \(name) \(png.count)\n".utf8))
            output.write(png)
            log("Frame \(name) \(Int(rect.width))x\(Int(rect.height))")
        }
    }
    func run() async {
        studio.launch.loading = false
        if !CommandLine.arguments.contains("--device-lock") {
            studio.gate.fixtureResult(true)
            if CommandLine.arguments.contains("--account-clicks") {
                guard let delegate = NSApp.delegate as? PreviewDelegate else { require(false,"App delegate exists"); return }
                let original = window.contentView
                delegate.applicationDidBecomeActive(Notification(name:NSApplication.didBecomeActiveNotification))
                delegate.applicationWillResignActive(Notification(name:NSApplication.willResignActiveNotification))
                require(!delegate.testOpen && studio.gate.phase == .open && original === window.contentView,
                        "Activation alone cannot replace a layout fixture with an authenticated workspace")
            }
        }
        if CommandLine.arguments.contains("--local-lab") {
            await localChecks()
            return
        }
        if CommandLine.arguments.contains("--account-clicks") {
            await accountClicks()
            return
        }
        if CommandLine.arguments.contains("--companion") {
            await checkCompanion()
            return
        }
        if CommandLine.arguments.contains("--device-lock") {
            guard let delegate = NSApp.delegate as? PreviewDelegate else { require(false,"App delegate exists"); return }
            window.appearance = NSAppearance(named:.aqua)
            window.setContentSize(.init(width:1080,height:700))
            delegate.lockedFixture()
            await settle(390)
            require(studio.gate.phase == .locked && !delegate.testOpen,"Cold start keeps workspace hidden")
            snap("Locked")
            let privateCommands = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }.filter { $0.target === delegate } ?? []
            require(!privateCommands.isEmpty && privateCommands.allSatisfy { !delegate.validateMenuItem($0) },
                    "Block all private menu actions before authentication")
            studio.gate.fixtureResult(false)
            await settle()
            require(!delegate.testOpen && studio.gate.message != nil,"Refusal remains locked")
            snap("Declined")
            studio.gate.fixtureResult(true)
            await settle(560)
            require(delegate.testOpen && studio.gate.phase == .open,"Reveal workspace only after a successful fixture")
            studio.sheet = .accounts
            await settle(550)
            require(window.attachedSheet != nil,"Open account controls in test workspace")
            studio.editing.adding = true
            studio.editing.bulk = true
            studio.editing.name = "Personal\nSchool"
            await settle(300)
            delegate.applicationWillResignActive(Notification(name:NSApplication.willResignActiveNotification))
            await settle(500)
            require(window.attachedSheet == nil && studio.sheet == nil && !delegate.testOpen,"Switching apps covers the active sheet and locks")
            snap("BackgroundLock")
            studio.gate.fixtureResult(true)
            await settle(520)
            require(delegate.testOpen && window.attachedSheet != nil,"Authenticated return restores account controls")
            require(studio.editing.adding && studio.editing.name == "Personal\nSchool" && studio.launch.accounts.book.items.isEmpty,
                "Retain the account form without saving it")
            studio.sheet = nil
            await settle(520)
            require(studio.editing.name.isEmpty,"Closing a form releases its input")
            studio.sheet = .addShortcut
            await settle(600)
            await click(152,124,sheet:true)
            input("Garden project",sheet:true)
            await settle(380)
            require(studio.editing.title == "Garden project","Type into the project name field")
            delegate.applicationWillResignActive(Notification(name:NSApplication.willResignActiveNotification))
            await settle(510)
            require(window.attachedSheet == nil && studio.editing.title.isEmpty,"Hide the Finder form during app switch")
            studio.gate.fixtureResult(true)
            await settle(590)
            require(window.attachedSheet != nil && studio.editing.title == "Garden project" && studio.launch.entries.isEmpty,
                    "Continue the same project form after Finder without saving")
            snap("RestoredForm",sheet:true)
            delegate.lockWorkspace()
            await settle(490)
            require(studio.gate.phase == .locked && !delegate.testOpen,"Manual lock conceals workspace")
            studio.gate.fixtureResult(true)
            await settle(570)
            studio.sheet = nil
            await settle(550)
            studio.sheet = .companion
            await settle(620)
            studio.companion.showAccountsExample()
            await settle(690)
            require(window.attachedSheet?.attachedSheet != nil,"Open nested account controls from the device preview")
            delegate.shortIdleFixture()
            await settle(650)
            delegate.testActivity()
            await settle(680)
            require(delegate.testOpen,"In-app activity extends the idle deadline")
            await settle(1010)
            require(!delegate.testOpen && studio.gate.phase == .locked && window.attachedSheet == nil,
                    "Idle lock removes the nested private view")
            studio.gate.fixtureResult(true)
            await settle(550)
            require(delegate.testOpen && window.attachedSheet == nil,"Do not restore a pending reply when unlocking")
            require(privateCommands.contains(where:{ delegate.validateMenuItem($0) }),"Restore normal commands after unlocking")
            delegate.applicationDidHide(Notification(name:NSApplication.didHideNotification))
            await settle(430)
            require(!delegate.testOpen && studio.gate.phase == .locked,"Hiding the window locks it")
            require(privateCommands.allSatisfy { !delegate.validateMenuItem($0) },"Block private commands again after relocking")
            studio.gate.fixtureResult(true)
            await settle(500)
            studio.launch.timer.shortCheck()
            await settle(200)
            delegate.lockWorkspace()
            await settle(500)
            require(!delegate.testOpen && studio.launch.timer.presentInSystem,"Lock without cancelling the user's bounded keep-awake timer")
            await settle(2750)
            require(!studio.launch.timer.active && !studio.launch.timer.presentInSystem,"Release the timer on expiry even while locked")
            window.appearance = NSAppearance(named:.darkAqua)
            window.setContentSize(.init(width:830,height:560))
            await settle(350)
            snap("LockedDark")
            return
        }
        if CommandLine.arguments.contains("--check-login-access") {
            do {
                let ok = try await LoginService().verifyFixture()
                require(ok,"OpenAI discovery and public keys, loopback binding and isolated Keychain add/read/update")
            } catch { require(false,(error as? LoginProblem)?.localizedDescription ?? "Could not verify sign-in access") }
            return
        }
        if CommandLine.arguments.contains("--account-tour") {
            await accountTour()
            return
        }
        if CommandLine.arguments.contains("--project-names") {
            await projectNameChecks()
            return
        }
        if CommandLine.arguments.contains("--folder-batch") {
            await folderChecks()
            return
        }
        if CommandLine.arguments.contains("--launcher") {
            await launchChecks()
            return
        }
        if CommandLine.arguments.contains("--validate-import") {
            await studio.launch.start(importing:true)
            require(!studio.launch.importFailed && studio.launch.warning == nil && !studio.launch.offered.isEmpty,
                    "Review input accepted in memory")
            log("Count \(studio.launch.offered.count), folders \(studio.launch.offered.filter{$0.folder != nil}.count), chat links \(studio.launch.offered.filter{$0.thread != nil}.count)")
            return
        }
        if CommandLine.arguments.contains("--host") {
            window.appearance = NSAppearance(named:.aqua)
            window.setContentSize(.init(width:1260,height:817))
            await settle(510)
            snap("MacWelcome")
            let official = await CodexBridge.destination()
            log(official == nil ? "Receiver unavailable" : "PASS signed OpenAI receiver")
            require(!CodexBridge.verified(Bundle.main.bundleURL),"Reject another Mac app")
            let timer=studio.launch.timer
            timer.shortCheck()
            await settle(250)
            require(timer.presentInSystem && timer.active,"Actual bounded power assertion in the sandbox")
            await settle(3300)
            require(!timer.active && !timer.presentInSystem,"Timer expiry clears state")
            studio.navigate(.remote)
            await settle()
            snap("MacRemote")
            studio.navigate(.projects)
            studio.launch.usingExamples = true
            await settle()
            snap("MacList")
            studio.launch.task = .change
            await settle()
            snap("MacDraft")
            studio.launch.usingExamples = false
            studio.launch.offered = Launchpad.examples
            studio.sheet = .importList
            await settle(560)
            snap("FictionalReview",sheet:true)
            studio.sheet = nil
            await settle(540)
            studio.sheet = .addShortcut
            await settle(600)
            snap("AddShortcut",sheet:true)
            studio.sheet = nil
            await settle(540)
            studio.launch.offered.removeAll()
            window.appearance = NSAppearance(named:.darkAqua)
            await settle()
            snap("MacWelcomeDark")
            window.setContentSize(.init(width:830,height:560))
            studio.launch.usingExamples = true
            await settle()
            snap("MacSmallList")
            studio.navigate(.remote)
            await settle()
            snap("MacSmallRemote")
            log("HOST CHECKS COMPLETE")
            return
        }
        studio.navigate(.builder)
        if CommandLine.arguments.contains("--advanced") {
            window.appearance = NSAppearance(named:.aqua)
            window.setContentSize(NSSize(width:1260,height:817))
            await settle(530)
            await advanced()
            return
        }
        if CommandLine.arguments.contains("--exercise") {
            await exercise()
            return
        }
        window.appearance = NSAppearance(named: .aqua)
        window.setContentSize(.init(width:1260,height:817))
        await settle(530)
        snap("Start")
        studio.navigate(.compare)
        studio.textCheck.earlier = (try? Starter.everyday.instructions(for: "codex", including: [.originals,.secrets])) ?? ""
        studio.textCheck.later = (try? Starter.code.instructions(for: "codex", including: [.originals,.secrets,.plain])) ?? ""
        await settle()
        snap("Compare")
        studio.comparison = try? studio.textCheck.review()
        await settle()
        snap("Compared")
        studio.navigate(.servers)
        await settle()
        snap("Servers")
        studio.review(.toggle("files:codex"))
        await settle(530)
        snap("Review",sheet:true)
        if case .review(let plan) = studio.sheet { studio.apply(plan,approved: []) }
        await settle(510)
        studio.navigate(.activity)
        await settle()
        snap("History")
        studio.message = nil
        for (area,label) in [(Area.rules,"Rules"),(.master,"Master"),(.folders,"Folders"),(.phone,"Phone")] {
            studio.navigate(area)
            await settle()
            snap(label)
        }
        studio.deviceIsTablet = true
        await settle()
        snap("Tablet")
        studio.navigate(.master)
        studio.reviewEditor()
        await settle(620)
        snap("Export",sheet:true)
        studio.sheet = nil
        await settle(425)
        window.appearance = NSAppearance(named: .darkAqua)
        window.setContentSize(.init(width:1100,height:680))
        studio.navigate(.builder)
        await settle()
        snap("Dark")
        studio.navigate(.servers)
        await settle()
        snap("DarkServers")
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(.init(width:830,height:560))
        studio.deviceIsTablet = false
        for (area,label) in [(Area.builder,"Small"),(.compare,"SmallCompare"),(.servers,"SmallServers"),(.rules,"SmallRules"),
                             (.master,"SmallMaster"),(.phone,"SmallPhone")] {
            studio.navigate(area)
            await settle()
            snap(label)
        }
        window.setContentSize(.init(width:935,height:630))
        studio.navigate(.servers)
        await settle()
        snap("Tight")
        studio.sheet = .commands
        await settle(490)
        snap("Commands",sheet:true)
        studio.sheet = nil
        await settle(410)
        log("FINISHED")
    }
}
#endif

#if PREVIEW_QA
/// Let the test host measure its entire content, even when a simulated
/// portrait tablet is taller than the Mac's usable screen.
@MainActor final class LayoutFixtureWindow:NSWindow {
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?) -> NSRect {
        frameRect
    }
}
#endif
