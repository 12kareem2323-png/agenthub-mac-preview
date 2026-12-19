import SwiftUI

/// Same SwiftUI presentation in the phone project and the Mac's companion preview.
public struct CompanionView:View {
    @Bindable private var model:CompanionModel
    private let onLock:() -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var typeSize
    public init(model:CompanionModel,onLock:@escaping ()->Void) { self.model = model; self.onLock = onLock }
    public var body:some View {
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
                HStack(spacing:0) {
                    if split || model.current == nil {
                        VStack(spacing:0) {
                            MobileInbox(model:model)
                            Divider()
                            HStack(spacing:0) {
                                tool("Accounts",icon:"person.2",value:"") { model.showsAccounts = true }
                                tool("Drafts",icon:"square.and.pencil",value:model.unfinishedCount == 0 ? "" : String(model.unfinishedCount)) { model.showsDrafts = true }
                                tool("Setup",icon:"laptopcomputer",value:"") { model.showSetup = true }
                            }.padding(.horizontal,6).padding(.vertical,5).background(Color.hubCard)
                        }.frame(width:split ? min(410,max(336,geometry.size.width * 0.37)) : nil)
                        if split { Divider() }
                    }
                    if let item = model.current {
                        MobileConversation(model:model,item:item,split:split).id(item.id + model.account.uuidString)
                    } else if split {
                        NextRequestPreview(model:model)
                    }
                }.frame(maxHeight:.infinity)
            }.animation(reduce ? nil : .easeOut(duration:0.15),value:model.selected)
        }
        .tint(Color.hubAccent).background(Color.hubBase.ignoresSafeArea())
        .sheet(isPresented:$model.showsAccounts) { MobileAccounts(model:model) }
        .sheet(isPresented:$model.showsDrafts) { MobileDrafts(model:model) }
        .sheet(isPresented:$model.showSetup) { MobileSetup(model:model) }
        .sheet(item:$model.assignment) { ticket in AssignmentSheet(model:model,ticket:ticket) }
        .sheet(item:$model.choiceReview) { choice in ChoiceSheet(model:model,choice:choice) }
        .sheet(item:$model.review) { selection in MobileReview(model:model,request:selection) }
    }

    private func tool(_ label:String,icon:String,value:String,action:@escaping ()->Void) -> some View {
        Button(action:action) {
            VStack(spacing:3) {
                HStack(spacing:4) {
                    Image(systemName:icon).font(.system(size:17,weight:.medium))
                    if !value.isEmpty { Text(value).font(.caption.bold()) }
                }
                Text(label).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(minWidth:44,maxWidth:.infinity,minHeight:46).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color.hubAccent)
        .accessibilityLabel(label).accessibilityValue(value).accessibilityIdentifier("tab." + label)
    }
    private func top(split:Bool,canFocus:Bool,narrow:Bool) -> some View {
        let back = !split && model.current != nil
        let large = typeSize.isAccessibilitySize || (narrow && typeSize >= .xxLarge)
        return HStack(spacing:6) {
            if back {
                Button { model.back() } label:{
                    Image(systemName:"chevron.backward").font(.body.weight(.semibold))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Back to inbox").accessibilityIdentifier("inbox.back")
            } else if !narrow || !large {
                HubMark().frame(width:34,height:34).padding(.trailing,3)
            }
            if !narrow || !large {
                VStack(alignment:.leading,spacing:2) {
                    Text("AgentHub").font(.headline.weight(.bold)).lineLimit(1)
                    Text("Team preview").font(.caption.weight(.medium)).foregroundStyle(Color.hubAccent).lineLimit(1)
                }.fixedSize(horizontal:true,vertical:false).accessibilityElement(children:.combine)
            }
            Spacer(minLength:0)
            if canFocus && model.current != nil {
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
        }.padding(.leading, back ? 4 : 16).padding(.trailing,6)
            .padding(.vertical,7).buttonStyle(.plain).background(Color.hubCard)
    }
}

struct CompanionButtonStyle:ButtonStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .padding(.horizontal,14).padding(.vertical,10).frame(minHeight:46)
            .background(Color.hubButton,in:RoundedRectangle(cornerRadius:14,style:.continuous))
            .foregroundStyle(.white).opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.52)
    }
}

private struct MobileInbox:View {
    @Bindable var model:CompanionModel
    @Environment(\.dynamicTypeSize) private var size
    private func menu<Choices:View>(_ name:String,icon:String,value:String,@ViewBuilder choices:() -> Choices) -> some View {
        Menu(content:choices) {
            HStack(spacing:6) {
                Image(systemName:icon).foregroundStyle(Color.hubAccent)
                Text(value).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength:0)
                Image(systemName:"chevron.down").font(.caption2).foregroundStyle(Color.hubSecondary)
            }.padding(.horizontal,11).frame(maxWidth:.infinity,minHeight:44)
                .background(Color.hubCard,in:RoundedRectangle(cornerRadius:12))
                .contentShape(Rectangle())
        }.menuIndicator(.hidden).buttonStyle(.plain).accessibilityLabel(name).accessibilityIdentifier(name == "Filter team" ? "filter.team" : "filter.status").accessibilityValue(value)
    }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:model.compact ? 9 : 12) {
                HStack {
                    Text("Inbox").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text(String(model.matches.count)).font(.subheadline.monospacedDigit().bold())
                        .padding(8).background(Color.hubAccent.opacity(0.12),in:Circle())
                        .foregroundStyle(Color.hubAccent).accessibilityLabel("\(model.matches.count) shown")
                    Spacer(minLength:2)
                    Button { model.compact.toggle() } label:{
                        Image(systemName:model.compact ? "rectangle.grid.1x2" : "list.bullet")
                            .frame(width:44,height:44).background(Color.hubCard,in:Circle())
                    }.buttonStyle(.plain).accessibilityIdentifier("inbox.density").accessibilityLabel(model.compact ? "Use comfortable list" : "Use compact list")
                }
                SidebarSearchField(text:Binding(get:{ model.filter },set:{ model.filterInbox(query:$0) }),isActive:$model.searchActive)
                let layout = size >= .xxLarge ? AnyLayout(VStackLayout(spacing:6)) : AnyLayout(HStackLayout(spacing:7))
                layout {
                    menu("Show requests",icon:"tray",value:model.folder.rawValue) {
                        Picker("Show requests",selection:Binding(get:{ model.folder },set:{ model.filterInbox(show:$0) })) {
                            ForEach(CompanionModel.Folder.allCases) { Text($0.rawValue).tag($0) }
                        }
                    }
                    menu("Filter team",icon:"person.2",value:model.team.rawValue) {
                        Picker("Filter team",selection:Binding(get:{ model.team },set:{ model.filterInbox(owner:$0) })) {
                            ForEach(CompanionModel.TeamFilter.allCases) { Text($0.rawValue).tag($0) }
                        }
                    }
                }
                if model.matches.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName:"tray").font(.title2).foregroundStyle(Color.hubAccent)
                        Text(model.filter.isEmpty ? "No requests here" : "No matches").font(.headline)
                        Button("Show everything") { model.filterInbox(query:"",show:.all,owner:.everyone) }.frame(minHeight:44)
                    }.frame(maxWidth:.infinity).padding(.vertical,30)
                }
                ForEach(model.matches) { item in
                    SidebarActivityRowContent(thread:item,projectLabel:item.project,hasDraft:!model.draft(item).isEmpty,
                        answered:model.answer(item) != nil,selected:item == model.current,
                        owner:model.assignee(item).rawValue,compact:model.compact && !size.isAccessibilitySize) { model.select(item) }.accessibilityIdentifier("inbox." + item.id)
                }
                Label("Practice inbox. Use ChatGPT for live requests.",systemImage:"info.circle")
                    .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true).lineSpacing(2)
                    .padding(.vertical,5)
            }.padding(.horizontal,15).padding(.vertical,12)
        }.scrollDismissesKeyboard(.interactively)
    }
}

/// A useful starting point for the second column on iPad. Respect the
/// current search and ownership filters, including a queue with no work.
private struct NextRequestPreview:View {
    @Bindable var model:CompanionModel
    private var next:CompanionItem? {
        let available = model.matches.filter { $0.kind != .note && model.answer($0) == nil }
        return available.first { $0.urgent && model.assignee($0) == .me } ??
            available.first { model.assignee($0) == .me } ?? available.first ?? model.matches.first
    }

    var body:some View {
        GeometryReader { area in
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    CompanionRidge().frame(height:156).clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
                    VStack(alignment:.leading,spacing:6) {
                        Text("Team inbox").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                        Text("Try a reply or hand a request to a teammate. Everything here stays in this preview.")
                            .foregroundStyle(Color.hubSecondary).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                    }
                    if let item = next {
                        VStack(alignment:.leading,spacing:11) {
                            Label(item.project + "  ·  " + item.agent,systemImage:item.symbol)
                                .font(.subheadline.bold()).foregroundStyle(Color.hubAccent)
                            Text(item.title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                            Text(item.question).foregroundStyle(Color.hubSecondary)
                                .fixedSize(horizontal:false,vertical:true).lineSpacing(2)
                            Button { model.select(item) } label:{
                                HStack {
                                    Text(model.draft(item).isEmpty ? "Open request" : "Continue draft")
                                    Spacer()
                                    Image(systemName:"arrow.forward")
                                }
                            }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("next.open")
                        }.padding(20)
                            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:20,style:.continuous))
                            .overlay(RoundedRectangle(cornerRadius:20,style:.continuous).strokeBorder(Color.hubRule))
                    } else {
                        Label("No requests in this view",systemImage:"tray").font(.headline)
                    }
                }.padding(26).frame(maxWidth:590,minHeight:area.size.height,alignment:.center).frame(maxWidth:.infinity)
            }
        }
    }
}

private struct MobileConversation:View {
    @Bindable var model:CompanionModel
    let item:CompanionItem
    let split:Bool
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
                HStack(spacing:11) {
                    Image(systemName:item.symbol).font(.system(size:21,weight:.medium)).foregroundStyle(.white)
                        .frame(width:44,height:44).background(Color.hubButton,in:RoundedRectangle(cornerRadius:14))
                    VStack(alignment:.leading,spacing:3) {
                        Text(item.project).font(.title3.bold())
                        Text(item.agent + "  ·  " + item.kind.rawValue).font(.subheadline).foregroundStyle(Color.hubSecondary)
                    }
                }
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
                                Image(systemName:"person.2")
                                Text(large ? model.assignee(item).rawValue :
                                    (model.assignee(item) == .me ? "Assigned to you" : "With " + model.assignee(item).rawValue))
                                    .fixedSize(horizontal:false,vertical:true)
                                Image(systemName:"chevron.down").font(.caption)
                            }.padding(.horizontal,12).padding(.vertical,5).frame(minHeight:44).background(Color.hubCard,in:Capsule())
                        }.menuIndicator(.hidden).buttonStyle(.plain).foregroundStyle(Color.hubAccent).accessibilityIdentifier("reply.assign").accessibilityLabel("Assign request").accessibilityValue(model.assignee(item).rawValue)
                        if !large { Spacer(minLength:0) }
                        if model.canUndoAssignment(item) {
                            Button("Undo handoff") { model.undoAssignment(item) }.frame(minHeight:44).accessibilityIdentifier("reply.undoTeam")
                        } else if item.urgent {
                            Label("Urgent",systemImage:"flag.fill").foregroundStyle(Color.hubAmber)
                        }
                    }.font(.callout.weight(.medium))
                }
                VStack(alignment:.leading,spacing:9) {
                    Text(item.title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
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
                    VStack(alignment:.leading,spacing:7) {
                        Text("Choose a reply").font(.headline)
                        ForEach(item.choices,id:\.self) { answer in
                            let chosen = draft == answer
                            Button { writing = false; model.choose(answer,for:item,owner:owner) } label:{
                                HStack(spacing:10) {
                                    Image(systemName:chosen ? "checkmark.circle.fill" : "circle").foregroundStyle(Color.hubAccent)
                                    Text(answer).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:0)
                                }.padding(.horizontal,13).padding(.vertical,9).frame(minHeight:46)
                                    .background(chosen ? Color.hubAccent.opacity(0.12) : Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                                    .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(chosen ? Color.hubAccent : Color.primary.opacity(0.09)))
                            }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
                        }
                    }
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
                        TextField("Write your own answer…",text:Binding(get:{ model.draft(item) },
                            set:{ model.update($0,for:item,owner:owner) }),axis:.vertical)
                            .textFieldStyle(.plain).lineLimit(short ? 1...2 : 2...6).focused($writing).padding(14)
                            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(writing ? Color.hubAccent : Color.primary.opacity(0.16)))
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
                            Text("\(draft.count) / 1,000").monospacedDigit().font(.caption).foregroundStyle(Color.hubSecondary)
                        }
                    }

                }
            }.padding(18).frame(maxWidth:620).frame(maxWidth:.infinity)
        }.scrollDismissesKeyboard(.interactively)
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
                    Button(model.matches.contains(where:{$0.kind != .note && model.answer($0) == nil && $0 != item}) ? "Next request" : "Inbox") { model.next() }
                        .buttonStyle(CompanionButtonStyle())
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
                        else { Label("Review reply",systemImage:"arrow.right").frame(maxWidth:.infinity) }
                    }.buttonStyle(CompanionButtonStyle()).accessibilityLabel("Review reply").accessibilityIdentifier("reply.review").disabled(model.problem(item) != nil)
                }
            }.padding(.horizontal,large ? 8 : 13).padding(.vertical,8).frame(maxWidth:640)
        }.frame(maxWidth:.infinity).background(Color.hubCard)
    }
}
