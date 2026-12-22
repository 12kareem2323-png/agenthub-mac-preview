import AppKit
import SwiftUI
import DemoModel
import MobileUI

@main
enum Entry {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = PreviewDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class PreviewDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private(set) var window: NSWindow?
    private var studio: Studio?
    private var opened = false
    private var revealing = false
    private var authenticatedWorkspace = false
    private let idleLock = WorkspaceIdleLock()
    private var awaitingActivation:Task<Void,Never>?
    private var diagnostic: Bool {
        #if PREVIEW_QA
        true
        #else
        false
        #endif
    }
    private func load(_ name: String) throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size > 0, size < 1_048_576 else { throw PreviewIssue.damaged }
        return try Data(contentsOf: url,options: .uncached)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let selfCheck = CommandLine.arguments.contains("--check-preview")
        NSApp.setActivationPolicy(diagnostic || selfCheck ? .accessory : .regular)
        do {
            let lab = try Lab(registry: load("tools.v1"),examples: load("Samples"))
            let model = Studio(lab: lab)
            studio = model
            NSApp.mainMenu = menus()
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let rect = NSRect(x: 0,y: 0,width: max(830,min(1260,screen.width - 58)),height: max(560,min(817,screen.height - 48)))
            #if PREVIEW_QA
            typealias PreviewWindow = LayoutFixtureWindow
            #else
            typealias PreviewWindow = NSWindow
            #endif
            let panel = PreviewWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                 backing: .buffered,defer: false)
            window = panel
            panel.title = "AgentHub Preview"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.titlebarSeparatorStyle = .none
            panel.isMovableByWindowBackground = true
            panel.isReleasedWhenClosed = false
            panel.isRestorable = false
            panel.tabbingMode = .disallowed
            panel.minSize = NSSize(width: 830, height: 560)
            if !selfCheck && !diagnostic {
                installDeviceLock(panel:panel,model:model)
                observeSession()
                panel.makeKeyAndOrderFront(nil)
                return
            }
            let hosting = NSHostingView(rootView: HubView(studio: model))
            hosting.safeAreaRegions = []
            hosting.sizingOptions = []
            hosting.frame = rect
            panel.contentView = hosting
            panel.setContentSize(rect.size)
            panel.center()
            if selfCheck {
                model.launch.loading = false
                Task { @MainActor in
                    for area in Area.allCases {
                        model.navigate(area)
                        await Task.yield()
                        hosting.layoutSubtreeIfNeeded()
                    }
                    guard lab.catalog.count > 0, !hosting.bounds.isEmpty, NSImage(named:"Ridge") != nil,
                          (try? CodexTarget.connections.address()) != nil else { exit(3) }
                    FileHandle.standardOutput.write(Data("PASS AppKit shell, 10 sections and bundled resources\n".utf8))
                    NSApp.terminate(nil)
                }
                return
            }
            #if PREVIEW_QA
            panel.orderBack(nil)
            Task { @MainActor in
                await PreviewChecks(window: panel, studio: model).run()
                NSApp.terminate(nil)
            }
            #endif
        } catch {
            if diagnostic || selfCheck {
                FileHandle.standardError.write(Data("QA could not load sample resources.\n".utf8))
            } else {
                let alert = NSAlert()
                alert.messageText = "Couldn’t open the samples"
                alert.informativeText = PreviewIssue.damaged.localizedDescription
                alert.runModal()
            }
            NSApp.terminate(nil)
        }
    }

    private func observeSession() {
        let events = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification,NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            events.addObserver(self,selector:#selector(sessionLock(_:)),name:name,object:nil)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(sessionLock(_:)),
            name:NSWindow.willMiniaturizeNotification,object:window)
    }

    private func installDeviceLock(panel:NSWindow,model:Studio) {
        model.gate.didUnlock = { [weak self] in self?.revealIfReady() }
        let host = NSHostingView(rootView:DeviceLockView(gate:model.gate))
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.frame = panel.contentView?.bounds ?? NSRect(x:0,y:0,width:950,height:680)
        panel.contentView = host
        panel.displayIfNeeded()
    }

    func applicationDidBecomeActive(_ notification:Notification) {
        // Activation only completes an unlock that the owner prompt already approved.
        // Opening any other window must never start an authenticated session.
        guard awaitingActivation != nil else { return }
        revealIfReady()
    }
    func applicationWillResignActive(_ notification:Notification) {
        // macOS can temporarily deactivate the app while presenting the owner prompt.
        guard authenticatedWorkspace else { return }
        lockWorkspace()
    }

    func applicationDidHide(_ notification:Notification) { lockWorkspace() }

    @objc private func sessionLock(_ notice:Notification) { lockWorkspace() }
    @objc func lockWorkspace() {
        guard let panel = window,let model = studio else { return }
        awaitingActivation?.cancel()
        awaitingActivation = nil
        idleLock.disarm()
        let previouslyOpen = authenticatedWorkspace
        authenticatedWorkspace = false
        model.gate.lock()
        guard previouslyOpen else { return }
        model.preserveEditingForLock()
        panel.makeFirstResponder(nil)
        panel.undoManager?.removeAllActions()
        panel.contentView?.isHidden = true
        func dismissChildren(_ parent:NSWindow) {
            for child in parent.sheets {
                dismissChildren(child)
                child.makeFirstResponder(nil)
                child.contentView?.isHidden = true
                child.orderOut(nil)
                parent.endSheet(child,returnCode:.cancel)
            }
        }
        dismissChildren(panel)
        model.closeForLock()
        installDeviceLock(panel:panel,model:model)
    }

    private func revealIfReady() {
        guard let model = studio, model.gate.phase == .open, !authenticatedWorkspace,
              !revealing, let panel = window else { return }
        guard diagnostic || (NSApp.isActive && panel.isVisible && !panel.isMiniaturized) else {
            // The macOS owner dialog can return just before app activation.
            // Discard that permission if the user has switched away.
            guard awaitingActivation == nil else { return }
            awaitingActivation = Task { @MainActor [weak self] in
                do { try await Task.sleep(for:.seconds(2)) } catch { return }
                guard let self, !self.authenticatedWorkspace else { return }
                self.lockWorkspace()
            }
            return
        }
        awaitingActivation?.cancel()
        awaitingActivation = nil
        revealing = true
        defer { revealing = false }
        authenticatedWorkspace = true
        idleLock.arm { [weak self] in self?.lockWorkspace() }
        let host = NSHostingView(rootView:HubView(studio:model))
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.frame = panel.contentView?.bounds ?? NSRect(x:0,y:0,width:950,height:680)
        panel.contentView = host
        model.resumeAfterUnlock()
        guard !diagnostic,!opened else { return }
        opened = true
        Task { @MainActor [weak self] in
            await model.launch.start(importing:CommandLine.arguments.contains("--review-projects"))
            guard self?.authenticatedWorkspace == true else { return }
            if !model.launch.offered.isEmpty && model.sheet == nil { model.sheet = .importList }
            if model.launch.importFailed { model.errorText = "Couldn’t read the suggestions. Add a project manually to get started." }
        }
    }

    #if PREVIEW_QA
    func lockedFixture() {
        guard let window,let studio else { return }
        authenticatedWorkspace = true
        lockWorkspace()
        guard window.contentView != nil, studio.gate.phase == .locked else { return }
    }
    var testOpen:Bool { authenticatedWorkspace }
    func shortIdleFixture() {
        idleLock.arm(after:.milliseconds(1100)) { [weak self] in self?.lockWorkspace() }
    }
    func testActivity() { idleLock.activity() }
    #endif
    func applicationWillTerminate(_ notification: Notification) { idleLock.disarm(); awaitingActivation?.cancel(); studio?.launch.accounts.cancel(); studio?.launch.timer.stop() }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows visible: Bool) -> Bool {
        if !visible { window?.makeKeyAndOrderFront(nil) }
        return true
    }

    private func menus() -> NSMenu {
        let root = NSMenu()
        func menu(_ name: String) -> NSMenu {
            let child = NSMenu(title: name)
            let parent = NSMenuItem()
            parent.submenu = child
            root.addItem(parent)
            return child
        }
        func item(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
                  mask: NSEvent.ModifierFlags = .command, own: Bool = false, tag: Int = 0) {
            let line = menu.addItem(withTitle: title,action: action,keyEquivalent: key)
            line.keyEquivalentModifierMask = mask
            line.tag = tag
            if own { line.target = self }
        }
        let main = menu("AgentHub Preview")
        item(main, "About AgentHub Preview", #selector(about),own: true)
        item(main, "Lock AgentHub", #selector(lockWorkspace),"l",mask:[.command,.control],own:true)
        item(main, "ChatGPT accounts…", #selector(accounts),",",own:true)
        item(main, "Reset samples…", #selector(reset),own: true)
        main.addItem(.separator())
        item(main, "Hide AgentHub Preview", #selector(NSApplication.hide(_:)), "h")
        item(main, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", mask: [.command,.option])
        item(main, "Show All", #selector(NSApplication.unhideAllApplications(_:)))
        main.addItem(.separator())
        item(main, "Quit AgentHub Preview", #selector(NSApplication.terminate(_:)), "q")
        let file = menu("File")
        item(file,"Add a project…",#selector(addProject),"n",own:true)
        item(file,"Add several folders…",#selector(addFolders),"n",mask:[.command,.shift],own:true)
        item(file,"Project names for iPhone or iPad…",#selector(projectNames),own:true)
        item(file,"Edit shortcut…",#selector(editProject),"e",mask:[.command,.shift],own:true)
        let edit = menu("Edit")
        item(edit,"Undo typing", Selector(("undo:")), "z")
        item(edit,"Redo typing", Selector(("redo:")), "z",mask: [.command,.shift])
        item(edit,"Review last sample change…", #selector(undoChange),"z", mask:[.option,.command], own:true)
        edit.addItem(.separator())
        item(edit,"Cut",#selector(NSText.cut(_:)),"x")
        item(edit,"Copy",#selector(NSText.copy(_:)),"c")
        item(edit,"Paste",#selector(NSText.paste(_:)),"v")
        item(edit,"Select All",#selector(NSText.selectAll(_:)),"a")
        edit.addItem(.separator())
        item(edit,"Copy generated instructions", #selector(copyStarter),"c",mask:[.command,.shift],own:true)
        item(edit,"Review draft…",#selector(reviewEditor),"s",own:true)
        let view = menu("View")
        item(view,"Local AI…",#selector(localAI),"l",mask:[.command,.shift],own:true)
        item(view,"Team inbox on iPhone and iPad…",#selector(companion),"i",mask:[.command,.shift],own:true)
        item(view,"Commands…",#selector(palette),"k",own:true)
        item(view,"Find project or connection",#selector(search),"f",own:true)
        item(view,"Switch back to last project",#selector(jumpBack),"j",own:true)
        item(view,"Previous project",#selector(previousProject),"[",mask:[.option,.command],own:true)
        item(view,"Next project",#selector(nextProject),"]",mask:[.option,.command],own:true)
        item(view,"Toggle Sidebar",#selector(sidebar),"s",mask:[.control,.command],own:true)
        view.addItem(.separator())
        for (n,area) in Area.allCases.enumerated() {
            item(view,area.rawValue,#selector(go(_:)),String((n+1)%10),own:true,tag:n)
        }
        let window = menu("Window")
        item(window,"Close",#selector(NSWindow.performClose(_:)),"w")
        item(window,"Minimise",#selector(NSWindow.performMiniaturize(_:)),"m")
        item(window,"Zoom",#selector(NSWindow.performZoom(_:)))
        item(window,"Enter Full Screen",#selector(NSWindow.toggleFullScreen(_:)),"f",mask:[.command,.control])
        NSApp.windowsMenu = window
        let help = menu("Help")
        item(help,"Quick guide", #selector(guide),"/",mask:[.command,.shift],own:true)
        return root
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard authenticatedWorkspace || (diagnostic && !CommandLine.arguments.contains("--device-lock")) else { return false }
        if menuItem.action == #selector(lockWorkspace) { return true }
        guard let studio, studio.sheet == nil, studio.errorText == nil else { return false }
        switch menuItem.action {
        case #selector(jumpBack): return studio.area == .projects && studio.launch.lastProject != nil
        case #selector(previousProject): return studio.area == .projects && studio.launch.neighbour(-1) != nil
        case #selector(nextProject): return studio.area == .projects && studio.launch.neighbour(1) != nil
        case #selector(addProject), #selector(addFolders): return studio.launch.maySave
        case #selector(projectNames): return studio.canChooseNames
        case #selector(editProject): return studio.area == .projects && studio.launch.maySave && !studio.launch.usingExamples && studio.launch.selected != nil
        case #selector(undoChange): return studio.lab.canUndo
        case #selector(reviewEditor): return studio.area == .master || (studio.area == .rules && studio.dirty(studio.document))
        case #selector(copyStarter): return studio.area == .builder
        case #selector(sidebar): return (window?.frame.width ?? 0) >= 915
        case #selector(go(_:)): menuItem.state = Area.allCases[menuItem.tag] == studio.area ? .on : .off
        default: break
        }
        return true
    }
    @objc private func jumpBack() { studio?.launch.jumpBack() }
    @objc private func previousProject() { studio?.launch.moveSelection(-1) }
    @objc private func nextProject() { studio?.launch.moveSelection(1) }
    @objc private func addProject() { studio?.addProject() }
    @objc private func addFolders() { studio?.addProject(several:true) }
    @objc private func projectNames() { studio?.showNames() }
    @objc private func editProject() {
        guard let studio, !studio.launch.usingExamples, let item = studio.launch.selected else { return }
        studio.sheet = .editShortcut(item)
    }
    @objc private func localAI() { studio?.present(.localAI) }
    @objc private func companion() { studio?.sheet = .companion }
    @objc private func guide() { studio?.sheet = .guide }
    @objc private func accounts() { studio?.sheet = .accounts }
    @objc private func about() { studio?.sheet = .about }
    @objc private func reset() { studio?.sheet = .reset }
    @objc private func palette() { studio?.sheet = .commands }
    @objc private func undoChange() { studio?.review(.undo) }
    @objc private func copyStarter() { studio?.copyStarter() }
    @objc private func reviewEditor() { studio?.reviewEditor() }
    @objc private func sidebar() { studio?.showSidebar.toggle() }
    @objc private func go(_ item: NSMenuItem) { studio?.navigate(Area.allCases[item.tag]) }
    @objc private func search() {
        guard let studio else { return }
        studio.launch.focusDetail = false
        if studio.area != .servers && studio.area != .projects { studio.navigate(.projects) }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            studio.focusTick += 1
        }
    }
}
