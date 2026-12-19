import AppKit
import SwiftUI
import LocalCompute

/// Keep the editable note first. Downloading a model is a separate, optional action.
struct LocalPanel:View {
    @Bindable var studio:Studio
    @Bindable var model:LocalWorkspace
    @FocusState private var editing:Bool
    @AccessibilityFocusState private var reviewFocused:Bool
    @AccessibilityFocusState private var feedbackFocused:Bool

    var body:some View {
        VStack(spacing:0) {
            header
            Hairline()
            if let decision = model.prompt {
                LocalConfirmation(model:model,decision:decision).id(decision.id)
            } else {
                HStack(spacing:0) {
                    workspace
                    Hairline(vertical:true)
                    ScrollView { LocalModelSetup(model:model).padding(18) }
                        .frame(width:285).frame(maxHeight:.infinity).background(Color.rail)
                }
            }
            Hairline()
            Label(footer,systemImage:"lock.shield").font(.callout).foregroundStyle(Color.sub)
                .frame(maxWidth:.infinity,alignment:.leading)
                .padding(.horizontal,20).padding(.vertical,12).background(Color.surface)
        }
        .frame(width:784,height:max(440,min(616,(NSScreen.main?.visibleFrame.height ?? 800)-118)))
        .background(Color.canvas)
        .interactiveDismissDisabled(model.prompt != nil || model.busy || model.preview != nil)
        .onChange(of:studio.launch.selected) { _,_ in closeIfChanged() }
        .onChange(of:studio.launch.draftRevision) { _,_ in closeIfChanged() }
        .onChange(of:studio.launch.currentProfile) { _,_ in closeIfChanged() }
        .onChange(of:studio.launch.usingExamples) { _,_ in closeIfChanged() }
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in model.refresh() }
    }

    private func closeIfChanged() {
        if case .localAI = studio.sheet, !model.matches(studio.launch) { studio.sheet = nil }
    }

    private var footer:String {
        if model.busy { return "Closing this panel or locking the app cancels work in progress." }
        if model.prompt != nil { return "Press Escape to cancel and return to your note." }
        return "Your note stays on this Mac. AgentHub can’t send a reply or change project files here."
    }

    private var header:some View {
        HStack(spacing:12) {
            Glyph(name:"cpu",tone:"jade",side:39)
            VStack(alignment:.leading,spacing:3) {
                Text("Local AI").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(verbatim:model.projectCaption + "  ·  " + model.accountCaption)
                    .font(.callout).foregroundStyle(Color.sub).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if model.busy && model.progress != nil {
                ActionButton(title:model.stopping ? "Stopping…" : "Cancel task",icon:"stop.circle",compact:true) { model.cancel() }
                    .disabled(model.stopping).keyboardShortcut(.cancelAction)
            }
            if model.prompt == nil {
                ActionButton(title:"Close",compact:true) { studio.sheet = nil }
                    .keyboardShortcut(!model.busy && model.preview == nil ? .cancelAction : nil)
                    .help("Close Local AI and clear this session")
            }
        }.padding(.horizontal,21).padding(.vertical,15).background(Color.surface)
    }

    private var workspace:some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    note.id("note")
                    if model.busy {
                        LocalJobProgress(model:model).id("progress")
                    } else if let result = model.preview {
                        review(result).id("review")
                    } else {
                        HStack(spacing:12) {
                            ActionButton(title:"Tidy spacing",icon:"text.alignleft",primary:!model.hasCopy || !NativeModel.available) {
                                editing = false
                                model.tidySpaces()
                            }
                            .disabled(!model.canTidy)
                            .keyboardShortcut("t",modifiers:[.command,.shift])
                            .help("Preview spacing changes without using AI  ⇧⌘T")
                            .accessibilityIdentifier("local.tidy")
                            Text("No AI or download needed.").font(.callout).foregroundStyle(Color.sub)
                        }
                        Hairline()
                        LocalTaskControls(model:model)
                    }
                    if let message = model.issue ?? model.notice {
                        LocalMessage(value:message,warn:model.issue != nil)
                            .accessibilityFocused($feedbackFocused).id("feedback")
                    }
                }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
            }
            .onChange(of:model.preview) { _,value in
                if value != nil {
                    editing = false
                    scroll.scrollTo("review",anchor:.top)
                    reviewFocused = true
                }
            }
            .onChange(of:model.issue ?? model.notice) { _,value in
                if value != nil {
                    scroll.scrollTo("feedback",anchor:.bottom)
                    feedbackFocused = true
                }
            }
            .onChange(of:model.busy) { _,busy in
                if busy { editing = false; scroll.scrollTo("progress") }
            }
            .onChange(of:model.showingExample) { _,_ in scroll.scrollTo("note",anchor:.top) }
            .onChange(of:editing) { _,focused in
                if focused { scroll.scrollTo("note",anchor:.top) }
            }
        }
    }

    private var note:some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Text(model.showingExample ? "Example note" : "Your note")
                    .font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if model.preview == nil {
                    ActionButton(title:model.showingExample ? "Back to my note" : "Use an example",
                                 icon:model.showingExample ? "arrow.uturn.backward" : "doc.text",
                                 primary:model.input.isEmpty,compact:true) {
                        editing = false
                        model.toggleExample()
                    }.disabled(model.busy || model.rejectedNote).accessibilityIdentifier("local.example")
                } else if model.showingExample {
                    Pill(title:"Practice",symbol:"text.book.closed",foreground:.sea,background:.pickedSoft)
                }
            }
            TextField("Type or paste a short note…",text:$model.input,axis:.vertical)
                .lineLimit(4...6).font(.body).textFieldStyle(.plain).focused($editing)
                .padding(12).background(Color.surface,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(
                    model.oversized ? Color.warn : editing ? Color.sea : Color.stroke,
                    lineWidth:editing || model.oversized ? 1.6 : 1))
                .disabled(model.busy)
                .accessibilityLabel(model.showingExample ? "Practice note" : "Note to process on this Mac")
                .accessibilityHint("Up to 1,200 characters and 3,000 UTF-8 bytes. Leave out private details.")
                .accessibilityIdentifier("local.note")
                .id(model.showingExample)
                .id(model.editorRevision)
            if model.rejectedNote {
                Label("That paste was too large. The previous note is unchanged.",systemImage:"exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Color.warn).fixedSize(horizontal:false,vertical:true)
                Button(model.input.isEmpty ? "Try again" : "Keep previous note") {
                    model.keepNote()
                    editing = true
                }.accessibilityIdentifier("local.keepPrevious")
            }
            HStack(alignment:.firstTextBaseline) {
                if model.input.utf8.count > 3000 {
                    Text("\(model.input.utf8.count) bytes. Shorten to 3,000 bytes or less.")
                } else if model.oversized {
                    Text("Shorten to 1,200 characters or less.")
                } else {
                    Text(model.showingExample ? "Practice leaves your own note unchanged." : "Leave out keys and personal details.")
                }
                Spacer(minLength:6)
                Text("\(model.input.count) / 1,200").monospacedDigit().fixedSize()
                    .accessibilityLabel("\(model.input.count) of 1,200 characters")
            }.font(.callout).foregroundStyle(model.oversized ? Color.warn : Color.sub)
        }
    }

    private func review(_ result:String) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Label(model.source ?? "Suggestion",systemImage:model.result == nil ? "text.alignleft" : "sparkles")
                    .font(.headline).foregroundStyle(Color.sea).accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($reviewFocused)
                if let spacingChange = model.spacingChange {
                    Spacer(minLength:4)
                    Text(spacingChange).font(.callout.weight(.medium)).foregroundStyle(Color.sea)
                }
            }
            Text(verbatim:result).font(.body).lineSpacing(2).textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
            Text(reviewHint).font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            HStack {
                ActionButton(title:"Keep editing",compact:true) {
                    model.dismissReview()
                    editing = true
                }.keyboardShortcut(.cancelAction).accessibilityIdentifier("local.edit")
                Spacer(minLength:8)
                if model.showingExample {
                    ActionButton(title:"Back to my note",icon:"arrow.uturn.backward",primary:true,compact:true) {
                        model.toggleExample()
                    }.accessibilityIdentifier("local.return")
                } else if model.item != nil {
                    ActionButton(title:"Use in draft",icon:"pencil",primary:true,compact:true) {
                        if model.use(studio.launch) { studio.sheet = nil }
                    }.disabled(!model.matches(studio.launch)).accessibilityIdentifier("local.apply")
                }
            }
        }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
            .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Color.selectedLine))
    }

    private var reviewHint:String {
        if model.showingExample { return "This practice result can’t replace your draft." }
        if model.item == nil { return "Select the text and press ⌘C to copy it. Other apps may read the clipboard." }
        if model.result != nil { return "Check names, numbers and meaning. This replaces the draft text. You can undo it." }
        return "Built-in rules only. You can undo this change in your draft."
    }
}

private struct LocalTaskControls:View {
    @Bindable var model:LocalWorkspace

    private var taskHint:String {
        switch model.job {
        case .summary: "Ask for one sentence with the key decisions and remaining work."
        case .tags: "Ask for up to three short tags, separated by commas."
        case .route: "Suggest a team for the note. No ticket will be assigned."
        case .draft: "Draft a short reply. You decide what to send."
        case .clean: "Rewrite in plain English. Check the numbers and meaning."
        }
    }

    private var setupHint:String {
        if model.hasFile { return "Replace the unusable model copy or choose another model." }
        if model.resources.downloadBlock(model.selected) != nil {
            return "This model won’t fit right now. Check the requirements on the right."
        }
        if model.resources.runBlock(model.selected) != nil {
            return "You can add a model now. AI writing is paused until your Mac is ready."
        }
        return "Add a model on the right, then allow AI for this session."
    }

    var body:some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Text("AI writing").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("Work mode",selection:$model.mode) {
                    ForEach(LocalWorkspace.Mode.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                    .accessibilityIdentifier("local.mode")
            }
            if model.mode == .limit {
                Text("Choose this if Codex reports a limit. AgentHub can’t check your quota or resume a Codex task.")
                    .font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
            if !NativeModel.available {
                Text("This build supports spacing only. Summaries, tags and replies need a version with the local AI engine.")
                    .font(.body).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            } else {
                Picker("Task",selection:$model.job) {
                    ForEach(TextJob.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu).controlSize(.large).accessibilityIdentifier("local.task")
                Text(taskHint).font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                if model.checkingInventory {
                    Text("Checking saved models…").foregroundStyle(Color.sub)
                } else if !model.hasCopy {
                    LocalMessage(value:setupHint)
                } else {
                    Toggle("Allow local AI for this session",isOn:$model.permission)
                        .toggleStyle(.switch).fontWeight(.medium)
                        .accessibilityIdentifier("local.permission")
                    HStack(spacing:12) {
                        ActionButton(title:"Run on Mac",icon:"play.fill",primary:true) { model.generate() }
                            .disabled(!model.canRun).keyboardShortcut(.return,modifiers:.command)
                            .help("Run the selected task on your note  ⌘↩")
                            .accessibilityIdentifier("local.run")
                        Text(model.resources.runBlock(model.selected) == nil ?
                             "Permission ends when you close this panel or lock the app." :
                             "AI is paused. Check the model requirements and refresh.")
                            .font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }
        }
    }
}

struct LocalMessage:View {
    let value:String
    var warn = false
    var body:some View {
        HStack(alignment:.top,spacing:7) {
            Image(systemName:warn ? "exclamationmark.circle" : "info.circle").accessibilityHidden(true)
            Text(verbatim:value).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }.font(.callout).foregroundStyle(warn ? Color.warn : Color.sea)
            .padding(11).frame(maxWidth:.infinity,alignment:.leading)
            .background(warn ? Color.warnSoft : Color.pickedSoft,in:RoundedRectangle(cornerRadius:10))
            .accessibilityElement(children:.combine)
    }
}

private struct LocalJobProgress:View {
    let model:LocalWorkspace
    var body:some View {
        VStack(alignment:.leading,spacing:9) {
            if model.stopping {
                ProgressView("Stopping local work…").controlSize(.small)
            } else {
                switch model.progress {
                case .processing:
                    ProgressView("Writing a suggestion with \(model.selected.name)…").controlSize(.small)
                case .downloading(let stage),.verifying(let stage):
                    let downloading = model.progress == .downloading(stage)
                    let title = downloading ? (stage.bytes == 0 ? "Connecting to Ollama…" : "Downloading") : "Verifying the file"
                    HStack {
                        Text(title).fontWeight(.semibold)
                        Spacer(minLength:2)
                        if stage.bytes > 0 {
                            Text(stage.fraction,format:.percent.precision(.fractionLength(0))).monospacedDigit()
                        }
                    }
                    ProgressView(value:stage.fraction).accessibilityLabel(Text(title))
                    Text(ModelProfile.describe(stage.bytes) + " of " + ModelProfile.describe(stage.total))
                        .font(.callout).foregroundStyle(Color.sub).monospacedDigit()
                case nil:
                    ProgressView("Removing the app’s copy…").controlSize(.small)
                }
            }
        }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
    }
}
