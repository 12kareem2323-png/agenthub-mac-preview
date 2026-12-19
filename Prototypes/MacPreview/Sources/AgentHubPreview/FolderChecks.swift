#if PREVIEW_QA
import AppKit
import DemoModel

extension PreviewChecks {
    private var folderFooter:CGFloat { (window.attachedSheet?.contentView?.bounds.height ?? 454) - 41 }

    func folderChecks() async {
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(.init(width:1080,height:695))
        await settle(370)
        studio.addProject()
        await settle(580)
        await click(79,412,sheet:true,wait:430)
        require(studio.editing.severalFolders,"Switch from one project to the Finder list")
        snap("Paste",sheet:true)
        let text = "/Users/example/Design/Wallet\n/Users/example/Tools/Wallet\n/Users/example/Engineering/Orbit\n/Users/example/Studio/Notebook"
        await click(118,240,sheet:true)
        input(text,sheet:true)
        await settle(470)
        require(studio.editing.pastedPaths == text,"Paste four Finder paths into the actual field")
        snap("Paths",sheet:true)
        await click(445,folderFooter,sheet:true,wait:580)
        snap("Check",sheet:true)
        await click(440,folderFooter,sheet:true)
        require(studio.launch.snapshot.entries.isEmpty && window.attachedSheet != nil,"Nothing is saved until a folder is checked")
        await click(455,104,sheet:true)
        snap("Choose",sheet:true)
        await click(140,157,sheet:true)
        input("Orbit",sheet:true)
        await settle()
        snap("RenameConflict",sheet:true)
        await click(438,folderFooter,sheet:true)
        require(studio.launch.snapshot.entries.isEmpty && window.attachedSheet != nil,
                "A duplicate name must be resolved before saving")
        await click(140,157,sheet:true)
        input("Wallet",sheet:true)
        await settle()
        await click(438,folderFooter,sheet:true,wait:860)
        let list = studio.launch.snapshot.entries
        require(list.map(\.label) == ["Wallet","Wallet 2","Orbit","Notebook"],"One click saves exactly the reviewed names and paths")
        guard let folder = list.first, let orbit = list.first(where:{$0.label == "Orbit"}) else { return }
        require(list.first?.folder == "/Users/example/Design/Wallet" && studio.launch.snapshot.undoCount == 1,
                "A group creates a single undo record")
        require(list == (try? await studio.launch.vault.snapshot().entries),"All four shortcuts reload from an isolated vault")
        studio.message = nil
        await settle(400)
        snap("Workspace")
        let launch = studio.launch
        launch.selection = folder.id
        launch.filter = "orbit"
        require(launch.selected == orbit,"A search can temporarily show another project")
        launch.updateDetails("Which parts of this screen should I test?",for:orbit)
        launch.filter = ""
        require(launch.selected == orbit,"Clearing search after typing stays on the edited project")
        launch.filter = "wallet 2"
        launch.task = .review
        launch.resetFilters()
        require(launch.selected == list[1] && launch.task == .review,"Keep an explicit task change when clearing filters")
        launch.filter = "orbit"
        launch.selection = orbit.id
        launch.filter = "wallet"
        launch.filter = ""
        require(launch.selected == orbit,"An uncommitted search does not change project")
        launch.draftsOnly = true
        require(launch.visible == [orbit],"Draft view lists the project with the note")
        launch.updateDetails("",for:orbit)
        require(!launch.draftsOnly && launch.selected == orbit,"Clearing the filtered draft leaves its editor in place")
        launch.selection = folder.id
        launch.jumpBack()
        require(launch.selected == orbit,"Go back to the previous project without scrolling")
        launch.jumpBack()
        require(launch.selected == folder,"A second jump switches between the same two projects")
        launch.filter = "Notebook"
        launch.updateDetails("Review the text I selected.",for:list[3])
        launch.jumpBack()
        require(launch.selected == folder && launch.filter.isEmpty,"Jump back from a filtered project")
        launch.jumpBack()
        require(launch.selected == list[3] && launch.details(for:list[3]).hasPrefix("Review"),"Restore the right draft after a jump")
        require(launch.lastProject == folder,"Jump history never contains a draft or grants access")
        launch.draftsOnly = true
        launch.filter = "orbit"
        require(launch.visible.isEmpty && launch.filteredDraftCount == 0,"Filter counts distinguish zero matching drafts from the whole list")
        await settle(280)
        snap("DraftFilter")
        launch.resetFilters()
        launch.selection = orbit.id
        await settle(260)
        snap("ProjectSwitch")
        studio.addProject(several:true)
        await settle(500)
        let test = "/Users/example/Design/Wallet\nnot a path\n/Users/example/Research/Book\n/Users/example/Research/Book"
        studio.editing.setPaths(test)
        studio.editing.setPaths(String(repeating:"a",count:65_537))
        require(studio.editing.pasteTooLarge && studio.editing.pastedPaths == test,"Reject an oversized paste without falling back to old approval")
        studio.editing.setPaths(test)
        await settle()
        await click(445,folderFooter,sheet:true,wait:540)
        snap("Skipped",sheet:true)
        await click(300,folderFooter,sheet:true,wait:530)
        require(studio.sheet == nil && studio.launch.snapshot.entries == list,"Cancel a second paste without changing the saved list")
        studio.addProject(several:true)
        await settle(480)
        studio.editing.setPaths("/Users/example/Studio/Reader")
        await settle(190)
        studio.preserveEditingForLock()
        studio.closeForLock()
        await settle(550)
        studio.resumeAfterUnlock()
        await settle(550)
        require(studio.editing.severalFolders && studio.editing.pastedPaths == "/Users/example/Studio/Reader","Resume paths after a trip to Finder without resuming a save")
        studio.sheet = nil
        await settle(570)
        do {
            let restore = try ShortcutChangeSet(before:launch.snapshot,after:[],undo:true)
            studio.applyList(restore,imported:false)
            await settle(480)
        } catch { require(false,"Construct one group undo") }
        require(launch.lastProject == nil && launch.snapshot.entries.isEmpty && launch.snapshot.undoCount == 0,"Restore the original list in one step")
        window.appearance = NSAppearance(named:.darkAqua)
        window.setContentSize(.init(width:830,height:560))
        studio.addProject(several:true)
        await settle(540)
        studio.editing.setPaths(text)
        await settle(300)
        snap("CompactDark",sheet:true)
        studio.sheet = nil
        await settle(550)
        require(window.attachedSheet == nil,"Close the batch panel cleanly at minimum size")
        log("FOLDER CHECKS COMPLETE")
    }
}
#endif
