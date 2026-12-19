#if PREVIEW_QA
import AppKit
import DemoModel

extension PreviewChecks {
    func accountTour() async {
        let launch = studio.launch
        let form = EditingSession(.accounts)
        form.name = "Study"
        form.workspace = "Engineering"
        form.bulk = true
        form.name = "Studio\nPersonal"
        form.bulk = false
        require(form.name == "Study" && form.workspace == "Engineering","Return from list entry without losing a nickname or workspace")
        form.name = String(repeating:"Z",count:320)
        require(form.rejectedLabel && form.name == "Study","Reject a large paste without erasing the nickname")
        form.bulk = true
        require(form.name == "Studio\nPersonal" && !form.rejectedLabel,"Keep the list independent of the single-account form")
        form.name = String(repeating:"D",count:9000)
        require(form.rejectedLabel && form.name == "Studio\nPersonal","Keep rejected bulk input out of the review")
        form.keepLabel()
        require(!form.rejectedLabel && form.name == "Studio\nPersonal","Use a previous list only after confirmation")
        form.finishLabel()
        require(form.name.isEmpty && form.workspace.isEmpty && !form.rejectedLabel,"Discard all account fields together")
        form.bulk = true
        require(form.name.isEmpty,"The bulk buffer clears on discard")
        window.appearance=NSAppearance(named:.aqua)
        window.setContentSize(.init(width:1260,height:817))
        await settle(500)
        snap("Welcome")
        studio.sheet = .accounts
        await settle(500)
        snap("Onboarding",sheet:true)
        studio.sheet = nil
        await settle(430)
        launch.usingExamples = true
        await settle(420)
        snap("Sample")
        launch.usingExamples = false
        let manager = launch.accounts
        do {
            let items = Launchpad.examples
            let shortcuts = try ShortcutChangeSet(before:.empty,after:items)
            launch.snapshot = try await launch.vault.approve(shortcuts)
            launch.afterApproval(shortcuts)
            await settle(400)
            snap("Unassigned")
            let rows = try AccountLabel.parse("Personal | Home\nStudy | Engineering\nClient work | Design\nSide projects\nWriting")
            let initial = try manager.book.changing(.add(rows)).changing(.select(rows[0].id,nil)).changing(.select(rows[1].id,items[0]))
            let saved = await manager.apply(try .init(before:manager.snapshot,after:initial),launch:launch)
            require(saved && launch.currentProfile == rows[1].id,"Remember different project and default account choices")
            launch.updateDetails("How can I show both balances clearly on the home screen?",for:items[0])
            launch.task = .suggest
            await settle(450)
            snap("Workspace")
            studio.sheet = .accounts
            await settle(560)
            snap("Accounts",sheet:true)
            manager.hidden = true
            await settle()
            snap("Privacy",sheet:true)
            require(!launch.currentCaption.contains("Study"),"Hide the active account while sharing a screen")
            manager.hidden = false
            studio.sheet = nil
            await settle(450)
            let other = try manager.book.changing(.select(rows[0].id,items[0]))
            let switched = await manager.apply(try .init(before:manager.snapshot,after:other),launch:launch)
            require(switched && launch.currentProfile == rows[0].id && launch.details(for:items[0]).isEmpty && launch.task == .ask,"Isolate drafts on the same project")
            let removing = try ShortcutChangeSet(before:launch.snapshot,after:Array(items.dropFirst()))
            require(launch.willClearDrafts(removing),"Warn about drafts under other accounts without revealing names or text")
            let alias = try ProjectLink(label:"Savings",folder:items[0].folder,thread:items[0].thread)
            let rename = try ShortcutChangeSet.edit(items[0],to:alias,in:launch.snapshot)
            require(!launch.willClearDrafts(rename),"A label-only edit preserves all project drafts")
            launch.updateDetails("Separate personal note",for:items[0])
            let restored = await manager.apply(try .init(before:manager.snapshot,after:initial,undo:true),launch:launch)
            require(restored && launch.currentProfile == rows[1].id && launch.details(for:items[0]).hasPrefix("How can") && launch.task == .suggest,"Undo an account choice restores the correct draft")
            launch.filter = "wallet engin"
            require(launch.visible == [items[0]],"Cross-match a project name and an active account term")
            manager.hidden = true
            require(launch.visible.isEmpty,"Hidden account names cannot be inferred through search")
            manager.hidden = false
            launch.resetFilters()
            launch.draftsOnly = true
            require(launch.visible.count == 1,"Filter active-account drafts")
            launch.draftsOnly = false
            let disk = try await manager.vault.load()
            require(disk.book == initial,"Reload account choices")
            studio.openCodex(.draft(items[0],.suggest))
            if case .handoff(let ticket) = studio.sheet {
                require(studio.canAccept(ticket),"Review account before external handoff")
                await settle(490)
                snap("Handoff",sheet:true)
                launch.task = .change
                launch.task = .suggest
                require(!studio.canAccept(ticket),"A changed draft invalidates the external handoff")
                studio.sheet = nil
                require(!studio.canAccept(ticket),"A dismissed handoff cannot be replayed")
            } else { require(false,"Review account before handoff") }
            studio.sheet = nil
            await settle(490)
            launch.focusDetail = true
            await settle()
            snap("Focus")
            launch.focusDetail = false
            window.appearance = NSAppearance(named:.darkAqua)
            await settle(410)
            snap("Dark")
            window.setContentSize(.init(width:830,height:560))
            await settle(470)
            snap("Small")
            studio.sheet = .accounts
            await settle(550)
            snap("SmallAccounts",sheet:true)
            studio.sheet = nil
            await settle(520)
            studio.sheet = .credits
            await settle(520)
            snap("Credits",sheet:true)
            studio.sheet = nil
        } catch { require(false,"Could not exercise account changes") }
    }
}
#endif
