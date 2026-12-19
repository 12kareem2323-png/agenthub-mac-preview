#if PREVIEW_QA
import AppKit
import DemoModel

extension PreviewChecks {
    func accountClicks() async {
        window.appearance=NSAppearance(named:.aqua)
        window.setContentSize(.init(width:1260,height:817))
        let launch = studio.launch
        await settle(510)
        await click(457,409,wait:620)
        require(window.attachedSheet != nil,"Find Accounts on the welcome screen")
        snap("Empty",sheet:true)
        await click(245,204,sheet:true)
        snap("Names",sheet:true)
        await click(134,210,sheet:true)
        input("Personal | Home\nStudy | Lab",sheet:true)
        await click(531,499,sheet:true)
        require(launch.accounts.book.items.isEmpty,"Review pasted names before creating any accounts")
        snap("Review",sheet:true)
        await click(495,500,sheet:true,wait:540)
        let names = launch.accounts.book.items
        require(names.count == 2 && names[0].name == "Personal" && names[1].workspace == "Lab","Save only two reviewed account labels")
        snap("List",sheet:true)
        await click(563,42,sheet:true)
        require(launch.accounts.hidden,"Mask labels")
        await click(563,42,sheet:true)
        require(!launch.accounts.hidden,"Restore labels")
        await click(553,500,sheet:true,wait:540)
        require(studio.sheet == nil,"Close account manager")
        do {
            let plan = try ShortcutChangeSet(before:.empty,after:Launchpad.examples)
            launch.snapshot = try await launch.vault.approve(plan)
            launch.afterApproval(plan)
            await settle(490)
            await click(720,177,wait:590)
            require(window.attachedSheet != nil,"Open project account picker")
            snap("Pick",sheet:true)
            await click(473,148,sheet:true)
            await click(483,499,sheet:true,wait:610)
            require(launch.currentProfile == names.first?.id && studio.sheet == nil,"Use the chosen account for one project")
            await click(938,327)
            require(launch.task == .change,"Choose a draft type with one click")
            await click(661,449)
            input("Give me a simple plan first.")
            await settle(340)
            snap("AccountDraft")
            require(launch.selected.map { launch.details(for:$0) } == "Give me a simple plan first.","Type a message with the chosen account")
            await click(762,544,wait:580)
            require(window.attachedSheet != nil,"Copy and open requires an account check")
            snap("Handoff",sheet:true)
            await click(335,326,sheet:true,wait:680)
            require(window.attachedSheet == nil && studio.sheet == nil,"Cancel without opening a conversation")
            await click(950,29,wait:460)
            require(launch.focusDetail,"Give the editor more space")
            await click(950,29,wait:460)
            require(!launch.focusDetail,"Restore navigation")
            await click(356,121)
            input("Beacon")
            await settle(490)
            require(launch.visible.count == 1 && launch.selected?.label == "Beacon API","Search with the native Mac field")
            snap("Search")
        } catch { require(false,"Preparing the account test data") }
    }
}
#endif
