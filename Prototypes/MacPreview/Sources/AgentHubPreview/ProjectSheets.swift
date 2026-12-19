import SwiftUI
import DemoModel

struct AddProjectSheet: View {
    @Bindable var studio: Studio
    @Bindable var input:EditingSession
    var original:ProjectLink? = nil
    @ViewState private var warning: String?
    private var suggested:String? {
        guard original == nil, input.title.isEmpty else { return nil }
        return FolderBatch.suggestedName(for:input.folder)
    }
    var body: some View {
        if original == nil && input.severalFolders {
            FolderBatchSheet(studio:studio,input:input)
        } else {
            single
        }
    }

    private var single:some View {
        VStack(alignment:.leading,spacing:15) {
            SheetTitle(symbol:original == nil ? "folder.badge.plus" : "pencil",title:original == nil ? "Add a project" : "Edit shortcut",
                       detail:"Use a folder, an existing Codex chat or both. Only the shortcut is saved.")
            field(suggested == nil ? "Project name" : "Project name · from folder",suggested ?? "Use the folder name or type your own",$input.title)
            VStack(alignment:.leading,spacing:6) {
                field("Folder path","Paste the full path here",$input.folder)
                Text("In Finder, select a local or downloaded cloud project folder. Press ⌥⌘C to copy its path, then paste it here.")
                    .font(.system(size:12.1)).foregroundStyle(Color.sub).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
            }
            field("Local chat link or ID","codex://threads/…",$input.chat)
            Text(warning ?? "Keep private keys, recovery phrases and passwords out of shortcuts.")
                .font(.system(size:12.3)).foregroundStyle(warning == nil ? Color.sub : Color.warn)
                .fixedSize(horizontal:false,vertical:true).frame(minHeight:32,alignment:.leading)
            HStack {
                if original == nil {
                    ActionButton(title:"Add several…",icon:"square.stack",compact:true) {
                        input.severalFolders = true
                    }.accessibilityIdentifier("project.multiple")
                }
                Spacer()
                ActionButton(title:"Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title:"Review shortcut",primary:true) { review() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width:530).background(Color.canvas)

    }
    private func field(_ label:String,_ prompt:String,_ source:Binding<String>) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Text(label).font(.system(size:13,weight:.semibold))
            TextField(prompt,text:source).textFieldStyle(.plain).autocorrectionDisabled().font(.system(size:13.5))
                .accessibilityLabel(label).padding(.horizontal,11).frame(height:35)
                .background(Color.insetField,in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Color.stroke,lineWidth:1))
                .onChange(of:source.wrappedValue) { warning=nil }
        }
    }
    private func review() {
        do {
            let item = try ProjectLink(label:suggested ?? input.title,folder:input.folder.isEmpty ? nil : input.folder,thread:ProjectLink.parseChat(input.chat))
            guard item != original else { warning = "Change the name, folder or chat before reviewing."; return }
            let snapshot = studio.launch.snapshot
            let plan:ShortcutChangeSet
            if let original { plan = try .edit(original,to:item,in:snapshot) }
            else { plan = try ShortcutChangeSet(before:snapshot,after:snapshot.entries + [item]) }
            studio.present(.listReview(plan))
        } catch { warning=error.localizedDescription }
    }
}

private struct ProjectRow: View {
    let item: ProjectLink
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            Text(verbatim:item.label).font(.system(size:14,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
            if let service=item.provider {
                Text(service + " · Edits may sync through this provider").font(.system(size:12.5)).foregroundStyle(Color.warn)
            }
            if let folder=item.folder {
                Text(verbatim:folder).font(.system(size:12.2,design:.monospaced)).foregroundStyle(Color.sub)
                    .fixedSize(horizontal:false,vertical:true)
            }
            if let id=item.thread {
                Text("Chat · "+id.uuidString.lowercased()).font(.system(size:11.6,design:.monospaced))
                    .foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct ProjectImportSheet: View {
    @Bindable var studio:Studio
    @Bindable var input:EditingSession
    @ViewState private var warning:String?
    var body: some View {
        let list=studio.launch.offered
        let allowed=list.filter { input.checked.contains($0.id) }
        let shown=list.filter { ProjectSource.all.matches($0,query:input.search) }
        let shownIDs=Set(shown.map(\.id))
        let allShown=shownIDs.isSubset(of:input.checked)
        VStack(alignment:.leading,spacing:13) {
            SheetTitle(symbol:"folder",title:"Choose your Mac projects",
                       detail:"Check the suggested names, paths and chat IDs. Only checked shortcuts will be saved on this Mac. No project files or messages are copied.")
            HStack {
                SearchBox(text:$input.search,prompt:"Find a project").frame(maxWidth:196)
                Spacer()
                Text("\(allowed.count) of \(list.count) selected").font(.system(size:13,weight:.medium))
                Spacer()
                ActionButton(title:allShown && !shown.isEmpty ? "Deselect shown" : "Select shown",compact:true) {
                    if allShown { input.checked.subtract(shownIDs) }
                    else { input.checked.formUnion(shownIDs) }
                }.disabled(shown.isEmpty)
            }
            ScrollView {
                LazyVStack(spacing:0) {
                    if shown.isEmpty {
                        EmptyPane(icon:"magnifyingglass",title:"No matching suggestions",detail:"Clear the search to see all suggestions.")
                    }
                    ForEach(shown) { item in
                        Toggle(isOn:Binding(get:{ input.checked.contains(item.id) },set:{ newValue in
                            if newValue { input.checked.insert(item.id) } else { input.checked.remove(item.id) }
                        })) { ProjectRow(item:item).padding(.leading,5) }
                        .toggleStyle(.checkbox).padding(.vertical,12).padding(.horizontal,13)
                        Hairline()
                    }
                }
            }.frame(height:225).background(Color.surface,in:RoundedRectangle(cornerRadius:10))
            Text(warning ?? (input.checked.isSubset(of:shownIDs) ? "The last 50 list changes stay on this Mac for undo. Check the actual project in Codex before sending a request." : "Some selected projects are hidden by search. Clear the search to review them before saving."))
                .font(.system(size:12.3)).foregroundStyle(warning == nil ? Color.sub : Color.warn)
                .fixedSize(horizontal:false,vertical:true)
            HStack {
                ActionButton(title:"Later") { studio.sheet=nil }.keyboardShortcut(.cancelAction)
                Spacer()
                ActionButton(title:allowed.isEmpty ? "Save shortcuts" : (allowed.count == 1 ? "Save 1 shortcut" : "Save \(allowed.count) shortcuts"),icon:"lock",primary:true) {
                    do {
                        let snapshot=studio.launch.snapshot
                        studio.applyList(try ShortcutChangeSet(before:snapshot,after:snapshot.entries+allowed),imported:true)
                    } catch { warning=error.localizedDescription }
                }.disabled(allowed.isEmpty || !studio.launch.maySave || !input.checked.isSubset(of:shownIDs))
            }
        }.padding(22).frame(width:615).background(Color.canvas)
        .interactiveDismissDisabled(studio.launch.busy)
    }
}

struct ListReviewSheet: View {
    @Bindable var studio:Studio
    let plan: ShortcutChangeSet
    var body:some View {
        let adding = plan.removals.isEmpty
        let heading = plan.isUndo ? "Restore the previous list?" : plan.isReorder ? "Move this project to the top?" :
            plan.isEdit ? "Update this shortcut?" : adding ? "Save this shortcut?" : "Remove this shortcut?"
        let button = plan.isUndo ? "Restore list" : plan.isReorder ? "Move to top" :
            plan.isEdit ? "Save changes" : adding ? "Save shortcut" : "Remove shortcut"
        let losesDraft = studio.launch.willClearDrafts(plan)
        VStack(alignment:.leading,spacing:16) {
            SheetTitle(symbol:plan.isUndo ? "arrow.uturn.backward" : "folder",title:heading,
                       detail:"This changes your private shortcut list on this Mac. Your actual project and chat stay where they are.")
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    if plan.isReorder {
                        MiniTitle("New order")
                        ForEach(Array(plan.after.enumerated()),id:\.element.id) { index,entry in
                            Text(verbatim:"\(index+1).  " + entry.label).font(.system(size:13.5,weight:index == 0 ? .semibold : .regular))
                        }
                    }
                    if !plan.removals.isEmpty {
                        MiniTitle(plan.isEdit ? "Before" : "Remove from list")
                        ForEach(plan.removals) { ProjectRow(item:$0) }
                    }
                    if !plan.additions.isEmpty {
                        if plan.isEdit { Hairline() }
                        MiniTitle(plan.isEdit ? "After" : "Add to list")
                        ForEach(plan.additions) { ProjectRow(item:$0) }
                    }
                }.padding(16)
            }.frame(height:plan.isEdit ? 222 : 160).background(Color.surface,in:RoundedRectangle(cornerRadius:10))
            Notice(title:"\(plan.before.entries.count) before · \(plan.after.count) after",
                   text:losesDraft ? "This clears unsaved drafts for affected shortcuts across all accounts. Undo restores the shortcuts only." : "You can undo the last 50 changes. AgentHub never scans the project or sends this list to a server.",symbol:losesDraft ? "exclamationmark.triangle" : "lock",warning:losesDraft)
            HStack {
                Spacer()
                ActionButton(title:"Cancel") { studio.sheet=nil }.keyboardShortcut(.cancelAction)
                ActionButton(title:button,primary:true) {
                    studio.applyList(plan,imported:false)
                }.disabled(!studio.launch.maySave)
            }
        }.padding(22).frame(width:552).background(Color.canvas)
        .interactiveDismissDisabled(studio.launch.busy)
    }
}
