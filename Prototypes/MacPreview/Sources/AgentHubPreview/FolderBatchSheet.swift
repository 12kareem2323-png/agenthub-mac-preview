import SwiftUI
import DemoModel

/// Only the pasted paths survive a trip to Finder. Review selections are
/// rebuilt from the current snapshot whenever a new sheet is presented.
struct FolderBatchSheet: View {
    @Bindable var studio: Studio
    @Bindable var input: EditingSession
    @ViewState private var parsed: FolderBatch?
    @ViewState private var parsing = false
    @ViewState private var warning: String?
    @FocusState private var writing: Bool

    private var panelHeight:CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 700
        let window = NSApp.mainWindow?.contentView?.bounds.height ?? 700
        return max(454,min(580,screen - 130,window - 84))
    }
    var body: some View {
        Group {
            if let parsed {
                FolderSelection(studio:studio, batch:parsed) {
                    self.parsed = nil
                }
            } else {
                pasteStep
            }
        }
        .padding(22).frame(width:530,height:panelHeight)
        .background(Color.canvas)
        .interactiveDismissDisabled(studio.launch.busy)
        .task(id:parsing) {
            guard parsing else { return }
            let text = input.pastedPaths
            let before = studio.launch.snapshot
            let result = await Task.detached(priority:.userInitiated) {
                Result { try FolderBatch(text:text,before:before) }
            }.value
            guard !Task.isCancelled, input === studio.editing, text == input.pastedPaths else { return }
            parsing = false
            switch result {
            case .success(let batch): parsed = batch
            case .failure(let error): warning = error.localizedDescription
            }
        }
    }

    private var pasteStep: some View {
        VStack(alignment:.leading,spacing:15) {
            SheetTitle(symbol:"folder.badge.plus",title:"Add several folders",
                       detail:"Create a shortcut for each project. AgentHub only uses the paths you paste here.")
            HStack(spacing:12) {
                Image(systemName:"doc.on.clipboard").font(.title2).foregroundStyle(Color.sea)
                Text("Select folders in Finder and press **⌥⌘C**. Come back here and press **⌘V** to paste one path per line.")
                    .font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
            }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                .background(Color.pickedSoft,in:RoundedRectangle(cornerRadius:12))
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Text("Folder paths").font(.system(size:13,weight:.semibold))
                    Spacer()
                    Text("Up to \(100 - studio.launch.snapshot.entries.count) more").font(.system(size:12)).foregroundStyle(Color.sub)
                }
                ZStack(alignment:.topLeading) {
                    TextEditor(text:Binding(get:{input.pastedPaths},set:{
                        input.setPaths($0)
                        warning = nil
                    })).id(input.pathsVersion).scrollContentBackground(.hidden)
                        .font(.system(size:13,design:.monospaced)).autocorrectionDisabled()
                        .accessibilityLabel("Folder paths, one per line").accessibilityIdentifier("folders.paths")
                        .focused($writing).padding(9)
                    if input.pastedPaths.isEmpty {
                        Text("Paste the full paths here").foregroundStyle(Color.sub)
                            .padding(.horizontal,14).padding(.vertical,10).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }.background(Color.surface,in:RoundedRectangle(cornerRadius:11))
                    .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(writing ? Color.sea : Color.stroke,lineWidth:writing ? 1.5 : 1))
                    .onAppear { writing = true }
            }
            if input.pasteTooLarge {
                HStack {
                    Text("That paste was too large. Try a smaller group.").foregroundStyle(Color.warn)
                    Spacer()
                    Button("Keep previous paths") { input.setPaths(input.pastedPaths) }
                }.font(.system(size:12.5))
            } else {
                Text(warning ?? "You can rename or uncheck projects before saving.")
                    .foregroundStyle(warning == nil ? Color.sub : Color.warn).font(.system(size:12.5))
                    .fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                ActionButton(title:"One project",icon:"chevron.backward",compact:true) {
                    input.severalFolders = false
                }
                Spacer()
                ActionButton(title:"Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title:parsing ? "Checking…" : "Review folders",primary:true) {
                    warning = nil
                    parsing = true
                }.disabled(input.pasteTooLarge || input.pastedPaths.isEmpty || !studio.launch.maySave)
                    .keyboardShortcut(.defaultAction).accessibilityIdentifier("folders.review")
            }
        }.disabled(parsing)
    }
}

private struct FolderSelection: View {
    @Bindable var studio: Studio
    let batch: FolderBatch
    let back: () -> Void
    @ViewState private var checked: Set<Int> = []
    @ViewState private var edits = FolderBatch.Edits()
    @ViewState private var warning: String?

    private var remaining: Int { 100 - batch.before.entries.count }
    private func message(_ issues:[Int:String]) -> String {
        if let warning { return warning }
        if let line = issues.keys.min(),let reason = issues[line] {
            return "Line \(line) · " + reason
        }
        if checked.count > remaining { return "There’s room for \(remaining) more. Uncheck \(checked.count - remaining) to continue." }
        if batch.rows.isEmpty { return "Go back to change the paths. No shortcuts have been added." }
        return "Only the checked shortcuts will be saved on this Mac. You can undo this group together."
    }

    var body: some View {
        let issues = edits.issues(in:batch,selecting:checked)
        VStack(alignment:.leading,spacing:12) {
            SheetTitle(symbol:"checklist",title:"Review folders",
                       detail:"Check each path. Select the ones you want and edit the suggested project names here.")
            HStack {
                Text("\(checked.count) of \(batch.rows.count) selected").font(.system(size:13,weight:.semibold)).monospacedDigit()
                Spacer()
                if !batch.rows.isEmpty {
                    let all = batch.rows.count == checked.count
                    ActionButton(title:all ? "Deselect all" : "Select all",compact:true) {
                        checked = all ? [] : Set(batch.rows.map(\.line))
                    }
                }
            }
            ScrollView {
                LazyVStack(alignment:.leading,spacing:0) {
                    if !batch.omissions.isEmpty {
                        VStack(alignment:.leading,spacing:5) {
                            Label("Skipped \(batch.omissions.count)",systemImage:"exclamationmark.circle")
                                .font(.system(size:13,weight:.semibold)).foregroundStyle(Color.warn)
                            ForEach(batch.omissions) { row in
                                Text("Line \(row.line) · \(row.reason.rawValue)").font(.system(size:12.5))
                            }
                        }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.insetField)
                    }
                    ForEach(batch.rows) { row in
                        choice(row,issue:issues[row.line])
                        Hairline()
                    }
                }
            }.background(Color.surface,in:RoundedRectangle(cornerRadius:11))
                .clipShape(RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(Color.stroke))
            Text(message(issues)).font(.system(size:12.5)).foregroundStyle(warning != nil || !issues.isEmpty || checked.count > remaining ? Color.warn : Color.sub)
                .fixedSize(horizontal:false,vertical:true).frame(minHeight:32,alignment:.leading)
            HStack {
                ActionButton(title:"Edit paths",icon:"chevron.backward",compact:true,action:back)
                Spacer()
                ActionButton(title:"Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title:checked.count == 1 ? "Save 1 shortcut" : checked.isEmpty ? "Save shortcuts" : "Save \(checked.count) shortcuts",
                             icon:"lock",primary:true,action:save)
                    .disabled(!issues.isEmpty || checked.isEmpty || checked.count > remaining || !studio.launch.maySave)
                    .accessibilityIdentifier("folders.save")
            }
        }
        .disabled(studio.launch.busy)
        .onChange(of:checked) { warning = nil }
    }

    private func choice(_ row: FolderBatch.Row,issue:String?) -> some View {
        let selected = checked.contains(row.line)
        let title = edits.name(for:row)
        return HStack(alignment:.top,spacing:10) {
            Toggle(isOn:Binding(get:{selected},set:{ value in
                if value { checked.insert(row.line) } else { checked.remove(row.line) }
            })) { Text("Include \(title)") }.labelsHidden().toggleStyle(.checkbox).padding(.top,4)
                .accessibilityLabel("Include \(title)").accessibilityIdentifier("folders.select.\(row.line)")
            VStack(alignment:.leading,spacing:5) {
                HStack(spacing:10) {
                    TextField("Project name",text:Binding(get:{edits.name(for:row)},set:{
                        edits.update($0,for:row)
                        warning = nil
                    })).id(edits.version(for:row))
                        .textFieldStyle(.plain).font(.system(size:13.5,weight:.semibold))
                        .padding(.horizontal,8).padding(.vertical,5)
                        .background(Color.surface,in:RoundedRectangle(cornerRadius:7))
                        .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(issue == nil ? Color.stroke : Color.warn))
                        .accessibilityLabel("Project name on line \(row.line)")
                        .accessibilityIdentifier("folders.name.\(row.line)").autocorrectionDisabled()
                    if issue != nil || title != row.name {
                        Button {
                            edits.update(row.name,for:row)
                            warning = nil
                        } label:{
                            Image(systemName:"arrow.counterclockwise").frame(width:24,height:24)
                                .foregroundStyle(Color.sea).contentShape(Rectangle())
                        }.buttonStyle(.plain).help("Reset suggested name")
                            .accessibilityLabel("Reset project name on line \(row.line)")
                    }
                    if let provider = row.provider {
                        Label(provider,systemImage:"icloud").font(.system(size:12)).foregroundStyle(Color.warn)
                    }
                }
                if let issue {
                    Label("Line \(row.line) · " + issue,systemImage:"exclamationmark.circle")
                        .font(.system(size:12.5)).foregroundStyle(Color.warn).fixedSize(horizontal:false,vertical:true)
                }
                Text(verbatim:row.folder).font(.system(size:12,design:.monospaced))
                    .foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(.horizontal,13).padding(.vertical,10).background(selected ? Color.pickedSoft : Color.clear)
    }

    private func save() {
        guard studio.launch.snapshot == batch.before, !studio.launch.usingExamples else {
            warning = ShortcutProblem.stale.localizedDescription
            return
        }
        do {
            let change = try edits.plan(in:batch,selecting:checked)
            studio.applyList(change,imported:false)
        } catch {
            warning = error.localizedDescription
        }
    }
}
