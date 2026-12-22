import XCTest

/// Only the synthetic practice app is launched here. Exercise UIKit's real
/// focus, keyboard, controls, safe areas and presentation at simulator sizes.
@MainActor final class LayoutChecks:XCTestCase {
    private let app = XCUIApplication()

    private func begin(large:Bool = false,night:Bool = false,practice:Bool = true,scan:String? = nil) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        if large {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXL"]
        }
        if night { app.launchArguments.append("--night") }
        if let scan { app.launchArguments.append(scan) }
        app.launch()
        XCTAssertTrue(app.buttons["inbox.account"].waitForExistence(timeout:12))
        if practice { tap("tab.Practice") }
    }
    private func frame(_ label:String) {
        // Wait for modal presentations and rotations before capturing the simulator.
        let screen = XCUIScreen.main
        if label == "Landscape" || label == "PrivateLandscape" {
            XCTAssertTrue(XCUIDevice.shared.orientation.isLandscape)
            let stop = Date(timeIntervalSinceNow:6)
            while app.frame.width <= app.frame.height && Date() < stop {
                RunLoop.current.run(until:Date(timeIntervalSinceNow:0.20))
            }
            XCTAssertGreaterThan(app.frame.width,app.frame.height,"Wait for the landscape application frame")
        }
        RunLoop.current.run(until:Date(timeIntervalSinceNow:0.5))
        let file = XCTAttachment(screenshot:screen.screenshot())
        file.name = label
        file.lifetime = .keepAlways
        add(file)
    }
    private func get(_ name:String) -> XCUIElement {
        app.descendants(matching:.any).matching(identifier:name).firstMatch
    }
    private func tap(_ name:String,scroll:Bool = false) {
        let button = get(name)
        XCTAssertTrue(button.waitForExistence(timeout:5),name)
        if scroll {
            for _ in 0..<3 where !button.isHittable { app.swipeUp() }
        }
        let deadline = Date(timeIntervalSinceNow:5)
        while !button.isHittable && Date() < deadline { RunLoop.current.run(until:Date(timeIntervalSinceNow:0.15)) }
        XCTAssertTrue(button.isHittable,name)
        button.tap()
    }
    private func button(_ label:String) {
        let b = app.buttons[label].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout:4),label)
        b.tap()
    }

    // XCTest temporarily hides the software keyboard while injecting text.
    // A hittable button can move hundreds of points between lookup and tap.
    // Wait for stable geometry, then tap once and require both controls to leave.
    private func dismissKeyboard(_ id:String) {
        let control = get(id)
        XCTAssertTrue(control.waitForExistence(timeout:6),id)
        let keyboard = app.keyboards.firstMatch
        let onScreen = keyboard.waitForExistence(timeout:4)
        let deadline = Date(timeIntervalSinceNow:6)
        var previous = CGRect.null
        var stable = false
        repeat {
            let bounds = control.frame
            let clear = !onScreen || (keyboard.exists && bounds.maxY <= keyboard.frame.minY + 2)
            if bounds == previous, !bounds.isEmpty, clear, control.isHittable {
                stable = true
                break
            }
            previous = bounds
            RunLoop.current.run(until:Date(timeIntervalSinceNow:0.35))
        } while Date() < deadline
        XCTAssertTrue(stable,"Keyboard dismissal must be visible and stationary")
        control.tap()
        XCTAssertTrue(control.waitForNonExistence(timeout:6),id)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout:7))
    }

    private func saveNamesAfterTyping() {
        let add = get("projects.save")
        XCTAssertTrue(add.waitForExistence(timeout:6))
        XCTAssertTrue(add.isEnabled)
        // The simulator can finish typing before its software keyboard appears.
        // Use the app's keyboard control, then wait for its moving footer to settle.
        if get("projects.keyboard").exists {
            dismissKeyboard("projects.keyboard")
        }
        tap("projects.save")
    }

    func testRememberNamesBetweenLaunches() {
        begin(practice:false)
        tap("home.memory",scroll:true)
        XCTAssertTrue(get("names.remember").waitForExistence(timeout:6))
        XCTAssertTrue(get("names.status").label.contains("until you quit"))
        frame("SaveOff")
        tap("names.remember")
        button("Cancel")
        XCTAssertTrue(get("names.status").label.contains("until you quit"))
        tap("names.remember")
        button("Remember names")
        XCTAssertTrue(get("names.status").wait(for:\.label,toEqual:"Names are saved on this device. Drafts clear when you quit.",timeout:10))
        frame("SaveOn")
        tap("account.begin")
        tap("account.names",scroll:true)
        get("account.names").typeText("Design")
        tap("account.add")
        tap("home.add")
        tap("projects.names")
        get("projects.names").typeText("Studio\nTrip Planner")
        saveNamesAfterTyping()
        tap("home.project.2")
        tap("compose.input",scroll:true)
        get("compose.input").typeText("This test sentence must stay temporary.")
        tap("compose.close")
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:6))
        XCTAssertTrue(get("home.memory").label.contains("Names are saved"))
        frame("RememberProject")
        // Relaunch just this isolated fixture, which holds synthetic labels.
        app.terminate()
        begin(practice:false)
        XCTAssertFalse(get("home.project.2").exists)
        tap("inbox.account")
        tap("account.2",scroll:true)
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:7))
        XCTAssertTrue(get("home.project.2").label.contains("Trip Planner"))
        XCTAssertFalse(get("home.project.2").label.contains("Draft"))
        frame("NamesRestored")
        tap("home.project.2")
        XCTAssertTrue(get("compose.review").waitForExistence(timeout:6))
        XCTAssertFalse(get("compose.review").isEnabled)
        tap("compose.close")
        tap("inbox.account")
        tap("names.remember")
        button("Cancel")
        XCTAssertTrue(get("names.status").label.contains("Names are saved"))
        tap("names.remember")
        button("Forget saved names")
        XCTAssertTrue(get("names.status").wait(for:\.label,toEqual:"Names and drafts stay here until you quit AgentHub.",timeout:10))
        tap("account.2",scroll:true)
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:6))
        app.terminate()
        begin(practice:false)
        tap("inbox.account")
        XCTAssertTrue(get("names.remember").waitForExistence(timeout:6))
        XCTAssertFalse(get("account.2").exists)
        XCTAssertTrue(get("names.status").label.contains("until you quit"))
    }

    func testPrivateNamesAndLandscapeHome() {
        begin(practice:false)
        tap("home.add")
        tap("projects.names")
        get("projects.names").typeText("Atlas\nBooks\nGarden")
        saveNamesAfterTyping()
        tap("home.search")
        get("home.search").typeText("atlas")
        XCTAssertFalse(get("home.project.2").exists)
        tap("inbox.account")
        tap("account.hide")
        tap("account.0",scroll:true)
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:7))
        XCTAssertFalse(get("home.add").exists)
        XCTAssertFalse(get("home.project.1").label.contains("Atlas"))
        XCTAssertTrue(get("home.project.1").label.contains("Project 1"))
        XCTAssertFalse((get("home.search").value as? String)?.contains("atlas") == true)
        tap("home.search")
        get("home.search").typeText("atlas")
        XCTAssertFalse(get("home.project.1").exists)
        tap("home.reset")
        tap("home.project.1")
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:7))
        XCTAssertFalse((get("compose.projects").value as? String)?.contains("Atlas") == true)
        tap("compose.close")
        XCTAssertTrue(get("home.project.1").waitForExistence(timeout:7))
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(get("tab.Compose").waitForExistence(timeout:7))
        frame("PrivateLandscape")
        XCTAssertGreaterThan(app.frame.width,app.frame.height)
        XCTAssertTrue(get("tab.Compose").isHittable)
    }

    func testLargeProjectLanding() {
        begin(large:true,night:true,practice:false)
        frame("LargeHome")
        let addProjects = get("home.add")
        XCTAssertTrue(addProjects.isHittable)
        XCTAssertGreaterThanOrEqual(addProjects.frame.height,44)
        XCTAssertLessThanOrEqual(addProjects.frame.maxY,get("tab.Compose").frame.minY,
                                 "The entire action must start above the bottom bar")
        tap("home.add")
        XCTAssertTrue(get("projects.scan").waitForExistence(timeout:7))
        frame("LargeAdd")
        tap("projects.names",scroll:true)
        let field = get("projects.names")
        field.typeText("Accessibility Lab\nOffline Team")
        saveNamesAfterTyping()
        XCTAssertTrue(get("home.project.1").waitForExistence(timeout:7))
        frame("LargeProjects")
        XCTAssertGreaterThanOrEqual(get("home.project.1").frame.height,44)
        tap("home.project.1",scroll:true)
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:7))
        XCTAssertTrue((get("compose.projects").value as? String)?.contains("Accessibility") == true)
    }

    func testReviewScannedNames() {
        begin(practice:false,scan:"--sample-code")
        tap("home.add")
        frame("ScanEntry")
        tap("projects.scan")
        XCTAssertTrue(get("projects.scanned").waitForExistence(timeout:8))
        XCTAssertTrue(get("projects.save").isEnabled)
        XCTAssertTrue((get("projects.names").value as? String)?.contains("Beacon API") == true)
        XCTAssertFalse(get("home.project.1").exists)
        frame("ScanReview")
        tap("projects.close")
        XCTAssertTrue(get("home.add").waitForExistence(timeout:6))
        XCTAssertFalse(get("home.project.1").exists)
        tap("home.add")
        tap("projects.scan")
        XCTAssertTrue(get("projects.scanned").waitForExistence(timeout:8))
        tap("projects.save")
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:7))
        XCTAssertTrue(get("home.project.2").label.contains("Beacon API"))
        tap("home.add")
        tap("projects.scan")
        XCTAssertTrue(get("scan.message").waitForExistence(timeout:7))
        XCTAssertTrue(get("scan.message").label.contains("repeats"))
        tap("scan.manual")
        XCTAssertTrue(get("projects.save").waitForExistence(timeout:7))
        XCTAssertFalse(get("projects.save").isEnabled)
    }

    func testForeignCodeNeverAppears() {
        begin(practice:false,scan:"--other-code")
        tap("home.add")
        tap("projects.scan")
        XCTAssertTrue(get("scan.message").waitForExistence(timeout:7))
        XCTAssertTrue(get("scan.message").label.contains("Sign-in codes"))
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format:"label CONTAINS 'example.org'")).firstMatch.exists)
        frame("ForeignCode")
        tap("scan.cancel")
        XCTAssertTrue(get("projects.save").waitForExistence(timeout:7))
        XCTAssertFalse(get("projects.save").isEnabled)
        XCTAssertFalse((get("projects.names").value as? String)?.contains("example.org") == true)
    }

    func testNoCameraManualFallback() {
        begin(night:true,practice:false)
        tap("home.add")
        tap("projects.scan")
        XCTAssertTrue(get("scan.message").waitForExistence(timeout:8))
        frame("ScanFallback")
        tap("scan.manual")
        tap("projects.names")
        get("projects.names").typeText("Travel")
        XCTAssertFalse(get("projects.scan").exists)
        saveNamesAfterTyping()
        XCTAssertTrue(get("home.project.1").waitForExistence(timeout:6))
        XCTAssertTrue(get("home.project.1").label.contains("Travel"))
    }

    func testProjectHomeAcrossAccounts() {
        begin(practice:false)
        XCTAssertFalse(get("inbox.wallet").exists)
        XCTAssertTrue(get("home.add").isHittable)
        frame("ProjectHome")
        tap("home.add")
        tap("projects.names")
        get("projects.names").typeText("Wallet\nBeacon\nField Notes\nRecipe Book")
        saveNamesAfterTyping()
        for i in 1...4 { XCTAssertTrue(get("home.project.\(i)").waitForExistence(timeout:8)) }
        frame("MyProjects")
        tap("home.project.2")
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:6))
        XCTAssertTrue((get("compose.projects").value as? String)?.contains("Beacon") == true)
        tap("compose.input")
        get("compose.input").typeText("Check my changes")
        tap("compose.close")
        XCTAssertTrue(get("home.project.2").waitForExistence(timeout:6))
        frame("HomeWithDraft")
        tap("inbox.account")
        tap("account.1")
        XCTAssertTrue(get("home.add").waitForExistence(timeout:6))
        XCTAssertFalse(get("home.project.1").exists)
        tap("inbox.account")
        tap("account.0")
        tap("home.search")
        get("home.search").typeText("bea")
        XCTAssertTrue(get("home.project.2").exists)
        XCTAssertFalse(get("home.project.1").exists)
        frame("FindProject")
        tap("home.project.2")
        XCTAssertTrue(get("compose.review").waitForExistence(timeout:6))
        XCTAssertTrue(get("compose.review").isEnabled)
        tap("compose.close")
        tap("tab.Practice")
        XCTAssertTrue(get("inbox.wallet").waitForExistence(timeout:6))
        tap("inbox.projects")
        XCTAssertTrue(get("home.project.1").waitForExistence(timeout:6))
    }

    func testReplyAndSwitch() {
        begin()
        frame("Inbox")
        tap("inbox.density")
        frame("Compact")
        tap("inbox.density")
        tap("inbox.wallet")
        let review = get("reply.review")
        XCTAssertTrue(review.waitForExistence(timeout:4))
        XCTAssertFalse(review.isEnabled)
        XCTAssertGreaterThanOrEqual(review.frame.height,44)
        frame("Conversation")
        if get("inbox.focus").exists {
            tap("inbox.focus")
            frame("Focus")
            tap("inbox.focus")
        }
        button("Show the total first")
        XCTAssertTrue(review.isEnabled)
        frame("Draft")
        tap("reply.review")
        XCTAssertTrue(get("reply.save").waitForExistence(timeout:5))
        frame("Review")
        tap("reply.save",scroll:true)
        XCTAssertTrue(get("reply.undo").waitForExistence(timeout:5))
        frame("Saved")
        tap("reply.undo")
        XCTAssertTrue(get("reply.review").waitForExistence(timeout:4))
        tap("inbox.account")
        frame("Accounts")
        tap("account.1")
        XCTAssertTrue(get("inbox.wallet").waitForExistence(timeout:5))
        XCTAssertFalse(review.exists)
        tap("inbox.wallet")
        XCTAssertTrue(review.waitForExistence(timeout:5))
        XCTAssertFalse(review.isEnabled)
        tap("inbox.account")
        tap("account.0")
        XCTAssertTrue(review.waitForExistence(timeout:5))
        XCTAssertTrue(review.isEnabled)
        tap("reply.inbox")
        tap("tab.Setup")
        XCTAssertTrue(app.staticTexts["Connect your Mac"].waitForExistence(timeout:5))
        frame("Setup")
    }

    func testMyQueueAndDraftRecovery() {
        begin()
        let shortcut = get("tab.MyQueue")
        XCTAssertTrue(shortcut.waitForExistence(timeout:5))
        XCTAssertGreaterThanOrEqual(shortcut.frame.height,44)
        XCTAssertGreaterThanOrEqual(shortcut.frame.width,44)
        XCTAssertEqual(shortcut.value as? String,"1")
        tap("tab.MyQueue")
        XCTAssertTrue(get("inbox.wallet").waitForExistence(timeout:4))
        XCTAssertFalse(get("inbox.atlas").exists)
        XCTAssertFalse(get("inbox.beacon").exists)
        frame("MyQueue")
        tap("inbox.wallet")
        button("Show the total first")
        tap("reply.inbox")
        tap("filter.status")
        button("Replied")
        XCTAssertFalse(get("inbox.wallet").exists)
        tap("tab.Drafts")
        tap("draft.open.wallet")
        XCTAssertTrue(get("reply.review").waitForExistence(timeout:5))
        XCTAssertTrue(get("reply.review").isEnabled)
        tap("reply.inbox")
        XCTAssertTrue(get("inbox.wallet").waitForExistence(timeout:5))
        XCTAssertTrue(get("inbox.atlas").exists)
        frame("RestoredQueue")
        tap("inbox.account")
        tap("account.1")
        tap("tab.Drafts")
        XCTAssertTrue(get("drafts.empty").waitForExistence(timeout:5))
        XCTAssertFalse(get("draft.open.wallet").exists)
    }

    func testTeamHandoffAndKeyboard() {
        begin()
        tap("inbox.wallet")
        tap("reply.assign")
        button("Sam")
        frame("ReviewHandoff")
        tap("reply.commitTeam",scroll:true)
        XCTAssertTrue(get("reply.undoTeam").waitForExistence(timeout:5))
        frame("WithSam")
        tap("reply.undoTeam")
        tap("reply.input",scroll:true)
        let text = get("reply.input")
        text.typeText("Please show both balances")
        XCTAssertTrue(get("reply.keyboard").waitForExistence(timeout:5))
        XCTAssertTrue(get("reply.review").isHittable)
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(get("reply.review").frame.maxY,app.keyboards.firstMatch.frame.minY + 2)
        }
        frame("Keyboard")
        XCTAssertLessThanOrEqual(text.frame.maxY,get("reply.review").frame.minY + 1,
                                 "The reply editor must end above the action bar")
        dismissKeyboard("reply.keyboard")
        tap("reply.review")
        XCTAssertTrue(app.staticTexts["Please show both balances"].waitForExistence(timeout:4))
        button("Keep editing")
        XCTAssertTrue(get("reply.inbox").waitForExistence(timeout:6))
        tap("reply.inbox")
        tap("tab.Drafts")
        tap("draft.open.wallet")
        XCTAssertTrue(get("reply.review").waitForExistence(timeout:5))
        XCTAssertTrue(get("reply.review").isEnabled)
        tap("reply.inbox")
        tap("tab.Drafts")
        XCTAssertTrue(get("draft.open.wallet").waitForExistence(timeout:5))
        frame("Drafts")
        tap("draft.discard.wallet")
        button("Keep")
        XCTAssertTrue(get("draft.open.wallet").waitForExistence(timeout:5))
    }

    func testRequestComposeAndCopy() {
        begin(practice:false)
        tap("tab.Compose")
        let review = get("compose.review")
        XCTAssertTrue(review.waitForExistence(timeout:6))
        XCTAssertFalse(review.isEnabled)
        frame("Compose")
        tap("compose.Change")
        tap("compose.input",scroll:true)
        let input = get("compose.input")
        let text = "Show the available balance first and keep the total visible."
        input.typeText(text)
        XCTAssertTrue(review.isEnabled && review.isHittable)
        XCTAssertGreaterThanOrEqual(review.frame.height,44)
        frame("ComposeKeyboard")
        XCTAssertLessThanOrEqual(input.frame.maxY,review.frame.minY + 1)
        tap("compose.review")
        let preview = get("compose.text")
        XCTAssertTrue(preview.waitForExistence(timeout:6))
        XCTAssertTrue(preview.label.hasPrefix(text + "\n\n"))
        XCTAssertTrue(preview.label.contains("wait for my approval"))
        XCTAssertFalse(preview.label.contains("Personal"))
        frame("ComposeReview")
        tap("compose.edit")
        XCTAssertTrue(review.waitForExistence(timeout:6))
        XCTAssertTrue(review.isEnabled)
        frame("ComposeReady")
        tap("compose.review")
        tap("compose.copy",scroll:true)
        XCTAssertTrue(get("compose.copied").waitForExistence(timeout:6))
        frame("ComposeDone")
        tap("compose.done")
        tap("inbox.account")
        tap("account.1")
        tap("tab.Compose")
        XCTAssertTrue(review.waitForExistence(timeout:6))
        XCTAssertFalse(review.isEnabled)
        XCTAssertFalse(get("compose.copy").exists)
        tap("compose.close")
        tap("inbox.account")
        tap("account.0")
        tap("tab.Drafts")
        tap("drafts.request")
        XCTAssertTrue(review.waitForExistence(timeout:6))
        XCTAssertTrue(review.isEnabled)
        XCTAssertFalse(get("compose.copy").exists)
        tap("compose.clear")
        button("Keep writing")
        XCTAssertTrue(review.isEnabled)
        tap("compose.clear")
        button("Clear")
        XCTAssertFalse(review.isEnabled)
    }

    func testSwitchProjectAndReturnToDraft() {
        begin(practice:false)
        tap("tab.Compose")
        tap("compose.projects")
        tap("projects.add")
        tap("projects.names")
        get("projects.names").typeText("Wallet\nBeacon")
        let save = get("projects.save")
        XCTAssertTrue(save.waitForExistence(timeout:6))
        XCTAssertTrue(save.isEnabled && save.isHittable)
        XCTAssertGreaterThanOrEqual(save.frame.height,44)
        frame("AddProjects")
        save.tap()
        let chooser = get("compose.projects")
        XCTAssertTrue(chooser.waitForExistence(timeout:6))
        XCTAssertTrue((chooser.value as? String)?.contains("Wallet") == true)
        tap("compose.Improve",scroll:true)
        tap("compose.input",scroll:true)
        get("compose.input").typeText("Show the balance first.")
        dismissKeyboard("compose.keyboard")
        tap("compose.projects")
        XCTAssertTrue(get("projects.row.2").waitForExistence(timeout:5))
        frame("ProjectList")
        tap("projects.row.2")
        XCTAssertTrue(chooser.waitForExistence(timeout:6))
        XCTAssertTrue((chooser.value as? String)?.contains("Beacon") == true)
        XCTAssertFalse(get("compose.review").isEnabled)
        tap("compose.input",scroll:true)
        get("compose.input").typeText("Explain the home screen.")
        tap("compose.close")
        tap("tab.Drafts")
        XCTAssertTrue(get("drafts.project.1").waitForExistence(timeout:6))
        XCTAssertTrue(get("drafts.project.2").exists)
        frame("ProjectDrafts")
        tap("drafts.project.1")
        XCTAssertTrue(chooser.waitForExistence(timeout:6))
        XCTAssertTrue((chooser.value as? String)?.contains("Wallet") == true)
        XCTAssertTrue(get("compose.Improve").isSelected)
        XCTAssertTrue((get("compose.input").value as? String)?.contains("Show the balance first.") == true)
        tap("compose.review")
        let text = get("compose.text")
        XCTAssertTrue(text.waitForExistence(timeout:6))
        XCTAssertTrue(text.label.hasPrefix("Show the balance first."))
        XCTAssertFalse(text.label.contains("Wallet") || text.label.contains("Personal") || text.label.contains("Beacon"))
        frame("ProjectReview")
        tap("compose.copy",scroll:true)
        XCTAssertTrue(get("compose.copied").waitForExistence(timeout:6))
    }

    func testNameQuickDraftAndFindProjects() {
        begin(night:true,practice:false)
        tap("tab.Compose")
        tap("compose.input",scroll:true)
        get("compose.input").typeText("Find the missing label.")
        dismissKeyboard("compose.keyboard")
        tap("compose.projects")
        tap("projects.name",scroll:true)
        tap("projects.names")
        get("projects.names").typeText("Atlas")
        saveNamesAfterTyping()
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:6))
        XCTAssertTrue((get("compose.input").value as? String)?.contains("Find the missing label.") == true)
        tap("compose.projects")
        tap("projects.add")
        tap("projects.names")
        get("projects.names").typeText("Atlas")
        XCTAssertTrue(get("projects.error").waitForExistence(timeout:5))
        XCTAssertFalse(get("projects.save").isEnabled)
        frame("DuplicateProject")
        get("projects.names").typeText(" Mobile\nClient app")
        saveNamesAfterTyping()
        tap("compose.projects")
        tap("projects.search")
        // Exercise Search on the software keyboard. The home test above
        // separately selects a live result while the keyboard is still open.
        get("projects.search").typeText("client\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout:7))
        XCTAssertEqual(get("projects.search").value as? String,"client")
        XCTAssertTrue(get("projects.row.3").waitForExistence(timeout:5))
        XCTAssertFalse(get("projects.row.1").exists)
        frame("ProjectSearch")
        tap("projects.row.3",scroll:true)
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:6))
        XCTAssertTrue((get("compose.projects").value as? String)?.contains("Client") == true)
        XCTAssertFalse(get("compose.review").isEnabled)
    }

    func testLargeProjectForm() {
        begin(large:true,night:true,practice:false)
        tap("tab.Compose")
        tap("compose.projects")
        let add = get("projects.add")
        XCTAssertTrue(add.waitForExistence(timeout:5))
        XCTAssertTrue(add.isHittable)
        add.tap()
        tap("projects.names",scroll:true)
        let input = get("projects.names")
        input.typeText("Field guide")
        let save = get("projects.save")
        XCTAssertTrue(save.isEnabled && save.isHittable)
        XCTAssertLessThanOrEqual(input.frame.maxY,save.frame.minY + 2)
        frame("ProjectLargeText")
        save.tap()
        XCTAssertTrue(get("compose.projects").waitForExistence(timeout:6))
        frame("ProjectLargeEditor")
        XCTAssertTrue(get("compose.projects").isHittable)
    }

    func testFindAnAccountWithoutLeakingNames() {
        begin()
        tap("inbox.account")
        tap("account.begin")
        tap("account.names",scroll:true)
        get("account.names").typeText("Design Team\nBrand Lab\nBooks\nStudio")
        let add = get("account.add")
        XCTAssertTrue(add.isEnabled && add.isHittable)
        frame("AddLabels")
        if app.keyboards.firstMatch.exists {
            XCTAssertLessThanOrEqual(add.frame.maxY,app.keyboards.firstMatch.frame.minY + 2)
        }
        tap("account.add")
        XCTAssertTrue(add.waitForNonExistence(timeout:5))
        XCTAssertTrue(get("inbox.account").waitForExistence(timeout:5))
        XCTAssertEqual(get("inbox.account").value as? String,"Design Team")
        tap("inbox.account")
        tap("account.search")
        get("account.search").typeText("Brand")
        XCTAssertTrue(get("account.3").waitForExistence(timeout:5))
        XCTAssertFalse(get("account.0").exists)
        frame("AccountSearch")
        tap("account.hide")
        tap("account.search")
        get("account.search").typeText("Brand")
        XCTAssertTrue(get("account.noMatch").waitForExistence(timeout:5))
        XCTAssertFalse(get("account.3").exists)
        button("Clear account search")
        tap("account.search")
        get("account.search").typeText("4")
        tap("account.3",scroll:true)
        XCTAssertTrue(get("inbox.account").waitForExistence(timeout:5))
        XCTAssertEqual(get("inbox.account").value as? String,"Account 4")
    }

    func testComposeLargeDark() {
        begin(large:true,night:true,practice:false)
        tap("tab.Compose")
        let review = get("compose.review")
        XCTAssertTrue(review.waitForExistence(timeout:6))
        XCTAssertTrue(review.isHittable)
        frame("ComposeLargeDark")
        tap("compose.input",scroll:true)
        get("compose.input").typeText("Explain this menu.")
        XCTAssertTrue(review.isEnabled && review.isHittable)
        frame("ComposeLargeKeyboard")
        tap("compose.review")
        XCTAssertTrue(get("compose.copy").waitForExistence(timeout:5))
        frame("ComposeLargeReview")
        let copy = get("compose.copy")
        // UIKit can report a hit target for the top sliver of an off-screen button.
        // Scroll until the whole confirmation is visible above the bottom edge.
        func fullyVisible() -> Bool {
            let bounds = copy.frame
            return copy.isHittable && bounds.height >= 44 && app.frame.insetBy(dx:1,dy:8).contains(bounds)
        }
        for _ in 0..<5 where !fullyVisible() { app.swipeUp() }
        XCTAssertTrue(fullyVisible(), "Show the complete copy action, including at accessibility sizes")
        frame("ComposeLargeConfirm")
    }

    func testGrowingEditorClearsToolbar() {
        begin()
        tap("inbox.wallet")
        tap("reply.input",scroll:true)
        let input = get("reply.input")
        input.typeText("Check the balance first, then show the total underneath. Keep both amounts readable and label the difference clearly in the wallet screen.")
        XCTAssertTrue(get("reply.keyboard").waitForExistence(timeout:5))
        frame("Multiline")
        XCTAssertLessThanOrEqual(input.frame.maxY,get("reply.review").frame.minY + 1)
        XCTAssertGreaterThanOrEqual(input.frame.minY,app.frame.minY)
        XCTAssertTrue(get("reply.review").isHittable)
        dismissKeyboard("reply.keyboard")
    }

    func testQuickReplyProtectsTyping() {
        begin()
        tap("inbox.wallet")
        tap("reply.input",scroll:true)
        get("reply.input").typeText("My own reply")
        dismissKeyboard("reply.keyboard")
        XCTAssertEqual(get("reply.input").value as? String,"My own reply")
        let preset = "Show the total first"
        button(preset)
        XCTAssertTrue(get("reply.keepDraft").waitForExistence(timeout:6))
        frame("ProtectDraft")
        tap("reply.keepDraft",scroll:true)
        tap("reply.review")
        XCTAssertTrue(app.staticTexts["My own reply"].waitForExistence(timeout:5))
        button("Keep editing")
        button(preset)
        tap("reply.replace",scroll:true)
        tap("reply.review")
        XCTAssertTrue(app.staticTexts[preset].waitForExistence(timeout:5))
        XCTAssertFalse(app.staticTexts["My own reply"].exists)
    }

    func testNightModeAndFilters() {
        begin(night:true)
        frame("Night")
        tap("filter.team")
        button("Mine")
        XCTAssertTrue(get("inbox.wallet").waitForExistence(timeout:5))
        XCTAssertFalse(get("inbox.atlas").exists)
        if get("next.open").exists { tap("next.open") } else { tap("inbox.wallet") }
        XCTAssertTrue(get("reply.review").waitForExistence(timeout:5))
        button("Show both side by side")
        frame("NightReply")
        if get("filter.status").exists {
            tap("filter.status")
            button("Replied")
            XCTAssertFalse(get("reply.review").exists)
            XCTAssertFalse(get("inbox.wallet").exists)
            frame("FilteredDetail")
            button("Show everything")
            tap("inbox.wallet")
            XCTAssertTrue(get("reply.review").isEnabled)
        }
        tap("reply.inbox")
        tap("tab.Setup")
        tap("setup.1")
        XCTAssertEqual(get("setup.1").value as? String,"Marked by you")
        frame("NightSetup")
    }

    func testLargeTypeAndLandscape() {
        begin(large:true)
        frame("LargeTypeInbox")
        tap("inbox.wallet",scroll:true)
        XCTAssertTrue(get("reply.review").waitForExistence(timeout:5))
        let assign = get("reply.assign")
        XCTAssertTrue(assign.waitForExistence(timeout:5))
        XCTAssertLessThan(assign.frame.height,100,"Team member must not wrap letter by letter")
        XCTAssertGreaterThanOrEqual(assign.frame.width,110)
        XCTAssertGreaterThanOrEqual(get("inbox.account").frame.width,146)
        XCTAssertGreaterThanOrEqual(get("reply.review").frame.height,44)
        frame("LargeTypeReply")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(get("reply.inbox").waitForExistence(timeout:5))
        frame("Landscape")
        XCTAssertTrue(app.frame.contains(get("reply.review").frame))
        XCTAssertLessThanOrEqual(get("reply.review").frame.maxY,app.frame.maxY)
        XCUIDevice.shared.orientation = .portrait
    }
}
