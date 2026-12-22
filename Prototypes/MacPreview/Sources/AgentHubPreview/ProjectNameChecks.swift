#if PREVIEW_QA
import AppKit
import DemoModel
import RequestCore
import Vision

private func roundTripNames(_ names:[String]) -> Bool {
    guard let text = ProjectNames.code(for:names), let result = ProjectCode.make(text) else { return false }
    return verifyNameCode(result.image,names:names)
}

private func verifyNameCode(_ image:CGImage,names:[String]) -> Bool {
    let request = VNDetectBarcodesRequest()
    request.symbologies = [.qr]
    do {
        let reader = VNImageRequestHandler(cgImage:image,options:[:])
        try reader.perform([request])
        guard let symbols = request.results, symbols.count == 1,
              let decoded = symbols[0].payloadStringValue else { return false }
        return try ProjectNames.readCode(decoded,existing:[]) == names
    } catch { return false }
}

extension PreviewChecks {
    private var namesFooter:CGFloat { (window.attachedSheet?.contentView?.bounds.height ?? 452) - 34 }

    private func readsDisplayedCode(_ names:[String]) async -> Bool {
        guard let view = window.attachedSheet?.contentView else { return false }
        view.layoutSubtreeIfNeeded()
        let frame = view.bounds
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in:frame) else { return false }
        view.cacheDisplay(in:frame,to:bitmap)
        guard let image = bitmap.cgImage else { return false }
        return await Task.detached(priority:.utility) { verifyNameCode(image,names:names) }.value
    }

    func projectNameChecks() async {
        window.setContentSize(.init(width:1040,height:690))
        window.appearance = NSAppearance(named:.aqua)
        studio.launch.usingExamples = true
        studio.navigate(.remote)
        await settle(540)
        snap("Setup")
        studio.showNames()
        await settle(650)
        guard case .projectNames(let list) = studio.sheet,
              let ticket = try? list.review([0,2]) else {
            require(false,"Open the local names chooser")
            return
        }
        require(list.rows.count == 12 && list.samples,"Show only the current workspace")
        require(ticket.names == ["Wallet Studio","Beacon API"],"Review source order and chosen labels")
        require(!studio.copyTitles(ticket,from:list,selection:[0]),"A revised selection invalidates a pending copy")
        snap("Choose",sheet:true)
        await click(58,176,sheet:true)
        await click(64,262,sheet:true)
        snap("Selected",sheet:true)
        await click(570,namesFooter,sheet:true,wait:510)
        snap("Review",sheet:true)
        let board = NSPasteboard(name:.init("local.agenthub.tests.names"))
        board.prepareForNewContents(with:.currentHostOnly)
        board.setString("QA sentinel",forType:.string)
        await click(421,namesFooter,sheet:true)
        require(board.string(forType:.string) == "Wallet Studio\nBeacon API","A deliberate copy contains exactly the two names")
        await click(569,namesFooter,sheet:true,wait:1040)
        snap("Code",sheet:true)
        let onScreen = await readsDisplayedCode(ticket.names)
        require(onScreen,"Read exactly the chosen names from the rendered Mac window")
        require(board.string(forType:.string) == "Wallet Studio\nBeacon API","Showing a code leaves the test clipboard alone")
        NotificationCenter.default.post(name:NSApplication.willResignActiveNotification,object:NSApp)
        await settle(390)
        snap("Hidden",sheet:true)
        let hidden = await readsDisplayedCode(ticket.names)
        require(!hidden,"The previous code cannot be read from the hidden review")
        studio.sheet = nil
        await settle(430)
        window.appearance = NSAppearance(named:.darkAqua)
        window.setContentSize(.init(width:860,height:570))
        studio.showNames()
        await settle(730)
        require(!studio.copyTitles(ticket,from:list,selection:[0,2]),"Reopening the sheet retires an older approval")
        snap("CompactDark",sheet:true)
        await click(58,176,sheet:true)
        await click(570,namesFooter,sheet:true,wait:520)
        await click(569,namesFooter,sheet:true,wait:1040)
        snap("CodeDark",sheet:true)
        let compact = await readsDisplayedCode(["Wallet Studio"])
        require(compact,"Read one project from the compact dark sheet")
        if case .projectNames(let newList) = studio.sheet, let newTicket = try? newList.review([0]) {
            require(studio.canReveal(newList),"Open the new sheet after a return")
            studio.launch.usingExamples = false
            require(!studio.copyTitles(newTicket,from:newList,selection:[0]),"A source switch revokes the names review")
            studio.launch.usingExamples = true
            require(!studio.copyTitles(newTicket,from:newList,selection:[0]),"Returning to the same workspace still requires a new review")
            studio.sheet = nil
            await settle(400)
            studio.showNames()
            await settle(420)
            guard case .projectNames(let lockedList) = studio.sheet,
                  let pending = try? lockedList.review([0]) else {
                require(false,"Prepare an independent review before locking")
                return
            }
            require(studio.canReveal(lockedList),"A current list can be shown before locking")
            studio.gate.lock()
            require(!studio.copyTitles(pending,from:lockedList,selection:[0]),"A lock blocks copying project names")
            studio.closeForLock()
            require(studio.sheet == nil,"The project list closes on lock")
        } else { require(false,"Reopen on a compact window") }
        let samples = [ticket.names,["محفظة","Café Notes","地図"],(1...20).map { "Project \($0) for Mobile" }]
        for (index,names) in samples.enumerated() {
            let readable = await Task.detached(priority:.utility) { roundTripNames(names) }.value
            require(readable,"Decode the generated sample code \(index+1) with Apple Vision and revalidate the names")
        }
        require(ProjectCode.make("https://example.org") == nil,"Never encode a URL as a project list")
    }
}
#endif
