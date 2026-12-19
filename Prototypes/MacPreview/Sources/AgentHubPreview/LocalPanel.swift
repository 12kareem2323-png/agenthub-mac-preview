import AppKit
import SwiftUI
import LocalCompute

/// Editing, consent and results share a single sheet. No nested approval after unlock.
struct LocalPanel:View {
    @Bindable var studio:Studio
    @Bindable var model:LocalWorkspace
    @ViewState private var expanded = false
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Glyph(name:"cpu",tone:"jade",side:39)
                VStack(alignment:.leading,spacing:3) {
                    Text("Local AI").font(.system(size:21,weight:.bold))
                    Text(verbatim:model.projectCaption + "  ·  " + model.accountCaption)
                        .font(.system(size:12.5)).foregroundStyle(Color.sub).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                if model.busy {
                    ActionButton(title:"Cancel task",icon:"stop.circle",compact:true) { model.cancel() }
                }
                ActionButton(title:"Close",compact:true) { studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,21).padding(.vertical,15).background(Color.surface)
            Hairline()
            if let request = model.prompt {
                confirmation(request)
            } else {
                HStack(spacing:0) {
                    ScrollView { models.padding(18) }
                        .frame(width:298).frame(maxHeight:.infinity).background(Color.rail)
                    Hairline(vertical:true)
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(alignment:.leading,spacing:15) {
                                editor
                                if let result = model.preview { suggestion(result).id("result") }
                                if let message = model.issue { status(message,warn:true).id("issue") }
                                else if let message = model.notice { status(message,warn:false).id("notice") }
                            }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
                        }
                        .onChange(of:model.preview) { _,v in if v != nil { scroll.scrollTo("result",anchor:.bottom) } }
                        .onChange(of:model.issue) { _,v in if v != nil { scroll.scrollTo("issue",anchor:.bottom) } }
                    }
                }
            }
            Hairline()
            HStack(spacing:8) {
                Image(systemName:"lock.shield").foregroundStyle(Color.sea)
                Text(model.busy ? "Closing or locking the app stops this task." : "Only the note is processed. Nothing here can send a reply or change project files.")
                    .font(.system(size:12)).foregroundStyle(Color.sub)
                Spacer()
            }.padding(.horizontal,20).padding(.vertical,12).background(Color.surface)
        }
        .frame(width:764,height:max(440,min(616,(NSScreen.main?.visibleFrame.height ?? 800)-118)))
        .background(Color.canvas)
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

    private var models:some View {
        let current = model.selected
        let info = model.resources
        return VStack(alignment:.leading,spacing:14) {
            HStack {
                MiniTitle("This Mac")
                Spacer()
                TinyButton(icon:"arrow.clockwise",label:"Check memory and storage again",size:13) { model.refresh() }
            }
            VStack(alignment:.leading,spacing:5) {
                Text("\(info.ram) GB  ·  \(info.processor.rawValue)").font(.system(size:17.5,weight:.semibold))
                Text("\(ModelProfile.describe(info.available)) available memory, estimated").foregroundStyle(Color.sub)
                Text("\(ModelProfile.describe(info.disk)) free on disk").foregroundStyle(Color.sub)
            }.font(.system(size:12.3))
            Hairline()
            MiniTitle("Choose a model")
            Menu {
                ForEach(ModelProfile.catalogue) { option in
                    Button { model.choose(option) } label:{
                        let hint = !info.fitsHardware(option) ? " · \(option.minimumGiB) GB RAM needed"
                            : model.installed.contains(option.id) ? " · On this Mac"
                            : option == model.suggested ? " · Suggested" : " · " + option.downloadSize
                        Text(option.name + hint)
                    }.disabled(!info.fitsHardware(option))
                }
            } label:{
                HStack {
                    Image(systemName:"shippingbox").foregroundStyle(Color.sea)
                    Text(current.name).fontWeight(.semibold)
                    Spacer()
                    Image(systemName:"chevron.up.chevron.down").font(.caption)
                }.padding(12).background(Color.surface,in:RoundedRectangle(cornerRadius:10)).contentShape(Rectangle())
            }.menuIndicator(.hidden).buttonStyle(.plain).disabled(model.busy)
                .accessibilityLabel("Model").accessibilityValue(current.name)
            VStack(alignment:.leading,spacing:7) {
                if current == model.suggested {
                    Label("Suggested for this Mac",systemImage:"checkmark.circle").foregroundStyle(Color.sea)
                } else if let best = model.suggested {
                    Button("Use suggested " + best.name) { model.choose(best) }
                        .buttonStyle(.plain).foregroundStyle(Color.sea).disabled(model.busy)
                }
                detail("File size",current.downloadSize)
                detail("Memory budget",current.memoryLimit)
                detail("CPU limit","\(info.threads) threads")
            }.font(.system(size:12.3,weight:.medium))
            if !NativeModel.available {
                status(ComputeProblem.unavailable.rawValue,warn:true)
            } else if let phase = model.progress {
                progress(phase)
            } else if model.hasFile {
                if model.hasCopy {
                    Label("Saved on this Mac",systemImage:"internaldrive").fontWeight(.medium).foregroundStyle(Color.sea)
                } else {
                    status("Check this copy’s size and permissions. You can remove the app’s copy and try again.",warn:true)
                }
                Button("Remove local copy…",role:.destructive) { model.prompt = .remove(current) }
                    .buttonStyle(.plain).font(.system(size:12)).foregroundStyle(Color.removed).disabled(model.busy)
            } else if let reason = info.downloadBlock(current) {
                status(reason.rawValue,warn:true)
            } else {
                VStack(spacing:8) {
                    ActionButton(title:"Download " + current.downloadSize + "…",icon:"arrow.down.circle",primary:true,titleWidth:211) {
                        model.prompt = .download(current)
                    }
                    ActionButton(title:"Use an existing file…",icon:"folder",titleWidth:211) { model.chooseFile() }
                }.disabled(model.busy)
            }
            if let reason = info.runBlock(current), reason != .hardware || model.hasFile {
                status(reason.rawValue,warn:true)
            }
            DisclosureGroup("Model details",isExpanded:$expanded) {
                VStack(alignment:.leading,spacing:6) {
                    Text("Qwen3 · Apache 2.0").fontWeight(.medium)
                    Text("Source · Ollama registry and its Cloudflare storage")
                    Text("Each use starts a new session. The model is released afterwards.")
                    Text("SHA-256").fontWeight(.medium)
                    Text(verbatim:current.sha256).font(.system(size:10.5,design:.monospaced)).textSelection(.enabled)
                    Text("If you use Ollama, press ⇧⌘G in the file picker and enter ~/.ollama/models/blobs. Look for sha256- followed by this digest.")
                }.lineSpacing(2).padding(.top,5).fixedSize(horizontal:false,vertical:true)
            }.font(.system(size:12.2)).foregroundStyle(Color.sub)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func detail(_ label:String,_ value:String) -> some View {
        HStack { Text(label).foregroundStyle(Color.sub); Spacer(); Text(value).monospacedDigit() }
    }

    private var editor:some View {
        VStack(alignment:.leading,spacing:14) {
            Picker("Work mode",selection:$model.mode) {
                ForEach(LocalWorkspace.Mode.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large).disabled(model.busy)
            Text(model.mode == .limit ? "Use this when Codex reports a limit. AgentHub can’t see your quota. Only this text task switches to the Mac." :
                    "Turn a short note into a suggestion. You can try a simple spacing clean-up without installing a model.")
                .font(.system(size:13)).lineSpacing(2).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            HStack {
                MiniTitle(model.showingExample ? "Example note" : "Your note")
                Spacer()
                Button(model.showingExample ? "Back to my note" : "Use an example") { model.toggleExample() }.buttonStyle(.plain).foregroundStyle(Color.sea)
                    .font(.system(size:12.5,weight:.semibold)).disabled(model.busy)
            }
            TextField("Paste a short note or type a reply…",text:$model.input,axis:.vertical)
                .accessibilityLabel(model.showingExample ? "Practice note" : "Note to process on this Mac").lineLimit(4...6)
                .font(.system(size:14)).textFieldStyle(.plain).padding(12)
                .background(Color.surface,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(Color.stroke)).disabled(model.busy)
            HStack {
                Text(model.oversized ? "Use up to 1,200 characters and 3,000 bytes." : "Leave out keys and personal details.")
                    .fixedSize(horizontal:false,vertical:true)
                Spacer()
                Text("\(model.input.count) / 1,200").monospacedDigit()
            }.font(.system(size:12)).foregroundStyle(model.oversized ? Color.warn : Color.sub)
            Menu {
                ForEach(TextJob.allCases) { choice in
                    Button { model.job = choice } label:{
                        if choice == model.job { Label(choice.rawValue,systemImage:"checkmark") }
                        else { Text(choice.rawValue) }
                    }
                }
            } label:{
                HStack(spacing:9) {
                    Text("Task").foregroundStyle(Color.sub)
                    Text(model.job.rawValue).fontWeight(.semibold).foregroundStyle(Color.ink)
                    Spacer()
                    Image(systemName:"chevron.up.chevron.down").font(.caption)
                }.padding(.horizontal,11).frame(height:34).background(Color.surface,in:RoundedRectangle(cornerRadius:9))
                    .overlay(RoundedRectangle(cornerRadius:9).strokeBorder(Color.stroke)).contentShape(Rectangle())
            }.menuIndicator(.hidden).buttonStyle(.plain).disabled(model.busy)
                .accessibilityLabel("Task").accessibilityValue(model.job.rawValue)
            Toggle(isOn:$model.permission) {
                VStack(alignment:.leading,spacing:3) {
                    Text("Allow local AI for this session").fontWeight(.semibold)
                    Text("Turns off when you close this panel or lock the app.")
                        .font(.system(size:12)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                }
            }.toggleStyle(.switch).disabled(!NativeModel.available || !model.hasCopy || model.busy)
            HStack(spacing:9) {
                ActionButton(title:model.mode == .limit ? "Run fallback" : "Run on Mac",icon:"play.fill",primary:true) { model.generate() }
                    .disabled(!model.canRun)
                ActionButton(title:"Tidy spacing",icon:"text.alignleft") { model.tidySpaces() }
                    .disabled(model.busy || model.oversized || model.input.isEmpty)
            }
            if !model.hasCopy && !model.busy {
                Text("For AI tasks, choose a model on the left. Tidy spacing works straight away.")
                    .font(.system(size:12.2)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private func suggestion(_ result:String) -> some View {
        VStack(alignment:.leading,spacing:11) {
            Label(model.source ?? "Suggestion",systemImage:model.result == nil ? "text.alignleft" : "sparkles")
                .font(.system(size:12.4,weight:.semibold)).foregroundStyle(Color.sea)
            Text(verbatim:result).font(.system(size:14)).lineSpacing(2).textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
            if model.showingExample {
                Button("Back to my note") { model.toggleExample() }.buttonStyle(.plain).foregroundStyle(Color.sea)
            } else if model.item != nil {
                ActionButton(title:"Use in draft",icon:"pencil",primary:true,compact:true) {
                    if model.use(studio.launch) { studio.sheet = nil }
                }.disabled(!model.matches(studio.launch))
            }
            Text(model.showingExample ? "This is a practice result. Your own note is unchanged." :
                    model.item == nil ? "Select the text to copy it, or open a project to use its draft." :
                    "Review before using. You can undo this change in the draft.")
                .font(.system(size:12)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
        }.padding(13).frame(maxWidth:.infinity,alignment:.leading).background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
    }

    @ViewBuilder private func progress(_ phase:LocalStage) -> some View {
        VStack(alignment:.leading,spacing:8) {
            switch phase {
            case .processing:
                ProgressView("Writing a suggestion…").controlSize(.small)
            case .downloading(let stage),.verifying(let stage):
                let downloading = phase == .downloading(stage)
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
                    .font(.caption).foregroundStyle(Color.sub).monospacedDigit()
            }
        }
    }
    private func status(_ value:String,warn:Bool) -> some View {
        HStack(alignment:.top,spacing:7) {
            Image(systemName:warn ? "exclamationmark.circle" : "info.circle")
            Text(verbatim:value).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }.font(.system(size:12.3)).foregroundStyle(warn ? Color.warn : Color.sea)
            .padding(11).frame(maxWidth:.infinity,alignment:.leading)
            .background(warn ? Color.warnSoft : Color.pickedSoft,in:RoundedRectangle(cornerRadius:10))
    }

    private func confirmation(_ request:LocalWorkspace.Prompt) -> some View {
        let option = request.model
        let kind = request.isRemoval ? "Remove" : request.isFile ? "Verify and copy" : "Download"
        return ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Label(kind + " " + option.name + "?",systemImage:request.isRemoval ? "trash" : "shippingbox")
                    .font(.system(size:21,weight:.bold))
                if request.isRemoval {
                    Text("This removes only the \(option.downloadSize) copy stored by AgentHub. Originals selected in Finder stay where they are. You’ll need to add the model again to use it.")
                } else {
                    Text(request.isFile ? "AgentHub will read the file you selected and save a verified copy in its own folder. No file location is remembered." :
                            "AgentHub will request this file from \(ModelProfile.host) and Ollama’s Cloudflare storage. Your notes, accounts and projects stay on your Mac.")
                    Text("The file needs \(option.downloadSize) of additional disk space. The memory budget for a task is \(option.memoryLimit). Large models take longer to load.")
                    Text("Apache 2.0  ·  SHA-256").fontWeight(.semibold)
                    Text(verbatim:option.sha256).font(.system(size:11.5,design:.monospaced))
                        .lineLimit(1).minimumScaleFactor(0.87).textSelection(.enabled)
                    Text("Local processing stays off until you enable it.").foregroundStyle(Color.sea)
                }
                HStack {
                    ActionButton(title:"Cancel",icon:"xmark") { model.decline() }
                    Spacer()
                    if request.isRemoval {
                        Button("Remove app copy",role:.destructive) { model.confirm(request) }.controlSize(.large)
                    } else {
                        ActionButton(title:kind + " " + option.downloadSize,icon:request.isFile ? "checkmark.shield" : "arrow.down.circle",primary:true) { model.confirm(request) }
                    }
                }.padding(.top,7)
            }.lineSpacing(3).fixedSize(horizontal:false,vertical:true).padding(24)
                .background(Color.surface,in:RoundedRectangle(cornerRadius:16))
                .frame(maxWidth:520).padding(.vertical,32).frame(maxWidth:.infinity)
        }
    }
}
