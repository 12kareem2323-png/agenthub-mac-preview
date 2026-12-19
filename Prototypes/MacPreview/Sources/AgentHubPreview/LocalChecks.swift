#if PREVIEW_QA
import AppKit
import SwiftUI
import DemoModel
import LocalCompute

extension PreviewChecks {
    func localChecks() async {
        let model = studio.localAI, launch = studio.launch
        window.appearance = NSAppearance(named:.aqua)
        window.setContentSize(.init(width:1260,height:817))
        await settle(550)
        launch.usingExamples = true
        guard let wallet = launch.selected else { require(false,"Choose a project"); return }
        let note = "The wallet team   meets on Friday.  Review the offline screen."
        launch.updateDetails(note,for:wallet)
        await settle(420)
        snap("Project")
        studio.present(.localAI)
        await settle(670)
        require(window.attachedSheet != nil && model.input == note,"Open only the current draft in Local AI")
        let info = model.resources
        log("Runtime \(NativeModel.available), memory \(info.ram) GiB, estimated \(info.available/mebibyte) MiB available, pressure normal \(info.normalPressure), disk \(info.disk/gibibyte) GiB")
        require(info.ram > 0 && info.available > 0 && info.disk > 0,"Sandbox can read memory and disk estimates")
        require(!model.busy && !model.permission && model.preview == nil,"Local AI is off on first open")
        snap("Selector",sheet:true)
        model.mode = .limit
        model.generate()
        await settle(340)
        require(!model.busy && model.preview == nil && launch.details(for:wallet) == note,"A reported limit does not give consent")
        snap("Quota",sheet:true)
        let request = LocalWorkspace.Prompt.download(model.selected)
        model.prompt = request
        await settle(340)
        snap("Consent",sheet:true)
        model.decline()
        await settle(380)
        require(model.prompt == nil && !model.busy && !model.hasFile,"Decline a download without creating a model")
        model.input = "My separate note, still in progress."
        model.toggleExample()
        require(model.showingExample && !model.input.isEmpty,"Show an example in a separate note")
        model.tidySpaces()
        await settle(380)
        snap("Practice",sheet:true)
        require(model.preview != nil && !model.use(launch) && launch.details(for:wallet) == note,
                "An example cannot replace the project draft")
        model.toggleExample()
        require(!model.showingExample && model.input == "My separate note, still in progress." && model.preview == nil,
                "Switch back from an example without losing an unsaved note")
        model.input = note
        model.tidySpaces()
        await settle(500)
        require(model.result == nil && model.tidy != nil && note == launch.details(for:wallet),"Separate rules from AI and the original draft")
        snap("Manual",sheet:true)
        require(model.use(launch) && launch.canUndoSuggestion(wallet),"Apply after explicit review")
        require(!model.use(launch),"A stale review cannot be used a second time")
        studio.sheet = nil
        await settle(510)
        snap("Applied")
        launch.undoSuggestion(wallet)
        require(launch.details(for:wallet) == note && !launch.canUndoSuggestion(wallet),"Undo a local change losslessly")
        launch.applySuggestion("Friday at 10",to:wallet,ai:true)
        launch.applySuggestion("Friday at ten",to:wallet,ai:false)
        require(launch.assisted(wallet),"A second edit preserves AI origin")
        launch.undoSuggestion(wallet)
        require(launch.assisted(wallet) && launch.details(for:wallet) == "Friday at 10","Undo restores AI origin")
        launch.updateDetails("Friday at 10 am",for:wallet)
        require(launch.assisted(wallet),"Small wording changes preserve the warning")
        launch.updateDetails("",for:wallet)
        require(!launch.assisted(wallet),"Starting over resets AI origin")
        launch.updateDetails(note,for:wallet)
        launch.updateDetails(String(repeating:"x",count:9500),for:wallet)
        require(launch.details(for:wallet) == note && launch.pasteRejected(wallet),"Keep original Mac draft on a huge paste")
        require(!studio.copyRequest(for:wallet),"Reject stale copy when a paste was rejected")
        launch.updateDetails(note,for:wallet)
        require(!launch.pasteRejected(wallet),"Explicitly keep the previous text to resume")
        launch.updateDetails(note,for:wallet)
        model.open(launch)
        model.tidySpaces()
        require(model.matches(launch) && model.preview != nil,"Bind suggestion to unchanged task")
        launch.task = .change
        require(!model.matches(launch),"Do not reuse a suggestion for a different request type")
        launch.task = .ask
        require(!model.matches(launch),"Restoring a request type still requires a new review")
        model.open(launch)
        model.tidySpaces()
        launch.updateDetails("A different draft",for:wallet)
        launch.updateDetails(note,for:wallet)
        require(!model.matches(launch),"Restoring identical text does not revive a review")
        model.open(launch)
        model.tidySpaces()
        launch.updateDetails(String(repeating:"q",count:8200),for:wallet)
        require(!model.matches(launch),"Reject pending suggestion after a rejected paste")
        launch.updateDetails(note,for:wallet)
        model.close()
        let atlas = launch.entries[1]
        launch.selection = atlas.id
        launch.updateDetails("Draft two",for:atlas)
        launch.draftsOnly = true
        launch.updateDetails("",for:atlas)
        require(!launch.draftsOnly && launch.selected == atlas,"Clearing a filtered draft keeps its editor in place")
        launch.updateDetails("Edited second draft",for:atlas)
        require(launch.details(for:wallet) == note && launch.details(for:atlas) == "Edited second draft",
                "Retyping cannot change a neighbouring draft")
        launch.selection = wallet.id
        window.appearance = NSAppearance(named:.darkAqua)
        window.setContentSize(.init(width:860,height:570))
        await settle(410)
        studio.present(.localAI)
        await settle(650)
        snap("Night",sheet:true)
        model.tidySpaces()
        let earlier = model.visit
        launch.selection = launch.visible.last?.id
        await settle(600)
        require(earlier != model.visit && model.input.isEmpty && model.preview == nil && studio.sheet == nil,
                "Leaving a project invalidates the suggestion")
        launch.selection = wallet.id
        studio.present(.localAI)
        await settle(540)
        model.toggleExample()
        model.prompt = .download(model.selected)
        model.permission = true
        model.tidySpaces()
        studio.closeForLock()
        await settle(510)
        require(!model.showingExample && model.input.isEmpty && model.result == nil && !model.permission && model.prompt == nil,"Lock clears work and revokes pending consent")
        require(launch.details(for:wallet) == note,"Lock keeps the original draft")
    }
}
#endif
