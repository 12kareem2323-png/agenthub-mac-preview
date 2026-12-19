import SwiftUI
import LocalCompute

/// The catalogue is useful for planning even in builds without a local engine.
struct LocalModelSetup:View {
    @Bindable var model:LocalWorkspace
    private var info:MacResources { model.resources }
    private var current:ModelProfile { model.selected }
    private var locked:Bool { model.busy || model.checkingInventory || model.preview != nil }

    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Optional model").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                TinyButton(icon:"arrow.clockwise",label:"Check memory, storage and saved models again",size:13) {
                    model.refresh()
                }.disabled(model.busy || model.checkingInventory)
            }
            chooser
            VStack(alignment:.leading,spacing:7) {
                if let best = model.suggested, info.runBlock(best) == nil {
                    if best == current {
                        Label("Suggested for this Mac",systemImage:"checkmark.circle").foregroundStyle(Color.sea)
                    } else {
                        Button("Use suggested " + best.name) { model.choose(best) }
                            .buttonStyle(.plain).foregroundStyle(Color.sea).disabled(locked)
                    }
                }
                detail("File size",current.downloadSize)
                detail("Memory budget",current.memoryLimit)
                detail("Minimum RAM","\(current.minimumGiB) GB")
            }.font(.callout.weight(.medium))
            if model.preview != nil {
                Text("Finish reviewing your note to change models.").font(.callout).foregroundStyle(Color.sub)
            } else if !model.busy {
                installation
            }
            Hairline()
            VStack(alignment:.leading,spacing:7) {
                MiniTitle("This Mac").accessibilityAddTraits(.isHeader)
                Text("\(info.ram) GB  ·  \(info.processor.rawValue)").font(.headline)
                detail("Est. available memory",ModelProfile.describe(info.available))
                detail("Free disk space",ModelProfile.describe(info.disk))
            }.font(.callout)
            DisclosureGroup("Model details",isExpanded:$model.detailOpen) {
                VStack(alignment:.leading,spacing:7) {
                    Text("Qwen3 · Apache 2.0").fontWeight(.semibold)
                    Text("Source · Ollama registry and its Cloudflare storage")
                    detail("CPU limit",info.threads == 1 ? "1 thread" : "\(info.threads) threads")
                    Text("The model unloads after each task. A larger model can take longer to respond.")
                    Text("SHA-256").fontWeight(.semibold)
                    Text(verbatim:current.sha256).font(.caption.monospaced()).textSelection(.enabled)
                    Text("For Ollama files, press ⇧⌘G in the file picker and enter ~/.ollama/models/blobs. Look for sha256- followed by this digest.")
                }.lineSpacing(2).padding(.top,5).fixedSize(horizontal:false,vertical:true)
            }.font(.callout).foregroundStyle(Color.sub)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }

    private var chooser:some View {
        Menu {
            ForEach(ModelProfile.catalogue) { option in
                Button { model.choose(option) } label:{
                    if current == option {
                        Label(optionLabel(option),systemImage:"checkmark")
                    } else {
                        Text(optionLabel(option))
                    }
                }.disabled(!info.fitsHardware(option) && !model.available.contains(option.id))
            }
        } label:{
            HStack {
                Image(systemName:"shippingbox").foregroundStyle(Color.sea)
                Text(current.name).fontWeight(.semibold)
                Spacer()
                Image(systemName:"chevron.up.chevron.down").font(.caption)
            }.padding(11).background(Color.surface,in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.stroke))
                .contentShape(Rectangle())
        }.menuIndicator(.hidden).buttonStyle(.plain).disabled(locked)
            .accessibilityLabel("Model").accessibilityValue(current.name)
            .accessibilityIdentifier("local.model")
    }

    private func optionLabel(_ option:ModelProfile) -> String {
        let name = option.name + " · " + option.downloadSize
        if !info.fitsHardware(option) { return name + " · Needs \(option.minimumGiB) GB RAM" }
        if model.installed.contains(option.id) { return name + " · Saved" }
        if model.available.contains(option.id) { return name + " · Check copy" }
        if info.downloadBlock(option) == .storage { return name + " · Low disk space" }
        if option == model.suggested && info.runBlock(option) == nil { return name + " · Suggested" }
        return name
    }

    @ViewBuilder private var installation:some View {
        if !NativeModel.available {
            LocalMessage(value:"Compare model sizes here. This build can’t install or run them.")
        } else if model.checkingInventory {
            ProgressView("Checking this Mac…").controlSize(.small)
        } else {
            if let reason = info.runBlock(current), model.hasFile || info.downloadBlock(current) == nil {
                LocalMessage(value:reason.rawValue,warn:true)
            }
            if model.hasFile {
                if model.hasCopy {
                    Label("Saved on this Mac",systemImage:"internaldrive").fontWeight(.medium).foregroundStyle(Color.sea)
                } else {
                    LocalMessage(value:"Check the file size and permissions. You can remove the app’s copy and try again.",warn:true)
                }
                Button("Remove local copy…",role:.destructive) { model.review(.remove(current)) }
                    .buttonStyle(.plain).font(.callout).foregroundStyle(Color.removed)
            } else if let reason = info.downloadBlock(current) {
                LocalMessage(value:reason.rawValue,warn:true)
            } else {
                VStack(spacing:8) {
                    ActionButton(title:"Download " + current.downloadSize + "…",icon:"arrow.down.circle",titleWidth:216) {
                        model.review(.download(current))
                    }.accessibilityIdentifier("local.download")
                    ActionButton(title:"Use an existing file…",icon:"folder",titleWidth:216) { model.chooseFile() }
                        .accessibilityIdentifier("local.import")
                }
            }
        }
    }

    private func detail(_ label:String,_ value:String) -> some View {
        HStack {
            Text(label).foregroundStyle(Color.sub)
            Spacer(minLength:5)
            Text(value).monospacedDigit()
        }.accessibilityElement(children:.combine)
    }
}

struct LocalConfirmation:View {
    let model:LocalWorkspace
    let decision:LocalWorkspace.Decision
    private var request:LocalWorkspace.Prompt { decision.action }
    private var option:ModelProfile { request.model }
    private var kind:String { request.isRemoval ? "Remove" : request.isFile ? "Verify and copy" : "Download" }

    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Label(kind + " " + option.name + "?",systemImage:request.isRemoval ? "trash" : "shippingbox")
                    .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if request.isRemoval {
                    Text("Only AgentHub’s copy will be removed. The original file in Finder stays where it is. You’ll need to add the model again to use it.")
                } else {
                    Text(request.isFile ? "AgentHub will verify the file you chose and save its own copy. The original stays in Finder. AgentHub won’t remember the file location." :
                            "AgentHub will request this file from \(ModelProfile.host) and Ollama’s Cloudflare storage. Your notes, accounts and projects stay on your Mac.")
                    HStack {
                        Label(option.downloadSize + " on disk",systemImage:"internaldrive")
                        Spacer()
                        Label(option.memoryLimit + " memory budget",systemImage:"memorychip")
                    }.font(.body.weight(.medium))
                    VStack(alignment:.leading,spacing:5) {
                        Text("Apache 2.0  ·  SHA-256").font(.callout.weight(.semibold))
                        Text(verbatim:option.sha256).font(.callout.monospaced()).textSelection(.enabled)
                    }.foregroundStyle(Color.sub)
                    Label("AI stays off until you allow it for this session.",systemImage:"lock")
                        .foregroundStyle(Color.sea)
                }
                Hairline()
                HStack {
                    ActionButton(title:"Cancel") { model.decline(decision) }
                        .keyboardShortcut(.cancelAction).accessibilityIdentifier("local.decline")
                    Spacer()
                    if request.isRemoval {
                        Button("Remove app copy",role:.destructive) { model.confirm(decision) }.controlSize(.large).disabled(!model.canConfirm(decision))
                    } else {
                        ActionButton(title:kind + " " + option.downloadSize,icon:request.isFile ? "checkmark.shield" : "arrow.down.circle",primary:true) {
                            model.confirm(decision)
                        }.disabled(!model.canConfirm(decision))
                    }
                }
            }.lineSpacing(3).fixedSize(horizontal:false,vertical:true).padding(24)
                .background(Color.surface,in:RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.stroke))
                .frame(maxWidth:560).padding(.vertical,24).frame(maxWidth:.infinity)
        }
    }
}
