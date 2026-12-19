import SwiftUI
import DemoModel

/// The local message is copied only by a button. The system URL for a new
/// Codex task is always limited to a built-in prompt and the chosen folder.
struct ProjectComposer:View {
    @Bindable var studio:Studio
    let item:ProjectLink
    @FocusState private var writing:Bool
    @ViewState private var expanded = false
    private var placeholder:String {
        switch studio.launch.task {
        case .ask: "What would you like to understand?"
        case .suggest: "What could work better for you?"
        case .change: "What should change? Start with the outcome you want."
        case .review: "Which part should Codex check first?"
        }
    }

    var body: some View {
        let launch = studio.launch
        let owner = launch.currentProfile
        let detail = launch.details(for:item)
        let over = detail.count > 1000
        let composed = try? launch.task.composed(detail)
        let rejected = launch.pasteRejected(item)
        let valid = composed != nil && !rejected
        let customised = !detail.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        let outline = RoundedRectangle(cornerRadius:16,style:.continuous)
        VStack(alignment:.leading,spacing:13) {
            VStack(alignment:.leading,spacing:14) {
                HStack(spacing:10) {
                    Label("Your draft",systemImage:"square.and.pencil")
                        .font(.system(size:13.5,weight:.semibold)).foregroundStyle(Color.ink)
                    Spacer(minLength:0)
                    if !detail.isEmpty {
                        Text("\(detail.count) / 1,000")
                            .foregroundStyle(over ? Color.warn : Color.sub).font(.system(size:12)).monospacedDigit()
                    }
                    Button { studio.present(.localAI) } label:{
                        Label("Local AI",systemImage:"cpu").padding(.horizontal,9).frame(height:27)
                            .background(Color.pickedSoft,in:Capsule())
                    }.buttonStyle(.plain).foregroundStyle(Color.sea).font(.system(size:12.5,weight:.semibold))
                        .disabled(rejected).accessibilityIdentifier("composer.local").help("Summarise, tidy or draft on this Mac  ⇧⌘L")
                }
                TextField(placeholder,text:Binding(get:{ launch.details(for:item) },set:{
                    if owner == launch.currentProfile { launch.updateDetails($0,for:item) }
                }),axis:.vertical)
                    .focused($writing).lineLimit(4...8).textFieldStyle(.plain).font(.system(size:15))
                    .accessibilityLabel("Details for " + item.label).accessibilityIdentifier("composer.input")
                    .frame(maxWidth:.infinity,alignment:.topLeading)
                if rejected {
                    VStack(alignment:.leading,spacing:6) {
                        Label("That paste was too large. The draft is unchanged.",systemImage:"exclamationmark.triangle")
                            .foregroundStyle(Color.warn)
                        Button("Keep previous text") {
                            guard owner == launch.currentProfile else { return }
                            launch.updateDetails(detail,for:item)
                        }.buttonStyle(.plain).foregroundStyle(Color.sea)
                    }
                } else if !valid {
                    Text(over ? "Shorten the draft to 1,000 characters. Copy is paused until it fits." :
                        "Check for passwords, keys, recovery words or hidden characters. Copy is paused.")
                        .font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.warn)
                        .fixedSize(horizontal:false,vertical:true)
                }
                if launch.assisted(item) || launch.canUndoSuggestion(item) {
                    HStack {
                        Text(launch.assisted(item) ? "AI-assisted draft · Check before using" : "Spacing cleaned on this Mac")
                        Spacer()
                        if launch.canUndoSuggestion(item) {
                            Button("Undo") { if owner == launch.currentProfile { launch.undoSuggestion(item) } }
                        }
                    }.font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.sea)
                }
                Hairline()
                ViewThatFits(in:.horizontal) {
                    HStack(spacing:10) { actions(customised,valid) }
                    VStack(alignment:.leading,spacing:10) { actions(customised,valid) }
                }
            }.padding(.horizontal,18).padding(.vertical,16)
                .background(Color.surface,in:outline)
                .overlay(outline.strokeBorder(writing ? Color.sea : Color.stroke,lineWidth:writing ? 1.5 : 1))
                .shadow(color:Color.black.opacity(0.03),radius:4,y:2)
            if !rejected, let composed {
                DisclosureGroup(isExpanded:$expanded) {
                    Text(verbatim:composed)
                        .font(.system(size:13.5)).lineSpacing(3).textSelection(.enabled)
                        .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
                        .padding(14).background(Color.insetField,in:RoundedRectangle(cornerRadius:10))
                } label:{
                    HStack(spacing:6) {
                        Text("Preview full request").font(.system(size:13,weight:.semibold)).foregroundStyle(Color.ink)
                        if launch.task != .change {
                            Text("·  Leave files unchanged").font(.system(size:12.5)).foregroundStyle(Color.sub)
                        } else {
                            Text("·  Ask before editing").font(.system(size:12.5)).foregroundStyle(Color.warn)
                        }
                    }.contentShape(Rectangle()).onTapGesture { expanded.toggle() }
                }.accessibilityIdentifier("composer.preview")
                Text(hint(customised))
                    .font(.system(size:12.5)).foregroundStyle(Color.sub).lineSpacing(2)
                    .fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private func hint(_ customised:Bool) -> String {
        if studio.launch.usingExamples { return "You can copy this request to your own chat. Leaving samples clears these drafts." }
        if customised || item.folder == nil {
            return "Paste with ⌘V in Codex. You choose when to send. Drafts clear when you quit."
        }
        return "Codex opens an unsent draft. Check the folder and add details before pressing Send."
    }
    @ViewBuilder private func actions(_ customised:Bool,_ valid:Bool) -> some View {
        let launch=studio.launch
        let copyFirst = launch.usingExamples
        ActionButton(title:"Copy request",icon:"doc.on.doc",primary:copyFirst) { studio.copyRequest(for:item) }
            .disabled(!valid || launch.busy)
        if launch.usingExamples {
            ActionButton(title:"Try team inbox",icon:"iphone") { studio.present(.companion) }
        } else if !customised && item.folder != nil {
            ActionButton(title:"Open draft in Codex",icon:"square.and.pencil",primary:true) {
                studio.openCodex(.draft(item,launch.task))
            }.disabled(launch.busy || !valid)
        } else if item.folder != nil {
            ActionButton(title:"Copy & open Codex",icon:"arrow.up.right",primary:true) {
                studio.openCodex(.draft(item,nil),copy:true)
            }.disabled(launch.busy || !valid)
        } else if let thread=item.thread {
            ActionButton(title:"Copy & open chat",icon:"bubble.left",primary:true) { studio.openCodex(.existing(thread),copy:true) }
                .disabled(launch.busy || !valid)
        }
    }
}
