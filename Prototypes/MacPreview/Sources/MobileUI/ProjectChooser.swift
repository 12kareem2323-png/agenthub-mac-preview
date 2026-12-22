#if os(iOS)
import SwiftUI
#if SWIFT_PACKAGE
import RequestCore
#endif

/// Keep the modal on screen while swapping editors. Each editor gets fresh
/// local state, keyboard focus and review controls when its identity changes.
struct RequestWindowView:View {
    let model:CompanionModel
    let window:RequestWindow
    let write:(String)->Bool
    private struct Selection:Identifiable { let id:UUID }
    @ScreenState private var chooser:Selection?

    var body:some View {
        let pad = window.pad
        if window.addingProjects {
            ProjectChooser(window:window,session:pad.id,account:model.title(window.owner),direct:true)
        } else {
            RequestPadView(model:model,pad:pad,project:window.active,showProjects:{
                guard model.requestWindow === window, window.pad === pad, !window.closed else { return }
                chooser = Selection(id:pad.id)
            },write:write)
            .id(pad.id)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .sheet(item:$chooser) { source in
                ProjectChooser(window:window,session:source.id,account:model.title(window.owner))
            }
        }
    }
}

private struct ProjectChooser:View {
    let window:RequestWindow
    let session:UUID
    let account:String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @ScreenState private var action:ProjectNameAction?
    @ScreenState private var confirmRemoval = false
    @ScreenState private var query = ""
    @ScreenState private var names = ""
    @ScreenState private var refused = false
    @ScreenState private var scanner:ProjectScan?
    @ScreenState private var scanned = false
    @ScreenState private var fieldID = 0
    @FocusState private var focused:Bool

    private let direct:Bool

    init(window:RequestWindow,session:UUID,account:String,direct:Bool = false) {
        self.window = window
        self.session = session
        self.account = account
        self.direct = direct
        _action = ScreenState(initialValue:direct ? .add : nil)
    }

    private var heading:String {
        switch action {
        case .none: "Projects"
        case .add: "Add projects"
        case .nameQuick: "Name this draft"
        case .rename: "Rename project"
        }
    }
    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:6) {
                if action != nil && !direct {
                    Button { back() } label:{
                        Image(systemName:"chevron.backward").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Back to projects").accessibilityIdentifier("projects.back")
                }
                Text(heading).font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength:0)
                Button { dismiss() } label:{
                    Image(systemName:"xmark").font(.body.weight(.semibold))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Close projects").accessibilityIdentifier("projects.close")
            }.padding(.leading,direct || action == nil ? 20 : 6).padding(.trailing,8).padding(.vertical,8)
            Divider()
            if let action { form(action) } else { list }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .tint(Color.hubAccent).background(Color.hubBase.ignoresSafeArea())
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .privacySensitive()
        .fullScreenCover(item:$scanner) { pass in
            ProjectScanSheet(window:window,ticket:pass) { value in
                guard scanner == pass, session == window.pad.id, !window.closed,
                      action == .add, names.isEmpty, !refused else { return }
                names = value
                scanned = true
                fieldID &+= 1
            }
        }
        .alert("Remove empty project?",isPresented:$confirmRemoval) {
            Button("Remove",role:.destructive) {
                if window.removeEmpty(from:session) { dismiss() }
            }
            Button("Cancel",role:.cancel) {}
        } message:{
            Text("Only this project name will be removed from this account. Your Mac files stay where they are.")
        }
    }

    private var list:some View {
        let active = window.active
        let found = window.matching(query)
        return VStack(spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    Label(account,systemImage:"person.crop.circle").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hubAccent).fixedSize(horizontal:false,vertical:true)
                    if window.rows.count > 2 {
                        ProjectSearch(query:$query,masked:window.masked,focus:$focused,scope:"projects")
                    }
                    if found.isEmpty {
                        ContentUnavailableView("No matching projects",systemImage:"folder",
                            description:Text("Clear your search or try another name."))
                            .accessibilityIdentifier("projects.empty")
                    } else {
                        VStack(spacing:8) {
                            ForEach(found) { row in projectButton(row,selected:row.id == active.id) }
                        }
                    }
                    if !window.masked && query.isEmpty && window.pad.rejection == nil {
                        if active.isQuick && active.hasText && !window.full {
                            Button { begin(.nameQuick) } label:{
                                Label("Name this draft",systemImage:"folder.badge.plus").frame(minHeight:44)
                            }.accessibilityIdentifier("projects.name")
                        } else if !active.isQuick {
                            Button { begin(.rename) } label:{
                                Label("Rename current project",systemImage:"pencil").frame(minHeight:44)
                            }.accessibilityIdentifier("projects.rename")
                            if window.pad.draft.detail.isEmpty {
                                Button(role:.destructive) { confirmRemoval = true } label:{
                                    Label("Remove empty project",systemImage:"minus.circle").frame(minHeight:44)
                                }.accessibilityIdentifier("projects.remove")
                            }
                        }
                    }
                    let tip = window.masked ? ProjectNames.Issue.masked.message :
                        window.full ? ProjectNames.Issue.limit(0).message :
                        "One draft per project in this account. Quitting the app clears draft text."
                    Text(tip).font(.footnote).foregroundStyle(Color.hubSecondary)
                        .fixedSize(horizontal:false,vertical:true)
                }.frame(maxWidth:590,alignment:.leading).padding(18).frame(maxWidth:.infinity)
            }.scrollDismissesKeyboard(.interactively)
            if !window.masked && !window.full && window.pad.rejection == nil {
                Divider()
                Button { begin(.add) } label:{
                    Label("Add projects",systemImage:"plus").frame(maxWidth:.infinity)
                }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("projects.add")
                    .padding(.vertical,10).padding(.horizontal,16).frame(maxWidth:590)
            }
        }
    }

    private func projectButton(_ row:ProjectDraftRow,selected:Bool) -> some View {
        Button {
            if window.select(row.id,from:session) { dismiss() }
        } label:{
            HStack(spacing:11) {
                if !type.isAccessibilitySize {
                    Image(systemName:row.isQuick ? "square.and.pencil" : "folder")
                        .font(.title3).foregroundStyle(Color.hubAccent).frame(width:30)
                }
                VStack(alignment:.leading,spacing:4) {
                    Text(verbatim:row.title).font(.headline)
                    Text(row.hasText ? row.intent.rawValue : "No draft yet")
                        .font(.subheadline).foregroundStyle(Color.hubSecondary)
                }.fixedSize(horizontal:false,vertical:true).multilineTextAlignment(.leading)
                Spacer(minLength:0)
                if selected {
                    Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.hubAccent).accessibilityHidden(true)
                }
            }.padding(13).frame(minHeight:60).contentShape(Rectangle())
                .background(selected ? Color.hubAccent.opacity(0.10) : Color.hubCard,in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(selected ? Color.hubAccent : .clear,lineWidth:1.5))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("projects.row.\(row.number)")
    }

    private func begin(_ next:ProjectNameAction) {
        query = ""
        focused = false
        names = next == .rename ? window.active.title : ""
        refused = false
        action = next
    }

    private func back() {
        focused = false
        names = ""
        refused = false
        scanned = false
        action = nil
    }

    private func proposal(_ action:ProjectNameAction) -> (plan:ProjectNamePlan?,message:String?) {
        if refused { return (nil,ProjectNames.Issue.large.message) }
        guard !names.isEmpty else { return (nil,nil) }
        do { return (try window.plan(names,as:action),nil) }
        catch { return (nil,error.message) }
    }

    private func form(_ operation:ProjectNameAction) -> some View {
        let result = proposal(operation)
        let many = operation == .add
        let count = result.plan?.names.count ?? 0
        let submit = operation == .rename ? "Save name" : operation == .nameQuick ? "Name this draft" :
            (count > 1 ? "Add \(count) projects" : "Add project")
        return VStack(spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Label(account,systemImage:"person.crop.circle")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.hubAccent)
                    if many && names.isEmpty && !refused {
                        Button {
                            guard scanner == nil, names.isEmpty, action == .add, !refused,
                                  let pass = window.beginScan(from:session) else { return }
                            focused = false
                            scanner = pass
                        } label:{
                            Label("Scan from Mac",systemImage:"qrcode.viewfinder")
                                .font(.headline).fixedSize(horizontal:false,vertical:true)
                                .padding(12).frame(maxWidth:.infinity,minHeight:50)
                                .background(Color.hubAccent.opacity(0.09),in:RoundedRectangle(cornerRadius:14))
                                .contentShape(Rectangle())
                        }.accessibilityHint("Scan a project list from AgentHub. Check the names before you add them.")
                            .accessibilityIdentifier("projects.scan")
                    }
                    if scanned {
                        Label("Check the names from your Mac. Edit them before you add them.",systemImage:"checkmark.viewfinder")
                            .fixedSize(horizontal:false,vertical:true).font(.subheadline)
                            .foregroundStyle(Color.hubAccent).accessibilityIdentifier("projects.scanned")
                    }
                    Text(many ? "Project names" : "Project name").font(.headline)
                    TextField(many ? "One name per line" : "Enter a name",text:Binding(get:{ names },set:{ value in
                        guard value.utf8.count <= ProjectNames.maxBytes else {
                            refused = true
                            fieldID &+= 1
                            return
                        }
                        refused = false
                        if !value.utf8.elementsEqual(names.utf8) { scanned = false }
                        names = value
                    }),axis:.vertical)
                    .lineLimit(many ? 3...6 : 1...3).focused($focused)
                    .autocorrectionDisabled().textInputAutocapitalization(.words)
                    .textFieldStyle(.plain).padding(14).frame(maxWidth:.infinity,minHeight:54,alignment:.leading)
                    .background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
                    .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(focused ? Color.hubAccent : Color.hubRule,lineWidth:focused ? 2 : 1))
                    .accessibilityIdentifier("projects.names").id(fieldID)
                    if let warning = result.message {
                        Label(warning,systemImage:"exclamationmark.circle").foregroundStyle(Color.hubAmber)
                            .fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("projects.error")
                        if refused {
                            Button("Keep previous text") { refused = false }.frame(minHeight:44)
                        }
                    } else if let plan = result.plan {
                        preview(plan)
                    } else {
                        Text(many ? "Type or paste a list with one name per line. Leave out folder paths, links and private information." :
                                "Use a short label. Leave out folder paths, links and private information.")
                            .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                    }
                    Label(many ? "Only names are added here. No folders are opened or connected." :
                            "Your text stays with this draft. Its name won’t be added to the copied request.",systemImage:"lock")
                        .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                }.frame(maxWidth:590,alignment:.leading).padding(19).frame(maxWidth:.infinity)
            }.scrollDismissesKeyboard(.interactively)
            Divider()
            HStack(spacing:8) {
                if focused {
                    Button { focused = false } label:{
                        Image(systemName:"keyboard.chevron.compact.down").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Hide keyboard").accessibilityIdentifier("projects.keyboard")
                }
                Button {
                    guard let plan = result.plan, session == window.pad.id,
                          plan.names == proposal(operation).plan?.names,
                          window.apply(plan) else { return }
                    dismiss()
                } label:{
                    Text(submit).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity)
                }.disabled(result.plan == nil).buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("projects.save")
            }.padding(.vertical,10).padding(.horizontal,16).frame(maxWidth:590)
        }
    }

    private func preview(_ plan:ProjectNamePlan) -> some View {
        VStack(alignment:.leading,spacing:10) {
            if plan.action == .add {
                Text(direct ? "Add to your projects" : plan.names.count == 1 ? "Open this project" : "The first project will open")
                    .font(.subheadline.weight(.semibold))
            }
            ForEach(plan.names,id:\.self) { name in
                Label { Text(verbatim:name).fixedSize(horizontal:false,vertical:true) }
                    icon:{ Image(systemName:"folder").foregroundStyle(Color.hubAccent) }
            }
            if !direct && plan.action == .add && window.active.hasText {
                Text(verbatim:"Your current draft stays in \(window.active.title).")
                    .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(15).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
    }
}
#endif
