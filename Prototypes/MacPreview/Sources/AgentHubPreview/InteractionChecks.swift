#if PREVIEW_QA
import AppKit
import DemoModel

extension PreviewChecks {
    /// Send events only to this test process. Coordinates are local to the NSHostingView.
    func click(_ x: CGFloat,_ y: CGFloat, sheet: Bool = false, wait: Int = 300) async {
        guard let target = sheet ? window.attachedSheet : window, let view = target.contentView else {
            log("MISSING click target")
            return
        }
        let local = NSPoint(x: x,y: view.isFlipped ? y : view.bounds.height - y)
        let point = view.convert(local, to:nil)
        let time = ProcessInfo.processInfo.systemUptime
        func event(_ type: NSEvent.EventType,_ dt: Double) -> NSEvent? {
            NSEvent.mouseEvent(with: type,location: point,modifierFlags: [],timestamp: time + dt,
                windowNumber: target.windowNumber,context: nil,eventNumber: 1,clickCount: 1,pressure: 1)
        }
        if let down = event(.leftMouseDown,0), let up = event(.leftMouseUp,0.065) {
            // Controls that use a tracking loop read mouse-up from the local event queue.
            NSApp.postEvent(up,atStart: true)
            target.sendEvent(down)
        }
        await settle(wait)
    }

    func require(_ good: Bool, _ action: String) {
        if !good {
            log("FAILED \(action)")
            snap("Failure",sheet: window.attachedSheet != nil)
            exit(3)
        }
        log("PASS \(action)")
    }

    func editors(_ root: NSView) -> [NSTextView] {
        if let editor = root as? NSTextView { return [editor] }
        return root.subviews.flatMap { editors($0) }
    }

    func input(_ text: String, sheet: Bool = false) {
        let panel = sheet ? window.attachedSheet : window
        if let panel, let view = panel.contentView, !(panel.firstResponder is NSTextView) {
            let all = editors(view).sorted { $0.convert($0.bounds, to:nil).minX < $1.convert($1.bounds, to:nil).minX }
            if let left = all.first {
                log("Focusing the first text area in a non-key QA window")
                panel.makeFirstResponder(left)
            }
        }
        guard let editor = panel?.firstResponder as? NSTextView else {
            log("NO EDITOR")
            return
        }
        editor.insertText(text,replacementRange: NSRange(location:0,length:editor.string.utf16.count))
    }

    func advanced() async {
        let sourceProject = studio.project
        await click(86,345)
        require(studio.area == .rules,"Open rule editor")
        snap("RuleStart")
        await click(694,303)
        input("# Atlas Studio\n\n- Keep original files.\n- Review the change with the project owner.\n")
        await settle()
        require(studio.dirty(studio.document) && studio.project.documents == sourceProject.documents,
                "Typing changes the draft only")
        snap("Edited")
        await click(1151,108,wait:500)
        require(window.attachedSheet != nil,"Save opens a review")
        snap("Save",sheet:true)
        await click(521,456,sheet:true,wait:500)
        require(studio.project.documents[0].body.contains("project owner") && !studio.dirty(studio.document),
                "Approve a rule change")
        studio.message = nil
        await click(76,378)
        require(studio.area == .master,"Open master rules")
        await click(1164,109,wait:520)
        require(window.attachedSheet != nil,"Review a master export")
        snap("ExportSheet",sheet:true)
        let old = studio.project.documents
        await click(541,456,sheet:true)
        require(studio.project.documents == old && window.attachedSheet != nil,"Block export without consent")
        for i in 1...3 {
            await click(30,417,sheet:true)
            snap("Confirm\(i)",sheet:true)
            await click(542,456,sheet:true,wait:430)
        }
        require(studio.project.documents.filter(\.managed).count == 3,"Three independent export consents")
        studio.message = nil
        await click(80,410)
        require(studio.area == .folders,"Open cloud examples")
        await click(339,370)
        snap("Provider")
        let folder = studio.folder
        await click(1173,111,wait:480)
        require(window.attachedSheet != nil,"Review a sample folder")
        await click(529,454,sheet:true,wait:530)
        require(studio.folder.linked != folder.linked,"Apply the sample folder change")
        studio.message = nil
        await click(317,156)
        require(studio.folderID == "*","Combine linked folder listings")
        snap("AllProviders")
        await click(87,787,wait:560)
        require(window.attachedSheet != nil,"Profile switcher is reachable")
        snap("Profiles",sheet:true)
        await click(120,186,sheet:true,wait:950)
        require(studio.lab.profile == .work && window.attachedSheet?.contentView?.bounds.width == 620,"Review the profile before switching")
        snap("MoveProfile",sheet:true)
        await click(524,455,sheet:true,wait:580)
        require(studio.lab.profile == .personal && studio.lab.activity.isEmpty,"Isolate work and personal activity")
        studio.message = nil
        snap("Personal")
        await click(1049,29,wait:520)
        require(window.attachedSheet != nil,"Open commands from toolbar")
        snap("Palette",sheet:true)
        await click(509,31,sheet:true,wait:450)
        require(studio.sheet == nil,"Close commands")
        await click(1191,262,wait:510)
        require(window.attachedSheet != nil,"Open server edit sheet")
        snap("EditServer",sheet:true)
        await click(114,136,sheet:true)
        input("node-preview",sheet:true)
        await settle()
        await click(435,359,sheet:true,wait:940)
        require(window.attachedSheet?.contentView?.bounds.width == 620,"Edit opens a full review sheet")
        snap("EditReview",sheet:true)
        await click(528,453,sheet:true,wait:500)
        require(studio.server.endpoint == "node-preview","Apply edited command without running it")
        studio.message = nil
        await click(106,238)
        require(studio.area == .compare,"Return to local tools")
        studio.comparison = nil
        studio.textCheck = TextCheck()
        await settle()
        await click(358,265)
        input("api_key = example")
        await settle()
        require(studio.textCheck.empty && studio.inputWarning != nil,"Reject example secret before storing the entry")
        snap("Rejected")
        await click(100,205)
        await click(88,792,wait:480)
        require(window.attachedSheet != nil,"Open beginner guide")
        snap("Guide",sheet:true)
        await click(445,window.attachedSheet!.contentView!.bounds.height - 39,sheet:true,wait:510)
        require(studio.sheet == nil,"Close beginner guide")
        log("FINISHED ALL CLICKS")
    }

    func exercise() async {
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(NSSize(width:1260,height:817))
        await settle(540)
        snap("Home")
        await click(368,217)
        require(studio.starter.task == .code, "Select a task")
        snap("Code")
        await click(310,555)
        require(studio.starter.options.contains(.plain), "Add a plain English rule")
        snap("Plain")
        await click(690,173)
        require(studio.starter.target == "claude-code","Choose Claude Code")
        snap("Claude")
        await click(585,173)
        require(studio.starter.target == "codex","Return to Codex")
        await click(1145,709)
        let qaPasteboard = NSPasteboard(name:.init("local.agenthub.tests.instructions"))
        require(qaPasteboard.string(forType:.string) == (try? studio.starter.text()),"Copy exact generated text to test pasteboard")
        snap("Copied")
        await click(997,706)
        require(studio.area == .compare && !studio.textCheck.later.isEmpty,"Open comparison with generated text")
        studio.message = nil
        await click(340,260)
        input("# Project instructions\n\n- Keep the tests up to date.\n- Ask before deleting a file or replacing an original.\n")
        await settle()
        require(studio.textCheck.earlier.hasPrefix("# Project instructions"),"Type into the original side")
        snap("CompareText")
        await click(1158,675)
        require(studio.comparison != nil,"Compare both texts")
        snap("Diff")
        await click(89,309)
        require(studio.area == .servers && studio.server.agent.id == "codex","Open Codex first")
        snap("Connections")
        await click(1205,103,wait:480)
        require(studio.sheet != nil && studio.server.enabled,"Switch opens review before change")
        snap("Switch",sheet:true)
        await click(419,454,sheet:true,wait:490)
        require(studio.sheet == nil && studio.server.enabled && !studio.lab.canUndo,"Cancel does not apply")
        await click(1205,103,wait:490)
        await click(525,456,sheet:true,wait:490)
        require(studio.sheet == nil && !studio.server.enabled && studio.lab.canUndo,"Approve selected agent only")
        studio.message = nil
        snap("Off")
        await click(80,478)
        require(studio.area == .activity,"See activity")
        snap("Activity")
        await click(1189,107,wait:520)
        require(studio.sheet != nil,"Review undo")
        snap("Undo",sheet:true)
        await click(531,457,sheet:true,wait:530)
        require(studio.server.enabled && !studio.lab.canUndo,"Restore previous setting")
        studio.message = nil
        snap("Restored")
        await click(79,445)
        require(studio.area == .phone,"Open phone preview")
        snap("iPhone")
        await click(871,410,wait:500)
        require(studio.sheet != nil && studio.question.answer == nil,"Review simulated answer")
        snap("Answer",sheet:true)
        await click(523,456,sheet:true,wait:500)
        require(studio.question.answer == "A4" && studio.project.pending == 1,"Record the sample reply")
        studio.message = nil
        snap("Answered")
        await click(1194,91)
        require(studio.deviceIsTablet,"Select iPad")
        snap("iPad")
        await advanced()
    }
}
#endif
