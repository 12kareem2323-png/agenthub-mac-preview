import XCTest

/// Only the synthetic practice app is launched here. Exercise UIKit's real
/// focus, keyboard, controls, safe areas and presentation at simulator sizes.
@MainActor final class LayoutChecks:XCTestCase {
    private let app = XCUIApplication()

    private func begin(large:Bool = false,night:Bool = false) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        if large {
            app.launchArguments = ["-UIPreferredContentSizeCategoryName","UICTContentSizeCategoryAccessibilityXL"]
        }
        if night { app.launchArguments.append("--night") }
        app.launch()
        XCTAssertTrue(app.buttons["inbox.account"].waitForExistence(timeout:12))
    }
    private func frame(_ label:String) {
        // Wait for modal presentations and rotations before capturing the simulator.
        let screen = XCUIScreen.main
        if label == "Landscape" {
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
        XCTAssertTrue(button.isHittable,name)
        button.tap()
    }
    private func button(_ label:String) {
        let b = app.buttons[label].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout:4),label)
        b.tap()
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
        tap("reply.keyboard")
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
        tap("reply.keyboard")
    }

    func testQuickReplyProtectsTyping() {
        begin()
        tap("inbox.wallet")
        tap("reply.input",scroll:true)
        get("reply.input").typeText("My own reply")
        tap("reply.keyboard")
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
