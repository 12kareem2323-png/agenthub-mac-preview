#if os(iOS)
import SwiftUI
#if SWIFT_PACKAGE
import RequestCore
#endif

/// The companion starts with the active person's work. Nothing here opens a
/// folder or sends a request. Sample conversations have a separate entrance.
struct YourProjects:View {
    let model:CompanionModel
    @Environment(\.dynamicTypeSize) private var size
    @ScreenState private var query = ""
    @FocusState private var searching:Bool

    var body:some View {
        let rows = model.projectRows
        let count = rows.filter { !$0.isQuick }.count
        let full = count >= ProjectNames.limit
        let results = ProjectDraftRow.filter(rows,by:query)
        GeometryReader { space in
            let wide = space.size.width >= 650 && !size.isAccessibilitySize
            ScrollView {
                VStack(alignment:.leading,spacing:18) {
                    if model.nameMemory.problem { memoryStatus }
                    if rows.isEmpty {
                        empty(wide:wide,short:space.size.height < 440)
                    } else {
                        heading(count:count,full:full)
                        if rows.count >= 3 || !query.isEmpty {
                            ProjectSearch(query:$query,masked:model.privacy,focus:$searching,scope:"home")
                        }
                        if results.isEmpty {
                            ContentUnavailableView {
                                Label("No matching projects",systemImage:"folder")
                            } actions:{
                                Button("Show all projects") { reset() }.frame(minHeight:44)
                            }
                        } else {
                            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),
                                                    count:wide ? 2 : 1),spacing:10) {
                                ForEach(results) { row in project(row) }
                            }
                        }
                    }
                    if model.privacy {
                        Label("Names are hidden. Open the account menu to show them before adding a project.",systemImage:"eye.slash")
                            .foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                    } else if full {
                        Text(ProjectNames.Issue.limit(0).message)
                            .foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                    }
                    if !model.nameMemory.problem { memoryStatus }
                }
                .frame(maxWidth:rows.isEmpty ? 610 : 900,alignment:.leading)
                .padding(wide ? 28 : 18).frame(maxWidth:.infinity)
            }.scrollDismissesKeyboard(.interactively)
        }
        .privacySensitive()
        .onChange(of:model.privacy) { _,_ in reset() }
        .onChange(of:model.showsAccounts) { _,visible in if visible { reset() } }
        .onChange(of:model.requestWindow?.id) { _,id in if id != nil { reset() } }
    }

    @ViewBuilder private var memoryStatus:some View {
        if model.nameMemory.available {
            Button {
                reset()
                model.showsAccounts = true
            } label:{
                HStack(alignment:.firstTextBaseline,spacing:9) {
                    Image(systemName:model.nameMemory.problem ? "exclamationmark.circle" : "lock")
                    Text(model.nameMemory.note).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:4)
                    Image(systemName:"chevron.forward").font(.footnote.weight(.semibold))
                }.font(.footnote).foregroundStyle(model.nameMemory.problem ? Color.hubAmber : Color.hubSecondary)
                    .multilineTextAlignment(.leading).frame(minHeight:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("home.memory")
                .accessibilityHint("Change which names AgentHub remembers on this device")
        } else {
            Label(model.nameMemory.note,systemImage:"lock")
                .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func reset() {
        searching = false
        query = ""
    }

    private func empty(wide:Bool,short:Bool) -> some View {
        let actionsFirst = size >= .xxLarge || short
        return VStack(alignment:.leading,spacing:16) {
            if !actionsFirst {
                CompanionRidge()
                    .frame(height:wide ? 196 : 142)
                    .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
            }
            Text("Your projects").font((actionsFirst ? Font.title : .largeTitle).bold())
                .accessibilityAddTraits(.isHeader).fixedSize(horizontal:false,vertical:true)
            if actionsFirst { addProjects }
            if !model.privacy {
                Text("Keep a separate draft for each project. Scan a list from your Mac or type the names here.")
                    .font(.body).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
            }
            if !actionsFirst { addProjects }
            Text("For a quick question, tap Compose below.")
                .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    @ViewBuilder private var addProjects:some View {
        if !model.privacy {
            Button { model.startRequest(addingProjects:true) } label:{
                Label("Add projects",systemImage:"plus").fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity)
            }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("home.add")
        }
    }

    private func heading(count:Int,full:Bool) -> some View {
        let stacked = size.isAccessibilitySize || size >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment:.leading,spacing:8)) :
            AnyLayout(HStackLayout(alignment:.center,spacing:8))
        return layout {
            VStack(alignment:.leading,spacing:3) {
                Text("Your projects").font(.title.bold()).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                if count > 0 {
                    Text(count == 1 ? "1 project" : "\(count) projects")
                        .font(.subheadline).foregroundStyle(Color.hubSecondary)
                }
            }
            if !stacked { Spacer(minLength:0) }
            if !model.privacy && !full {
                Button { model.startRequest(addingProjects:true) } label:{
                    Label("Add",systemImage:"plus").fixedSize()
                }.buttonStyle(CompanionButtonStyle())
                    .accessibilityLabel("Add projects").accessibilityIdentifier("home.add")
            }
        }
    }

    private func project(_ row:ProjectDraftRow) -> some View {
        Button { model.startRequest(project:row.id) } label:{
            HStack(spacing:13) {
                if !size.isAccessibilitySize {
                    Image(systemName:row.isQuick ? "square.and.pencil" : row.hasText ? "folder.fill" : "folder")
                        .font(.title3.weight(.medium)).frame(width:42,height:42)
                        .foregroundStyle(row.hasText ? Color.hubAccent : Color.hubSecondary)
                        .background((row.hasText ? Color.hubAccent : Color.hubSecondary).opacity(0.09),
                                    in:RoundedRectangle(cornerRadius:12,style:.continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment:.leading,spacing:5) {
                    Text(verbatim:row.title).font(.headline).fixedSize(horizontal:false,vertical:true)
                    Text(verbatim:row.hasText ? "Draft · " + row.intent.rawValue : "Start a request")
                        .font(.subheadline).foregroundStyle(row.hasText ? Color.hubAccent : Color.hubSecondary)
                        .fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Image(systemName:"chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Color.hubSecondary)
            }
            .multilineTextAlignment(.leading).frame(minHeight:52).padding(14)
            .contentShape(Rectangle()).background(Color.hubCard,in:RoundedRectangle(cornerRadius:17,style:.continuous))
        }.buttonStyle(.plain)
            .accessibilityIdentifier("home.project.\(row.number)")
            .accessibilityHint(row.hasText ? "Resume this draft" : "Compose a request for this project")
    }
}

struct ProjectSearch:View {
    @Binding var query:String
    let masked:Bool
    let focus:FocusState<Bool>.Binding
    let scope:String

    var body:some View {
        HStack(spacing:9) {
            Image(systemName:"magnifyingglass").foregroundStyle(Color.hubSecondary)
            TextField(masked ? "Find a project number" : "Find a project",text:Binding(
                get:{ query },set:{ query = String($0.prefix(80)) }))
                .textInputAutocapitalization(.never).autocorrectionDisabled().focused(focus)
                .submitLabel(.search).onSubmit { focus.wrappedValue = false }
                .accessibilityIdentifier(scope + ".search")
            if !query.isEmpty {
                Button { query = "" } label:{
                    Image(systemName:"xmark.circle.fill").frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Clear search").accessibilityIdentifier(scope + ".reset")
            }
        }.frame(minHeight:48).padding(.horizontal,12)
            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:13))
    }
}
#endif
