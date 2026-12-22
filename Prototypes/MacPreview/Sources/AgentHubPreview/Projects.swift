import SwiftUI
import AppKit
import DemoModel

private extension ProjectTask {
    var concise:String {
        switch self { case .ask:"Ask"; case .suggest:"Improve"; case .change:"Change"; case .review:"Review" }
    }
}

private struct WelcomeBanner:View {
    let maySave:Bool
    let add:()->Void
    let explore:()->Void

    var body:some View {
        GeometryReader { area in
            let narrow = area.size.width < 700
            ZStack(alignment:.leading) {
                Color.rgb(0x093B3C)
                if let picture = NSImage(named:"Ridge") {
                    Image(nsImage:picture).resizable().scaledToFill()
                        .frame(width:area.size.width,height:area.size.height,alignment:.trailing)
                        .clipped().accessibilityHidden(true)
                }
                LinearGradient(stops:[
                    .init(color:.rgb(0x093B3C),location:0),
                    .init(color:Color.rgb(0x093B3C).opacity(0.93),location:0.30),
                    .init(color:Color.rgb(0x093B3C).opacity(0.69),location:0.46),
                    .init(color:.clear,location:narrow ? 0.84 : 0.70)
                ],startPoint:.leading,endPoint:.trailing)
                VStack(alignment:.leading,spacing:0) {
                    Label("Quick start",systemImage:"laptopcomputer")
                        .font(.system(size:12.5,weight:.semibold)).foregroundStyle(Color.rgb(0xBBE9DC))
                    Text("Start with a project")
                        .font(.system(size:narrow ? 29 : 34,weight:.bold)).tracking(-0.9)
                        .foregroundStyle(Color.white).padding(.top,10).accessibilityAddTraits(.isHeader)
                    Text("Add a folder or a Codex chat. Choose an account and draft your next request here.")
                        .font(.system(size:14.2)).lineSpacing(3).foregroundStyle(Color.rgb(0xE3F5F1))
                        .fixedSize(horizontal:false,vertical:true)
                        .frame(width:min(max(302,area.size.width * 0.46),390),alignment:.leading)
                        .padding(.top,8)
                    HStack(spacing:10) {
                        Button(action:add) { Label("Add project",systemImage:"plus") }
                            .buttonStyle(BannerButton(primary:true)).disabled(!maySave)
                            .accessibilityIdentifier("welcome.add").help("Add a folder or a Codex chat  ⌘N")
                        Button(action:explore) { Label("Explore samples",systemImage:"square.grid.2x2") }
                            .buttonStyle(BannerButton(primary:false))
                            .accessibilityIdentifier("welcome.examples").help("Try 12 sample projects without an account")
                    }.padding(.top,22)
                }.padding(.leading,narrow ? 23 : 30)
            }
        }.frame(height:222).clipShape(RoundedRectangle(cornerRadius:19,style:.continuous))
    }
}

private struct BannerButton:ButtonStyle {
    let primary:Bool
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:13.3,weight:.semibold)).padding(.horizontal,15)
            .frame(height:38).foregroundStyle(primary ? Color.rgb(0x063C37) : Color.white)
            .background(primary ? .white : Color.rgb(0x072E31).opacity(0.64),in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(.white.opacity(primary ? 0.05 : 0.48)))
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.5)
            .contentShape(Rectangle())
    }
}

private struct WorkspaceTool:View {
    let symbol:String
    let tone:String
    let title:String
    let detail:String
    let action:()->Void
    @ViewState private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body:some View {
        let shape = RoundedRectangle(cornerRadius:15,style:.continuous)
        Button(action:action) {
            VStack(alignment:.leading,spacing:11) {
                HStack(spacing:11) {
                    Glyph(name:symbol,tone:tone,side:34)
                    Text(title).font(.system(size:15.5,weight:.semibold)).foregroundStyle(Color.ink)
                    Spacer(minLength:0)
                    Image(systemName:"chevron.forward").font(.system(size:12.5,weight:.semibold))
                        .foregroundStyle(hovering ? Color.sea : Color.sub)
                }
                Text(detail).font(.system(size:13.3)).lineSpacing(2.5).foregroundStyle(Color.sub)
                    .fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
                    .frame(maxWidth:.infinity,minHeight:36,alignment:.topLeading)
            }.padding(.horizontal,18).padding(.vertical,16)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .background(Color.surface,in:shape)
                .overlay(shape.strokeBorder(hovering ? Color.selectedLine : Color.stroke))
                .shadow(color:Color.black.opacity(hovering ? 0.06 : 0.018),radius:hovering ? 5 : 2,y:2)
                .contentShape(shape)
        }.buttonStyle(.plain).onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration:0.15),value:hovering)
            .accessibilityElement(children:.combine).accessibilityLabel(title).accessibilityHint(detail)
    }
}

struct ProjectScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat
    var body: some View {
        @Bindable var launch = studio.launch
        if launch.loading {
            ProgressView("Opening your project list…").controlSize(.small)
        } else if launch.entries.isEmpty {
            welcome
        } else {
            HStack(spacing:0) {
                if !launch.focusDetail || launch.selected == nil {
                    SessionNavigationView(launch:launch,focusTick:studio.focusTick,
                        requestNewProject:{ studio.sheet = .addShortcut },endExamples:endExamples,
                        restore:restore,review:{ studio.sheet = .importList }) {
                    ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing:3) {
                            ForEach(launch.visible) { item in
                                SelectRow(chosen:launch.selected?.id == item.id,action:{
                                    launch.selection = item.id
                                }) {
                                    HStack(spacing:11) {
                                        shortcutIcon(item,side:32)
                                        VStack(alignment:.leading,spacing:4) {
                                            highlightedText(item.label,query:launch.filter).lineLimit(1).font(.system(size:13.5,weight:.semibold))
                                            Text(!launch.details(for:item).isEmpty ? "Draft · " + launch.task(for:item).concise : launch.usingExamples ? sampleKind(item) : kind(item))
                                                .font(.system(size:12.1)).foregroundStyle(launch.details(for:item).isEmpty ? Color.sub : Color.sea)
                                                .lineLimit(1).truncationMode(.tail)
                                        }
                                        Spacer(minLength:0)
                                    }
                                }.contextMenu {
                                    Button("Open project") { launch.selection = item.id }
                                    if !launch.usingExamples {
                                        Button("Edit shortcut…") { studio.sheet = .editShortcut(item) }
                                        Button("Choose account…") { launch.selection = item.id; studio.sheet = .accounts }
                                    }
                                } preview:{
                                    SessionHoverPreviewCard(preview:item,task:launch.task(for:item),
                                        hasDraft:!launch.details(for:item).isEmpty,account:launch.usingExamples ? "Sample" : launch.profileName(for:item))
                                }.help(item.label).id(item.id)
                            }
                        }.padding(.horizontal,9).padding(.bottom,10)
                    }
                    .onChange(of:launch.selected?.id,initial:true) { _,id in
                        if let id { proxy.scrollTo(id) }
                    }
                    .onChange(of:launch.snapshot) { _,_ in
                        if let id=launch.selected?.id { proxy.scrollTo(id) }
                    }
                    }
                    }.frame(width:listWidth).background(Color.surface)
                    Hairline(vertical:true)
                }
                if let item = launch.selected {
                    ProjectDetails(studio:studio,item:item).id(item)
                } else {
                    EmptyProjectResults(launch:launch)
                }
            }
        }
    }
    private func sampleKind(_ item:ProjectLink) -> String {
        switch item.label {
        case "Wallet Studio": "Personal finance"
        case "Atlas Studio": "Design library"
        case "Beacon API": "Offline messaging"
        case "Daily Notes": "Notes and search"
        case "Orbit Design": "Components"
        case "Tempo": "Audio player"
        case "Studio Calendar": "Team scheduling"
        case "Field Guide": "Reference app"
        case "Lab Monitor": "Sensor dashboard"
        case "Parcel": "Delivery tracking"
        case "Canvas Web": "Website"
        case "Archive": "Document browser"
        default: "Sample project"
        }
    }
    private func kind(_ item:ProjectLink) -> String {
        if studio.launch.accounts.book.active(item) != nil { return studio.launch.profileName(for:item) }
        if let provider = item.provider { return provider }
        if item.folder == nil { return "Recent chat" }
        return item.thread == nil ? "Local folder" : "Folder & recent chat"
    }
    private func endExamples() {
        studio.launch.usingExamples = false
        studio.launch.selection = nil
        studio.launch.resetFilters()
    }
    private func restore() {
        let snapshot = studio.launch.snapshot
        guard let earlier = snapshot.previous else { return }
        do { studio.sheet = .listReview(try ShortcutChangeSet(before:snapshot,after:earlier,undo:true)) }
        catch { studio.errorText = error.localizedDescription }
    }
    private var welcome: some View {
        let accounts = studio.launch.accounts.book.items.count
        let pending = studio.companion.pendingCount
        let ram = studio.localAI.resources.ram
        return ScrollView {
            VStack(alignment:.leading,spacing:20) {
                WelcomeBanner(maySave:studio.launch.maySave,add:{ studio.sheet = .addShortcut }) {
                    studio.launch.resetFilters()
                    studio.launch.usingExamples = true
                    studio.launch.selection = nil
                }
                if let problem = studio.launch.warning {
                    Notice(title:"Couldn’t load shortcuts",text:problem,warning:true)
                }
                if !studio.launch.offered.isEmpty {
                    Card {
                        choice("list.bullet","jade","Review \(studio.launch.offered.count) suggestions",
                               "Choose which local Codex shortcuts to keep.") { studio.sheet = .importList }
                    }
                }
                VStack(alignment:.leading,spacing:13) {
                    HStack {
                        Text("Workspace tools").font(.system(size:20,weight:.bold)).tracking(-0.4)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { studio.navigate(.builder) } label:{
                            Label("Build instructions",systemImage:"wand.and.stars")
                                .font(.system(size:13,weight:.medium)).foregroundStyle(Color.sea)
                                .frame(minHeight:30).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    Grid(horizontalSpacing:14,verticalSpacing:14) {
                        GridRow {
                            WorkspaceTool(symbol:"person.2",tone:"indigo",title:"ChatGPT accounts",
                                detail:accounts == 0 ? "Keep personal and work drafts separate. You can start without signing in." :
                                    "\(accounts) saved \(accounts == 1 ? "account" : "accounts"). Choose which one to use for each project.") { studio.present(.accounts) }
                            WorkspaceTool(symbol:"tray.2",tone:"jade",title:"Team inbox",
                                detail:pending == 0 ? "All sample requests reviewed. Reopen replies in the iPhone and iPad preview." :
                                    "\(pending) sample \(pending == 1 ? "request" : "requests"). Try a reply or hand one over in the iPhone and iPad preview.") { studio.present(.companion) }
                        }
                        GridRow {
                            WorkspaceTool(symbol:"cpu",tone:"violet",title:"Local AI",
                                detail:"See which models fit this \(ram) GB Mac. You decide what to download and run.") { studio.present(.localAI) }
                            WorkspaceTool(symbol:"laptopcomputer.and.iphone",tone:"ocean",title:"Remote access",
                                detail:"Set up your phone through ChatGPT and keep your Mac awake while you’re away.") { studio.navigate(.remote) }
                        }
                    }
                }
                HStack {
                    Label("Your project list stays on this Mac.",systemImage:"lock.shield")
                        .font(.system(size:12.5)).foregroundStyle(Color.sub)
                    Spacer()
                    ActionButton(title:"Add several folders",icon:"folder.badge.plus",compact:true) {
                        studio.addProject(several:true)
                    }.disabled(!studio.launch.maySave)
                        .accessibilityIdentifier("welcome.addFolders").help("Paste project paths from Finder  ⇧⌘N")
                    if studio.launch.snapshot.previous != nil {
                        ActionButton(title:"Restore list",icon:"arrow.uturn.backward") { restore() }
                    }
                }
            }.padding(.horizontal,28).padding(.vertical,25).frame(maxWidth:1000)
                .frame(maxWidth:.infinity,alignment:.center)
        }
    }
    private func choice(_ symbol:String,_ tone:String,_ name:String,_ detail:String,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            HStack(spacing:15) {
                Glyph(name:symbol,tone:tone,side:41)
                VStack(alignment:.leading,spacing:5) {
                    Text(name).font(.system(size:15,weight:.semibold))
                    Text(detail).font(.system(size:13)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Image(systemName:"chevron.right").font(.system(size:13)).foregroundStyle(Color.sub)
            }.padding(.horizontal,20).padding(.vertical,17).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

@MainActor @ViewBuilder private func shortcutIcon(_ item:ProjectLink, side:CGFloat) -> some View {
    let icons=["wallet.bifold","mountain.2","chevron.left.forwardslash.chevron.right","note.text",
               "square.3.layers.3d","music.note","calendar","book","waveform.path.ecg","shippingbox","rectangle.split.3x1","archivebox"]
    let tones=["jade","violet","ocean","amber","rose","indigo","ocean","jade","rose","amber","violet","slate"]
    if let index = Launchpad.examples.firstIndex(of:item), icons.indices.contains(index), tones.indices.contains(index) {
        Glyph(name:icons[index],tone:tones[index],side:side)
    } else {
        ProjectBadge(item:item,side:side)
    }
}

struct ProjectDetails: View {
    @Bindable var studio: Studio
    let item: ProjectLink
    var body: some View {
        @Bindable var launch = studio.launch
        ProjectDetailColumn {
                HStack(spacing:13) {
                    shortcutIcon(item,side:43)
                    VStack(alignment:.leading,spacing:6) {
                        Text(verbatim:item.label).font(.system(size:20,weight:.bold)).tracking(-0.4)
                            .lineLimit(2).textSelection(.enabled)
                        HStack(spacing:7) {
                            AgentDot(id:"codex")
                            Text(launch.usingExamples ? "OpenAI Codex  ·  Sample" : (item.provider ?? (item.folder == nil ? "Linked Codex chat" : "OpenAI Codex  ·  This Mac"))).font(.system(size:13)).foregroundStyle(Color.sub)
                        }
                    }
                    Spacer()
                    if launch.focusDetail, let last = launch.lastProject {
                        TinyButton(icon:"arrow.uturn.backward",label:"Back to " + last.label + " (⌘J)") { launch.jumpBack() }
                    }
                    if !launch.usingExamples {
                        ActionButton(title:"Edit",icon:"pencil",compact:true) { studio.sheet = .editShortcut(item) }
                            .disabled(!launch.maySave).help("Edit shortcut (⇧⌘E)")
                        Menu {
                            Button("Move to top",systemImage:"arrow.up.to.line") {
                                do { studio.sheet = .listReview(try .moveFirst(item,in:launch.snapshot)) }
                                catch { studio.errorText = error.localizedDescription }
                            }.disabled(launch.entries.first == item)
                            Divider()
                            Button("Remove shortcut…",systemImage:"minus.circle",role:.destructive) {
                                do {
                                    let after=launch.snapshot.entries.filter { $0 != item }
                                    studio.sheet = .listReview(try ShortcutChangeSet(before:launch.snapshot,after:after))
                                } catch { studio.errorText = error.localizedDescription }
                            }
                        } label: { Image(systemName:"ellipsis.circle").font(.system(size:18)) }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width:28,height:32)
                        .accessibilityLabel("Manage shortcut").help("Move to top or remove").disabled(!launch.maySave)
                    }
                }
        } mainDetailContent:{
            GeometryReader { area in
              let compact = area.size.height < 485
              ScrollView {
                VStack(alignment:.leading,spacing:compact ? 12 : 18) {
                    if !launch.usingExamples {
                        Button { studio.sheet = .accounts } label:{
                            HStack(spacing:11) {
                                Image(systemName:"person.crop.circle")
                                    .font(.system(size:21)).foregroundStyle(Color.sea)
                                VStack(alignment:.leading,spacing:3) {
                                    Text(verbatim:launch.currentProfile == nil ? "Choose a ChatGPT account" : launch.currentCaption)
                                        .font(.system(size:13.5,weight:.semibold)).lineLimit(1)
                                    Text(verbatim:launch.currentProfile.flatMap { launch.accounts.status[$0]?.summary }
                                         ?? (launch.currentProfile == nil ? "Optional  ·  You can draft offline" : "Saved choice  ·  Check connection"))
                                        .font(.system(size:12)).foregroundStyle(Color.sub)
                                }
                                Spacer(minLength:2)
                                Image(systemName:"chevron.up.chevron.down").font(.system(size:11,weight:.medium)).foregroundStyle(Color.sub)
                            }.padding(.horizontal,14).padding(.vertical,11).contentShape(Rectangle())
                                .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain).help("Switch account for this project")
                    }
                    if let id = item.thread, !launch.usingExamples {
                        HStack(spacing:9) {
                            Label("Linked chat",systemImage:"bubble.left.and.bubble.right").font(.system(size:13,weight:.medium))
                            Spacer()
                            ActionButton(title:"Continue in Codex",icon:"arrow.up.right",compact:true) {
                                studio.openCodex(.existing(id))
                            }.disabled(launch.busy)
                        }
                    }
                    if let folder = item.folder, !launch.usingExamples {
                        DisclosureGroup {
                            Text(verbatim:folder).textSelection(.enabled)
                                .font(.system(size:12.5,design:.monospaced)).foregroundStyle(Color.sub)
                                .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading).padding(.top,6)
                        } label:{
                            HStack(spacing:7) {
                                Image(systemName:"folder")
                                Text("Project folder")
                                Text(verbatim:(folder as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
                            }.font(.system(size:12.5)).foregroundStyle(Color.sub)
                        }
                        if let service = item.provider {
                            Notice(title:service + " in Finder",text:"Keep the folder downloaded before you leave. Your storage app may sync changes. AgentHub saves only a shortcut.",symbol:"icloud")
                        }
                    }
                    VStack(alignment:.leading,spacing:12) {
                        Text(item.folder == nil ? "Draft a follow-up" : "What do you want to do?")
                            .font(.system(size:23,weight:.bold)).tracking(-0.6).accessibilityAddTraits(.isHeader)
                        ViewThatFits(in:.horizontal) {
                            HStack(spacing:7) { taskButtons }
                            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:7) { taskButtons }
                        }
                    }.padding(.top,5)
                    ProjectComposer(studio:studio,item:item)
                        .id(launch.currentProfile?.uuidString ?? "local")
                    if launch.usingExamples && launch.details(for:item).isEmpty {
                        Button {
                            guard launch.selected == item else { return }
                            launch.updateDetails(example,for:item)
                        } label:{
                            HStack(alignment:.top,spacing:11) {
                                Image(systemName:"lightbulb").foregroundStyle(Color.sea)
                                VStack(alignment:.leading,spacing:6) {
                                    Text("Use this example").font(.system(size:13,weight:.semibold)).foregroundStyle(Color.sea)
                                    Text(verbatim:example).multilineTextAlignment(.leading).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                                }
                                Spacer(minLength:2)
                                Image(systemName:"arrow.up.left").foregroundStyle(Color.sea)
                            }.padding(13).font(.system(size:13)).foregroundStyle(Color.sub)
                                .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain).help("Use this example in your draft").accessibilityIdentifier("composer.example")
                    }
                    HStack(spacing:12) {
                        ViewThatFits(in:.horizontal) {
                            HStack(spacing:14) {
                                Button { studio.showNames() } label:{
                                    Label("Names for iPhone or iPad",systemImage:"qrcode")
                                }.disabled(!studio.canChooseNames)
                                    .accessibilityIdentifier("composer.projectNames")
                                    .help("Choose names to copy or scan. Only project names are included.")
                                Button("Remote access") { studio.navigate(.remote) }
                            }.fixedSize()
                            Menu {
                                Button("Choose project names…",systemImage:"qrcode") { studio.showNames() }
                                    .disabled(!studio.canChooseNames)
                                Button("Set up remote access",systemImage:"laptopcomputer") { studio.navigate(.remote) }
                            } label:{
                                Label("iPhone or iPad",systemImage:"iphone")
                            }.menuStyle(.borderlessButton).fixedSize()
                        }.buttonStyle(.plain).foregroundStyle(Color.sea).font(.system(size:13,weight:.medium))
                        Spacer(minLength:0)
                        if !launch.details(for:item).isEmpty {
                            Button("Clear draft") { clearing = true }.buttonStyle(.plain).foregroundStyle(Color.sub)
                        }
                    }
                }.padding(.horizontal,23).padding(.vertical,compact ? 12 : 20).frame(maxWidth:760).frame(maxWidth:.infinity)
              }.background(Color.canvas)
            }
        }
        .confirmationDialog("Clear this draft?",isPresented:$clearing) {
            Button("Clear draft",role:.destructive) { launch.updateDetails("",for:item) }
            Button("Cancel",role:.cancel) {}
        } message:{ Text("Other projects and accounts keep their drafts.") }
    }
    @ViewState private var clearing = false
    private var example:String {
        let topic:String
        switch item.label {
        case "Wallet Studio": topic = "showing available and total balances"
        case "Atlas Studio": topic = "finding recent designs"
        case "Beacon API": topic = "keeping unsent messages offline"
        case "Daily Notes": topic = "searching notes by date"
        case "Orbit Design": topic = "choosing accessible colours"
        case "Tempo": topic = "resuming audio after a call"
        case "Studio Calendar": topic = "displaying meetings in two time zones"
        case "Field Guide": topic = "browsing without a connection"
        case "Lab Monitor": topic = "flagging missing sensor readings"
        case "Parcel": topic = "showing a delayed delivery"
        case "Canvas Web": topic = "reading the page on a small phone"
        default: topic = "finding recently opened documents"
        }
        switch studio.launch.task {
        case .ask: return "How does \(topic) work in this project?"
        case .suggest: return "How could we make \(topic) easier for a first-time user?"
        case .change: return "Plan a small change to improve \(topic). Show the proposed result before editing."
        case .review: return "Check the latest changes for problems with \(topic). Which cases are missing tests?"
        }
    }
    @ViewBuilder private var taskButtons:some View {
        ForEach(ProjectTask.allCases) { task in
            let chosen = studio.launch.task == task
            Button { studio.launch.task = task } label:{
                Label(task.concise,systemImage:task.symbol).font(.system(size:13,weight:chosen ? .semibold : .medium))
                    .lineLimit(1).foregroundStyle(chosen ? Color.sea : Color.ink)
                    .frame(minWidth:78,maxWidth:.infinity).padding(.horizontal,6).frame(height:39)
                    .background(chosen ? Color.picked : Color.surface,in:RoundedRectangle(cornerRadius:11))
                    .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(chosen ? Color.selectedLine : Color.stroke))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).help(task.rawValue).accessibilityLabel(task.rawValue)
                .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }
}
