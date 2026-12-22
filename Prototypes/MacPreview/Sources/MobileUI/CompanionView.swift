import SwiftUI

/// Same SwiftUI presentation in the phone project and the Mac's companion preview.
public struct CompanionView:View {
    @Bindable private var model:CompanionModel
    private let onLock:() -> Void
    private let copyRequest:(String) -> Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    public init(model:CompanionModel,copyRequest:@escaping (String)->Bool = { _ in false },onLock:@escaping ()->Void) {
        self.model = model
        self.copyRequest = copyRequest
        self.onLock = onLock
    }
    public var body:some View {
        if model.nameMemory.phase == .opening {
            ProgressView("Checking for saved names…")
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .task { await model.loadNames() }
        } else {
            workspace
        }
    }

    private var workspace:some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width < 560
            #if os(iOS)
            let deviceAllowsSplit = UIDevice.current.userInterfaceIdiom == .pad
            #else
            let deviceAllowsSplit = true
            #endif
            let supportsSplit = deviceAllowsSplit && geometry.size.width >= (typeSize.isAccessibilitySize ? 1040 : 740)
            let split = supportsSplit && !(model.focused && model.current != nil)
            VStack(spacing:0) {
                top(split:split,canFocus:supportsSplit,narrow:narrow)
                Divider()
                #if os(iOS)
                if model.showsProjectHome {
                    YourProjects(model:model).id(model.account)
                    Divider()
                    InboxToolbar(model:model,personal:true)
                } else {
                    practice(split:split,width:geometry.size.width)
                }
                #else
                practice(split:split,width:geometry.size.width)
                #endif
            }.animation(reduce ? nil : .easeOut(duration:0.15),value:model.selected)
        }
        .tint(Color.hubAccent).background(Color.hubBase.ignoresSafeArea())
        #if os(iOS)
        .sheet(item:$model.requestWindow) { window in
            RequestWindowView(model:model,window:window,write:copyRequest)
        }
        #endif
        .sheet(isPresented:$model.showsAccounts) { MobileAccounts(model:model) }
        .sheet(isPresented:$model.showsDrafts,onDismiss:model.draftsDismissed) { MobileDrafts(model:model) }
        .sheet(isPresented:$model.showSetup) { MobileSetup(model:model) }
        .sheet(item:$model.assignment) { ticket in AssignmentSheet(model:model,ticket:ticket) }
        .sheet(item:$model.choiceReview) { choice in ChoiceSheet(model:model,choice:choice) }
        .sheet(item:$model.review) { selection in MobileReview(model:model,request:selection) }
    }

    private func practice(split:Bool,width:CGFloat) -> some View {
        HStack(spacing:0) {
            if split || model.current == nil {
                VStack(spacing:0) {
                    MobileInbox(model:model,split:split)
                    Divider()
                    InboxToolbar(model:model)
                }.frame(width:split ? min(410,max(336,width * 0.37)) : nil)
                if split { Divider() }
            }
            if let item = model.current {
                MobileConversation(model:model,item:item).id(DraftKey(account:model.account,item:item.id))
            } else if split {
                NextRequestPreview(model:model)
            }
        }.frame(maxHeight:.infinity)
    }

    private var supportsHome:Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }

    private var personal:Bool { supportsHome && model.showsProjectHome }

    private func top(split:Bool,canFocus:Bool,narrow:Bool) -> some View {
        let back = !personal && !split && model.current != nil
        let large = typeSize.isAccessibilitySize || (narrow && typeSize >= .xxLarge)
        return HStack(spacing:6) {
            if back {
                Button { model.back() } label:{
                    Image(systemName:"chevron.backward").font(.body.weight(.semibold))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Back to inbox").accessibilityIdentifier("inbox.back")
            } else if !personal && supportsHome {
                Button { model.openProjectHome() } label:{
                    Image(systemName:"folder.fill").font(.body.weight(.medium)).foregroundStyle(Color.hubAccent)
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Your projects").accessibilityIdentifier("inbox.projects")
            } else if !narrow || !large {
                HubMark().frame(width:34,height:34).padding(.trailing,3)
            }
            if !narrow || !large {
                VStack(alignment:.leading,spacing:2) {
                    Text("AgentHub").font(.headline.weight(.bold)).lineLimit(1)
                    Text(personal ? "On this device" : "Practice inbox").font(.footnote.weight(.medium)).foregroundStyle(Color.hubAccent).lineLimit(1)
                }.fixedSize(horizontal:true,vertical:false).accessibilityElement(children:.combine)
            }
            Spacer(minLength:0)
            if !personal && canFocus && model.current != nil {
                Button { model.focused.toggle() } label:{
                    Image(systemName:model.focused ? "rectangle.split.2x1" : "arrow.up.left.and.arrow.down.right").frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityIdentifier("inbox.focus").accessibilityLabel(model.focused ? "Show inbox beside reply" : "Focus on reply")
            }
            Button { model.showsAccounts = true } label:{
                HStack(spacing:6) {
                    if !large { Image(systemName:"person.crop.circle").font(.headline) }
                    Text(verbatim:model.accountTitle).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85).truncationMode(.middle)
                    Image(systemName:"chevron.up.chevron.down").font(.caption)
                }.padding(.horizontal,10).padding(.vertical,5).frame(minWidth:48,minHeight:44).contentShape(Rectangle())
                    .background(Color.hubAccent.opacity(0.085),in:Capsule()).foregroundStyle(Color.hubAccent)
            }.accessibilityLabel("Choose account").accessibilityValue(model.accountTitle).accessibilityIdentifier("inbox.account")
            Button(action:onLock) {
                Image(systemName:"lock").font(.headline).frame(width:44,height:44).contentShape(Rectangle())
            }.accessibilityLabel("Lock AgentHub").accessibilityIdentifier("inbox.lock")
        }.padding(.leading, back || (supportsHome && !personal) ? 4 : 16).padding(.trailing,6)
            .padding(.vertical,7).buttonStyle(.plain).background(Color.hubCard)
    }
}

/// Keep the queue shortcut and draft tray reachable without scrolling
/// back to the search controls or stretching for the account menu.
private struct InboxToolbar:View {
    let model:CompanionModel
    var personal = false
    var body:some View {
        let mine = model.showingMyQueue
        HStack(spacing:4) {
            if personal {
                tool("Practice",short:"Try it",icon:"tray",id:"Practice") {
                    model.openPracticeInbox()
                }.accessibilityHint("Explore the sample team inbox")
            } else {
                tool(mine ? "Team inbox" : "My queue",short:mine ? "Team" : "Mine",
                     icon:mine ? "tray.full.fill" : "person.fill",id:"MyQueue",
                     count:mine ? model.pendingCount : model.myQueueCount,primary:true) {
                    model.toggleMyQueue()
                }.accessibilityHint(mine ? "Show all open requests" : "Show open requests assigned to you")
            }
            tool("Drafts",short:"Drafts",icon:"doc.text",id:"Drafts",count:model.draftTotal) {
                model.showsDrafts = true
            }
            #if os(iOS)
            tool("Compose",short:"Write",icon:"square.and.pencil",id:"Compose",primary:personal) {
                model.startRequest()
            }.accessibilityHint("Prepare a request to copy into ChatGPT")
            #else
            tool("Accounts",short:"Labels",icon:"person.2",id:"Accounts") { model.showsAccounts = true }
            #endif
            tool("Setup",short:"Setup",icon:"laptopcomputer",id:"Setup") { model.showSetup = true }
        }.padding(.horizontal,9).padding(.vertical,6).background(Color.hubCard)
    }

    private func tool(_ label:String,short:String,icon:String,id:String,count:Int? = nil,
                      primary:Bool = false,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            VStack(spacing:3) {
                HStack(spacing:5) {
                    Image(systemName:icon).font(.body.weight(.medium))
                    if let count, count > 0 {
                        Text(String(count)).font(.footnote.monospacedDigit().bold())
                            .padding(.horizontal,5).padding(.vertical,1)
                            .background((primary ? Color.white : Color.hubAccent).opacity(0.16),in:Capsule())
                    }
                }
                ViewThatFits(in:.horizontal) {
                    Text(label).fixedSize()
                    Text(short).fixedSize()
                    Text(short).lineLimit(1).minimumScaleFactor(0.8)
                }.font(.footnote.weight(.semibold))
            }.frame(minWidth:44,maxWidth:.infinity,minHeight:50).padding(.vertical,2)
                .contentShape(Rectangle())
                .foregroundStyle(primary ? .white : Color.hubAccent)
                .background(primary ? Color.hubButton : .clear,in:RoundedRectangle(cornerRadius:15))
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityValue(count.map(String.init) ?? "")
            .accessibilityIdentifier("tab." + id)
        #if os(iOS)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityShowsLargeContentViewer { Label(label,systemImage:icon) }
        #endif
    }
}

struct CompanionButtonStyle:ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .padding(.horizontal,14).padding(.vertical,10).frame(minHeight:46)
            .background(enabled ? Color.hubButton : Color.hubRule.opacity(0.5),in:RoundedRectangle(cornerRadius:14))
            .foregroundStyle(enabled ? .white : Color.hubSecondary)
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

private struct MobileInbox:View {
    @Bindable var model:CompanionModel
    let split:Bool
    @Environment(\.dynamicTypeSize) private var size
    private func menu<Choices:View>(_ name:String,icon:String,value:String,active:Bool,@ViewBuilder choices:() -> Choices) -> some View {
        Menu(content:choices) {
            HStack(spacing:6) {
                Image(systemName:icon).foregroundStyle(Color.hubAccent)
                Text(value).font(.subheadline.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                Image(systemName:"chevron.down").font(.footnote.weight(.medium)).foregroundStyle(Color.hubSecondary)
            }.padding(.horizontal,11).padding(.vertical,6).frame(maxWidth:.infinity,minHeight:44)
                .foregroundStyle(active ? Color.hubAccent : Color.primary)
                .background(active ? Color.hubAccent.opacity(0.12) : .clear)
                .contentShape(Rectangle())
        }.menuIndicator(.hidden).buttonStyle(.plain).accessibilityLabel(name).accessibilityIdentifier(name == "Filter team" ? "filter.team" : "filter.status").accessibilityValue(value)
    }
    var body:some View {
        let visible = model.matches
        ScrollView {
            LazyVStack(alignment:.leading,spacing:model.compact ? 9 : 12) {
                InboxHeading(model:model,split:split,visible:visible)
                SidebarSearchField(text:Binding(get:{ model.filter },set:{ model.filterInbox(query:$0) }),isActive:$model.searchActive)
                let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing:0)) : AnyLayout(HStackLayout(spacing:0))
                layout {
                    menu("Show requests",icon:"tray",value:model.folder.rawValue,active:model.folder != .pending) {
                        Picker("Show requests",selection:Binding(get:{ model.folder },set:{ model.filterInbox(show:$0) })) {
                            ForEach(CompanionModel.Folder.allCases) { Text($0.rawValue).tag($0) }
                        }
                    }
                    Divider()
                    menu("Filter team",icon:"person.2",value:model.team.rawValue,active:model.team != .everyone) {
                        Picker("Filter team",selection:Binding(get:{ model.team },set:{ model.filterInbox(owner:$0) })) {
                            ForEach(CompanionModel.TeamFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                    }
                }.background(Color.hubCard).clipShape(RoundedRectangle(cornerRadius:14))
                    .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(Color.hubRule))
                if visible.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:model.showingMyQueue ? "checkmark.circle" : "tray").font(.title2).foregroundStyle(Color.hubAccent)
                        Text(model.showingMyQueue ? "Your queue is clear" : model.filter.isEmpty ? "No requests here" : "No matches")
                            .font(.headline).multilineTextAlignment(.center)
                        Button("Show everything") { model.filterInbox(query:"",show:.all,owner:.everyone) }.frame(minHeight:44)
                    }.frame(maxWidth:.infinity).padding(.vertical,30)
                }
                ForEach(visible) { item in
                    SidebarActivityRowContent(thread:item,projectLabel:item.project,hasDraft:!model.draft(item).isEmpty,
                        answered:model.answer(item) != nil,selected:item == model.current,
                        owner:model.assignee(item).rawValue,compact:model.compact && !size.isAccessibilitySize) { model.select(item) }.accessibilityIdentifier("inbox." + item.id)
                }
                Label("Sample requests stay on this device.",systemImage:"lock")
                    .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true).lineSpacing(2)
                    .padding(.vertical,5)
            }.padding(.horizontal,15).padding(.vertical,12)
        }.scrollDismissesKeyboard(.interactively)
    }
}

/// Keep the illustration in one place. On iPad it moves to the detail
/// column, leaving the sidebar focused on the list and its filters.
private struct InboxHeading:View {
    let model:CompanionModel
    let split:Bool
    let visible:[CompanionItem]
    @Environment(\.dynamicTypeSize) private var size
    private var illustrated:Bool { !split && !model.compact && size < .xxLarge }

    private var summary:String {
        if model.folder == .pending {
            let mine = visible.filter { model.assignee($0) == .me }.count
            return model.team == .mine ? "\(mine) open" : "\(visible.count) open · \(mine) for you"
        }
        return model.folder == .done ? "\(visible.count) replied" : "\(visible.count) shown"
    }
    var body:some View {
        HStack {
            VStack(alignment:.leading,spacing:2) {
                Text(model.showingMyQueue ? "My queue" : "Inbox").font(.title.bold())
                    .foregroundStyle(illustrated ? .white : Color.primary)
                Text(summary).font(.subheadline.weight(.medium)).monospacedDigit()
                    .foregroundStyle(illustrated ? .white : Color.hubSecondary)
            }.accessibilityElement(children:.combine).accessibilityAddTraits(.isHeader)
            Spacer(minLength:2)
            Button { model.compact.toggle() } label:{
                Image(systemName:model.compact ? "rectangle.grid.1x2" : "list.bullet")
                    .font(.headline).foregroundStyle(Color.hubAccent)
                    .frame(width:44,height:44).background(Color.hubCard,in:Circle())
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("inbox.density")
                .accessibilityLabel(model.compact ? "Use comfortable list" : "Use compact list")
        }
        .padding(.leading,illustrated ? 16 : 0).padding(.trailing,illustrated ? 10 : 0)
        .padding(.vertical,illustrated ? 13 : 0)
        .background {
            if illustrated {
                CompanionRidge()
                    .overlay(LinearGradient(stops:[
                        .init(color:Color(red:0.02,green:0.18,blue:0.19),location:0),
                        .init(color:Color(red:0.02,green:0.18,blue:0.19).opacity(0.84),location:0.41),
                        .init(color:.clear,location:0.75)
                    ],startPoint:.leading,endPoint:.trailing))
                    .clipShape(RoundedRectangle(cornerRadius:20))
            }
        }
    }
}

/// Respect the current search and ownership filters, including a queue
/// with no work. Completed replies and updates remain readable in All.
private struct NextRequestPreview:View {
    let model:CompanionModel
    private var next:CompanionItem? { model.nextRequest ?? model.matches.first }

    private func action(_ item:CompanionItem) -> String {
        if model.answer(item) != nil { return "View reply" }
        if item.kind == .note { return "Read update" }
        return model.draft(item).isEmpty ? "Open request" : "Continue draft"
    }
    var body:some View {
        GeometryReader { area in
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    CompanionRidge().frame(height:172).clipShape(RoundedRectangle(cornerRadius:24))
                    if let item = next {
                        let open = model.answer(item) == nil && item.kind != .note
                        Text(open ? "Up next" : "In this view").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        VStack(alignment:.leading,spacing:15) {
                            ProjectHeading(item:item,urgent:open && item.urgent)
                            Text(item.title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
                                .accessibilityAddTraits(.isHeader)
                            Text(item.question).foregroundStyle(Color.hubSecondary)
                                .fixedSize(horizontal:false,vertical:true).lineSpacing(2)
                            if item.kind != .note {
                                Label(model.assignee(item).label,systemImage:"person.crop.circle")
                                    .font(.callout.weight(.medium)).foregroundStyle(Color.hubAccent)
                            }
                            Button { model.select(item) } label:{
                                HStack {
                                    Text(action(item))
                                    Spacer()
                                    Image(systemName:"arrow.forward").accessibilityHidden(true)
                                }
                            }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("next.open")
                                .accessibilityHint(item.project)
                        }.padding(20)
                            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:20,style:.continuous))
                            .overlay(RoundedRectangle(cornerRadius:20,style:.continuous).strokeBorder(Color.hubRule))
                        Label("Practise a reply or a handoff here. Nobody will receive a message.",systemImage:"lock.shield")
                            .font(.callout).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                    } else {
                        ContentUnavailableView("No requests in this view",systemImage:"tray",
                            description:Text("Choose another filter or open your drafts."))
                    }
                }.padding(26).frame(maxWidth:590,minHeight:area.size.height,alignment:.center).frame(maxWidth:.infinity)
            }
        }
    }
}

extension Teammate {
    var label:String { self == .me ? "Assigned to you" : "With " + rawValue }
}

private struct ProjectHeading:View {
    let item:CompanionItem
    let urgent:Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    var body:some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked ? AnyLayout(VStackLayout(alignment:.leading,spacing:8)) : AnyLayout(HStackLayout(spacing:10))
        layout {
            if !stacked {
                Image(systemName:item.symbol).font(.title3.weight(.medium)).foregroundStyle(.white)
                    .frame(width:44,height:44).background(Color.hubButton,in:RoundedRectangle(cornerRadius:14))
                    .accessibilityHidden(true)
            }
            VStack(alignment:.leading,spacing:3) {
                Text(item.project).font(.title3.bold()).fixedSize(horizontal:false,vertical:true)
                Text(item.agent + " · " + item.kind.rawValue).font(.subheadline).foregroundStyle(Color.hubSecondary)
            }
            if urgent {
                if !stacked { Spacer(minLength:0) }
                UrgentBadge()
            }
        }.accessibilityElement(children:.combine)
    }
}

private struct MobileConversation:View {
    @Bindable var model:CompanionModel
    let item:CompanionItem
    @FocusState private var writing:Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    private var large:Bool { typeSize >= .xxLarge }
    var body:some View {
        VStack(spacing:0) {
            ScrollViewReader { proxy in
                GeometryReader { space in
                    thread(proxy,short:space.size.height < 210)
                        .onChange(of:writing) { _,active in
                            if active { proxy.scrollTo(model.editorRevision,anchor:.bottom) }
                        }
                        .onChange(of:space.size.height) { _,_ in
                            if writing { proxy.scrollTo(model.editorRevision,anchor:.bottom) }
                        }
                }
            }
            actionBar.fixedSize(horizontal:false,vertical:true)
        }
    }

    // Keep the action bar outside the scroll view so the final editable
    // line cannot hide under its buttons when the keyboard changes height.
    private func thread(_ scroll:ScrollViewProxy,short:Bool) -> some View {
        let owner = model.account
        let draft = model.draft(item)
        return ScrollView {
            VStack(alignment:.leading,spacing:14) {
                ProjectHeading(item:item,urgent:item.urgent && model.answer(item) == nil)
                if item.kind != .note && model.answer(item) == nil {
                    let layout = large ? AnyLayout(VStackLayout(alignment:.leading,spacing:8)) : AnyLayout(HStackLayout(spacing:8))
                    layout {
                        Menu {
                            ForEach(Teammate.allCases) { recipient in
                                Button {
                                    model.proposeAssignment(item,to:recipient)
                                } label:{
                                    if model.assignee(item) == recipient { Label(recipient.rawValue,systemImage:"checkmark") }
                                    else { Text(recipient.rawValue) }
                                }.disabled(model.assignee(item) == recipient)
                            }
                        } label:{
                            HStack(spacing:6) {
                                Image(systemName:"person.crop.circle.fill")
                                Text(large ? model.assignee(item).rawValue : model.assignee(item).label)
                                    .fixedSize(horizontal:false,vertical:true)
                                Image(systemName:"chevron.down").font(.footnote.weight(.medium))
                            }.padding(.horizontal,12).padding(.vertical,5).frame(minHeight:44)
                                .background(Color.hubAccent.opacity(0.10),in:RoundedRectangle(cornerRadius:14))
                        }.menuIndicator(.hidden).buttonStyle(.plain).foregroundStyle(Color.hubAccent).accessibilityIdentifier("reply.assign").accessibilityLabel("Assign request").accessibilityValue(model.assignee(item).rawValue)
                        if !large { Spacer(minLength:0) }
                        if model.canUndoAssignment(item) {
                            Button("Undo handoff") { model.undoAssignment(item) }.frame(minHeight:44).accessibilityIdentifier("reply.undoTeam")
                        }
                    }.font(.callout.weight(.medium))
                }
                VStack(alignment:.leading,spacing:9) {
                    Text(item.title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                    Text(item.question).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                }.padding(17).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Color.hubCard,in:RoundedRectangle(cornerRadius:19))
                if let answer = model.answer(item) {
                    Text(verbatim:answer).lineSpacing(3).padding(15).background(Color.hubButton,in:RoundedRectangle(cornerRadius:19))
                        .foregroundStyle(Color.white).frame(maxWidth:.infinity,alignment:.trailing)
                    Label("Saved as an example. Nothing was sent.",systemImage:"checkmark.circle")
                        .font(.callout).foregroundStyle(Color.hubAccent)

                } else if item.kind != .note {
                    if item.kind == .review {
                        Label("A reply here cannot grant permission to change files.",systemImage:"shield").font(.callout).foregroundStyle(Color.hubSecondary)
                    }
                    quickReplies(draft:draft,owner:owner)
                    VStack(alignment:.leading,spacing:8) {
                        Text("Your reply").font(.headline)
                        if model.rejectedPaste(item),let message = model.problem(item) {
                            VStack(alignment:.leading,spacing:4) {
                                Label(message,systemImage:"exclamationmark.triangle")
                                    .font(.callout).foregroundStyle(Color.hubAmber).fixedSize(horizontal:false,vertical:true)
                                if !draft.isEmpty {
                                    Button("Keep previous draft") { model.keepDraft(item,owner:owner) }
                                        .font(.callout.bold()).frame(minHeight:44)
                                        .accessibilityIdentifier("reply.keepPrevious")
                                }
                            }.padding(.horizontal,13).padding(.vertical,8).frame(maxWidth:.infinity,alignment:.leading)
                                .background(Color.hubAmber.opacity(0.07),in:RoundedRectangle(cornerRadius:14))
                        }
                        TextField("Your reply",text:Binding(get:{ model.draft(item) },
                            set:{ model.update($0,for:item,owner:owner) }),
                            prompt:Text("Write your own reply…").foregroundStyle(Color.hubSecondary),axis:.vertical)
                            .textFieldStyle(.plain).lineLimit(short ? 1...2 : 2...6).focused($writing).padding(14)
                            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(writing ? Color.hubAccent : Color.hubRule,
                                                                                   lineWidth:writing ? 2 : 1))
                            .accessibilityLabel("Your reply").accessibilityIdentifier("reply.input")
                            .padding(.bottom,4)
                            .background {
                                GeometryReader { field in
                                    Color.clear.onChange(of:field.size.height) { _,_ in
                                        if writing { scroll.scrollTo(model.editorRevision,anchor:.bottom) }
                                    }
                                }
                            }
                            .id(model.editorRevision)
                        if !model.rejectedPaste(item),let message = model.problem(item),!draft.isEmpty {
                            Text(message).font(.callout).foregroundStyle(Color.hubSecondary)
                        } else if !model.rejectedPaste(item),let last = model.lastAction { Text(last).font(.callout).foregroundStyle(Color.hubAccent) }
                        let info = large ? AnyLayout(VStackLayout(alignment:.leading,spacing:4)) : AnyLayout(HStackLayout())
                        info {
                            Text("Only on this device").font(.footnote).foregroundStyle(Color.hubSecondary)
                            if !large { Spacer() }
                            Text("\(draft.count) / 1,000").monospacedDigit().font(.footnote)
                                .foregroundStyle(draft.count > 1000 ? Color.hubAmber : Color.hubSecondary)
                                .accessibilityLabel("\(draft.count) of 1,000 characters")
                        }
                    }

                }
            }.padding(18).frame(maxWidth:620).frame(maxWidth:.infinity)
        }.scrollDismissesKeyboard(.interactively)
    }
    private func quickReplies(draft:String,owner:UUID) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Quick replies").font(.headline).accessibilityAddTraits(.isHeader)
            VStack(spacing:0) {
                ForEach(item.choices,id:\.self) { answer in
                    let chosen = draft == answer
                    if answer != item.choices.first { Divider().padding(.leading,14) }
                    Button {
                        writing = false
                        model.choose(answer,for:item,owner:owner)
                    } label:{
                        HStack(spacing:10) {
                            Image(systemName:chosen ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(Color.hubAccent).accessibilityHidden(true)
                            Text(answer).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                                .fontWeight(chosen ? .semibold : .regular)
                            Spacer(minLength:0)
                        }.padding(.horizontal,14).padding(.vertical,10).frame(minHeight:49)
                            .background(chosen ? Color.hubAccent.opacity(0.12) : Color.clear)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }.background(Color.hubCard).clipShape(RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.hubRule))
        }
    }
    private var actionBar:some View {
        VStack(spacing:0) {
            Divider()
            HStack(spacing:9) {
                if item.kind != .note && model.answer(item) == nil {
                    Button { model.back() } label:{ Image(systemName:"tray").font(.system(size:21)).frame(width:44,height:46).contentShape(Rectangle()) }
                        .accessibilityLabel("Inbox").accessibilityIdentifier("reply.inbox").buttonStyle(.plain)
                }
                if model.answer(item) != nil {
                    Button("Undo reply") { model.undo(item) }.frame(minHeight:44).accessibilityIdentifier("reply.undo")
                    Spacer()
                    Button(model.nextRequest == nil ? "Inbox" : "Next request") { model.next() }
                        .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.next")
                } else if item.kind == .note {
                    Button { model.back() } label:{ Text("Back to inbox").frame(maxWidth:.infinity) }.buttonStyle(CompanionButtonStyle())
                } else {
                    if writing {
                        Button { writing = false } label:{ Image(systemName:"keyboard.chevron.compact.down").font(.system(size:21)).frame(width:44,height:46).contentShape(Rectangle()) }
                            .accessibilityLabel("Hide keyboard").accessibilityIdentifier("reply.keyboard").buttonStyle(.plain)
                    } else {
                        Button { model.showsDrafts = true } label:{ Image(systemName:"square.and.pencil").font(.system(size:21)).frame(width:44,height:46).contentShape(Rectangle()) }
                            .accessibilityLabel("Drafts").buttonStyle(.plain)
                    }
                    Button { writing = false; model.preview(item) } label:{
                        if large { Text("Review").frame(maxWidth:.infinity) }
                        else { Label("Review reply",systemImage:"text.badge.checkmark").frame(maxWidth:.infinity) }
                    }.buttonStyle(CompanionButtonStyle()).accessibilityLabel("Review reply").accessibilityIdentifier("reply.review").disabled(model.problem(item) != nil)
                }
            }.padding(.horizontal,large ? 8 : 13).padding(.vertical,8).frame(maxWidth:640)
        }.frame(maxWidth:.infinity).background(Color.hubCard)
    }
}
