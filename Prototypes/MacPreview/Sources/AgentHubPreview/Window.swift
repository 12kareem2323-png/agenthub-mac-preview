import AppKit
import SwiftUI
import DemoModel

struct HubView: View {
    @Bindable var studio: Studio
    var body: some View {
        GeometryReader { proxy in
            let narrow = proxy.size.width < 1060
            let slim = studio.launch.focusDetail || !studio.showSidebar || proxy.size.width < 915
            let side: CGFloat = slim ? 76 : (narrow ? 185 : 215)
            let list: CGFloat = narrow ? 232 : min(320, max(253, proxy.size.width * 0.238))
            HStack(spacing: 0) {
                Sidebar(studio: studio, slim: slim, short: proxy.size.height < 765)
                    .frame(width: side)
                Hairline(vertical: true)
                VStack(spacing: 0) {
                    WindowHeader(studio: studio, compact: narrow, canCollapse: proxy.size.width >= 915)
                    Hairline()
                    Group {
                        switch studio.area {
                        case .projects: ProjectScreen(studio:studio,listWidth:list)
                        case .remote: RemoteScreen(studio:studio)
                        case .builder: BuilderScreen(studio: studio, listWidth: list)
                        case .compare: CompareScreen(studio: studio)
                        case .servers: ServersScreen(studio: studio, listWidth: list)
                        case .rules: RulesScreen(studio: studio, listWidth: list)
                        case .master: MasterScreen(studio: studio)
                        case .folders: FoldersScreen(studio: studio, listWidth: list)
                        case .phone: PhoneScreen(studio: studio, listWidth: list)
                        case .activity: HistoryScreen(studio: studio, listWidth: list)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(studio.project.id + studio.area.id.rawValue)
                }
                .background(Color.canvas)
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 830, minHeight: 560)
        .foregroundStyle(Color.ink)
        .tint(.brand)
        .sheet(item: $studio.sheet, onDismiss: { studio.sheetEnded() }) { dialog in
            Group {
                switch dialog {
                case .projectNames(let source): TransferSheet(studio:studio,source:source)
                case .localAI: LocalPanel(studio:studio,model:studio.localAI)
                case .companion: PhoneCompanionPanel(studio:studio)
                case .accounts: AccountPanel(studio:studio,input:studio.editing)
                case .handoff(let ticket): HandoffPanel(studio:studio,ticket:ticket)
                case .credits: CreditsPanel(studio:studio)
                case .addShortcut, .addFolders: AddProjectSheet(studio:studio,input:studio.editing)
                case .editShortcut(let item): AddProjectSheet(studio:studio,input:studio.editing,original:item)
                case .importList: ProjectImportSheet(studio:studio,input:studio.editing)
                case .listReview(let plan): ListReviewSheet(studio:studio,plan:plan)
                case .profiles: ProfilesSheet(studio: studio)
                case .guide: GuideSheet(studio: studio)
                case .discard(let token): DiscardSheet(studio: studio,token: token)
                case .commands: CommandSheet(studio: studio)
                case .review(let plan): ReviewSheet(studio: studio, plan: plan)
                case .edit(let server): EditSheet(studio: studio, server: server)
                case .config(let server): SourceSheet(studio: studio, server: server)
                case .about: AboutSheet(studio: studio)
                case .reset: ResetSheet(studio: studio)
                }
            }.foregroundStyle(Color.ink).tint(.brand)
        }
        .alert("Check this change", isPresented: Binding(get: { studio.errorText != nil },
                                                        set: { if !$0 { studio.errorText = nil } })) {
            Button("OK") { studio.errorText = nil }
        } message: { Text(studio.errorText ?? "") }
    }
}

struct NavLine: View {
    var symbol: String
    var label: String
    var chosen: Bool
    var slim: Bool
    var badge: String? = nil
    var color: Color? = nil
    var agentID: String? = nil
    var height: CGFloat = 33
    var action: () -> Void
    @ViewState private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let agentID { AgentDot(id: agentID, side: 18) }
                else {
                    Image(systemName: symbol).font(.system(size: 14.3, weight: .medium))
                        .foregroundStyle(color ?? (chosen ? Color.sea : .sub))
                        .frame(width: 19)
                }
                if !slim {
                    Text(label).font(.system(size: 13.1, weight: chosen ? .semibold : .regular)).minimumScaleFactor(0.90)
                        .foregroundStyle(chosen ? Color.sea : .ink).lineLimit(1)
                    Spacer(minLength: 0)
                    if let badge {
                        Text(badge).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 17)
                            .background(Color.brand, in: Capsule())
                    }
                }
            }
            .padding(.horizontal, slim ? 0 : 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(chosen ? Color.picked : (hover ? Color.primary.opacity(0.055) : .clear),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
            .overlay(alignment: .topTrailing) {
                if slim && badge != nil {
                    Circle().fill(Color.brand).frame(width: 6,height: 6).padding(4)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label + (badge.map { ", \($0) pending" } ?? ""))
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .help(label)
        .onHover { hover = $0 }
    }
}

struct Sidebar: View {
    @Bindable var studio: Studio
    let slim, short: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Mark(side: short ? 29 : 34)
                if !slim {
                    Text("AgentHub").font(.system(size: short ? 17.5 : 19, weight: .bold))
                        .tracking(-0.5).foregroundStyle(Color.ink)
                }
            }
            .frame(maxWidth: .infinity, alignment: slim ? .center : .leading)
            .padding(.horizontal, slim ? 0 : 19).padding(.top, 42).padding(.bottom, short ? 14 : 22)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 2) {
                    if !slim { heading("Workspace") }
                    ForEach(Area.allCases) { area in
                        if area == .servers { gap("Sample workspace") }
                        NavLine(symbol: area.icon, label: area.rawValue,
                                chosen: studio.area == area && studio.focusAgent == nil, slim: slim,

                                height: short ? 28 : 32) {
                            studio.navigate(area)
                        }
                        .accessibilityIdentifier("nav." + area.rawValue)
                    }
                    if !studio.isUtility {
                    gap("Sample projects")
                    ForEach(studio.lab.visibleProjects) { project in
                        let current = studio.project.id == project.id
                        NavLine(symbol: current ? "folder.fill" : "folder", label: project.name,
                                chosen: current, slim: slim, color: current ? .sea : .sub, height: short ? 28 : 32) {
                            studio.switchProject(project.id)
                        }
                    }
                    gap("Filter by agent")
                    ForEach(studio.agents) { agent in
                        NavLine(symbol: "", label: short && agent.id == "antigravity" ? agent.shortName : agent.name,
                                chosen: studio.focusAgent == agent.id, slim: slim,
                                agentID: agent.id, height: short ? 27 : 29) {
                            studio.showAgent(studio.focusAgent == agent.id ? nil : agent.id)
                        }
                    }
                    }
                }
                .padding(.horizontal, slim ? 13 : 11).padding(.bottom, 14)
            }
            Hairline().padding(.horizontal, 14)
            NavLine(symbol:"tray.2",label:"Team inbox",chosen:false,slim:slim,
                    badge:studio.companion.pendingCount == 0 ? nil : String(studio.companion.pendingCount),color:.sea) {
                studio.present(.companion)
            }.padding(.horizontal,slim ? 13 : 11).padding(.top,6)
                .accessibilityIdentifier("team.open")
                .help("Preview team requests on iPhone and iPad  ⇧⌘I")
            if studio.isUtility {
                NavLine(symbol:"cpu",label:"Local AI",chosen:false,slim:slim,color:.sea) { studio.present(.localAI) }
                    .padding(.horizontal,slim ? 13 : 11).padding(.top,5)
                    .accessibilityIdentifier("local.open").help("Local AI on this Mac  ⇧⌘L")
            }
            if studio.launch.timer.active {
                NavLine(symbol:"timer",label:"Awake timer on",chosen:false,slim:slim,color:.sea) { studio.navigate(.remote) }
                    .padding(.horizontal,11)
            }
            if studio.isUtility {
                AccountButton(studio:studio,slim:slim)
            }
            if !studio.isUtility { profileButton }
            else {
                NavLine(symbol: "questionmark.circle", label: "Quick guide", chosen: false, slim: slim) {
                    studio.sheet = .guide
                }.padding(.horizontal, slim ? 13 : 11).padding(.vertical, 10)
            }
        }
        .background(Color.rail)
    }
    private func heading(_ name: String) -> some View {
        MiniTitle(name).padding(.leading, 11).padding(.bottom, short ? 3 : 6)
    }
    @ViewBuilder func gap(_ name: String) -> some View {
        if slim { Hairline().padding(.vertical, short ? 5 : 10).padding(.horizontal, 9) }
        else { heading(name).padding(.top, short ? 10 : 17) }
    }
    private var profileButton: some View {
        Button { studio.sheet = .profiles } label: {
            HStack(spacing: 10) {
                Image(systemName: studio.lab.profile.symbol)
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 32, height: 32).background(Color.rgb(0x244950), in: Circle())
                if !slim {
                    VStack(alignment: .leading,spacing: 2) {
                        Text(studio.lab.profile.label).font(.system(size: 13.3,weight: .semibold))
                        Text("Switch profile").font(.system(size: 11.8)).foregroundStyle(Color.sub)
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11,weight: .medium))
                        .foregroundStyle(Color.sub)
                }
            }.padding(.horizontal, slim ? 0 : 19).frame(maxWidth: .infinity,minHeight: short ? 54 : 63)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).fixedSize(horizontal: false,vertical: true)
            .accessibilityLabel("Switch profile, \(studio.lab.profile.label)").help("Switch sample profile")
    }
}

struct WindowHeader: View {
    @Bindable var studio: Studio
    let compact, canCollapse: Bool
    var body: some View {
        HStack(spacing: 12) {
            if canCollapse && !studio.launch.focusDetail {
                TinyButton(icon: "sidebar.left", label: studio.showSidebar ? "Collapse sidebar" : "Expand sidebar",
                           size: 16) { studio.showSidebar.toggle() }
            } else { Color.clear.frame(width: 9,height: 1) }
            if let message = studio.message {
                Label {
                    Text(verbatim:message).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                } icon:{
                    Image(systemName:"checkmark.circle.fill").accessibilityHidden(true)
                }
                .font(.system(size:13,weight:.semibold)).foregroundStyle(Color.sea)
                .padding(.horizontal,11).padding(.vertical,6)
                .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:10))
                .accessibilityIdentifier("header.status")
            } else {
                HStack(spacing: 10) {
                    Text(studio.isUtility ? "AgentHub" : studio.project.name).foregroundStyle(Color.sub)
                    Image(systemName: "chevron.right").font(.system(size: 10,weight: .semibold)).foregroundStyle(Color.quiet)
                    Text(studio.area.rawValue).fontWeight(.semibold).foregroundStyle(Color.ink)
                }.font(.system(size: 13.3)).lineLimit(1)
            }
            Spacer()
            TinyButton(icon:"lock",label:"Lock AgentHub (⌃⌘L)") {
                (NSApp.delegate as? PreviewDelegate)?.lockWorkspace()
            }
            if studio.area == .projects && studio.launch.selected != nil {
                DetailFocusButton(launch:studio.launch)
            }
            Button { studio.sheet = .commands } label: {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12,weight: .medium))
                    if !compact { Text("Commands").font(.system(size: 12.5)) }
                    Text("⌘K").font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 4).frame(height: 18)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 4))
                }
                .foregroundStyle(Color.sub).padding(.horizontal, 10).frame(height: 29)
                .background(Color.insetField, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Open commands (⌘K)").accessibilityLabel("Commands")
            if !studio.isUtility {
                TinyButton(icon: "arrow.uturn.backward", label: "Review last change to undo") {
                studio.review(.undo)
            }
                .disabled(!studio.lab.canUndo).opacity(studio.lab.canUndo ? 1 : 0.4)
            }
            Hairline(vertical: true).frame(height: 18)
            Button { studio.sheet = .about } label: {
                Pill(title: studio.isLauncher ? (studio.area == .projects && studio.launch.usingExamples ? "Sample projects" : "On this Mac") : (studio.isUtility ? "Offline preview" : "Sample data"),symbol: "shield.lefthalf.filled",foreground: .sea,background: .picked)
            }.buttonStyle(.plain).help("About AgentHub Preview")
        }
        .padding(.horizontal, 18).frame(height: 56)
        .background(Color.surface)
    }
}
