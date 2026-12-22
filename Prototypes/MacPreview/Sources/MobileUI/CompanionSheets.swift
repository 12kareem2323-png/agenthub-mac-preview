import SwiftUI

private struct CompanionSheet<BodyView:View>:View {
    let title:String
    var closeTitle = "Done"
    var shortReview = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content:() -> BodyView
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Text(title).font(.title2.bold()).fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(closeTitle) { dismiss() }.frame(minWidth:56,minHeight:44).fixedSize(horizontal:true,vertical:false)
            }.padding(.horizontal,18).padding(.vertical,9)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:15) { content() }
                    .frame(maxWidth:.infinity,alignment:.leading).padding(19)
            }.scrollDismissesKeyboard(.interactively)
        }.tint(Color.hubAccent).background(Color.hubBase.ignoresSafeArea())
        #if os(macOS)
        .frame(width:396,height:478)
        #else
        .presentationDetents(shortReview && typeSize < .xLarge ? [.fraction(0.64),.large] : [.large]).presentationDragIndicator(.visible)
        #endif
    }
}

struct MobileAccounts:View {
    @Bindable var model:CompanionModel
    @ScreenState private var value = ""
    @ScreenState private var adding = false
    @ScreenState private var tooLong = false
    @ScreenState private var revision = 0
    @ScreenState private var query = ""
    @FocusState private var entering:Bool
    @FocusState private var searching:Bool
    @Environment(\.dynamicTypeSize) private var size

    private var error:String? {
        if tooLong { return "That paste was too long. Your previous list is unchanged." }
        guard !value.isEmpty else { return nil }
        do { _ = try model.proposedLabels(value); return nil }
        catch { return error.message }
    }

    var body:some View {
        CompanionSheet(title:adding ? "Add labels" : "Accounts",closeTitle:adding ? "Cancel" : "Done") {
            if adding { labelForm }
            else { labelList }
        }
        .safeAreaInset(edge:.bottom,spacing:0) {
            if !searching {
                VStack(spacing:0) {
                    Divider()
                    controls.padding(.horizontal,17).padding(.vertical,10)
                }.background(Color.hubCard).tint(Color.hubAccent)
            }
        }
    }

    @ViewBuilder private var controls:some View {
        if adding {
            let count = value.split(whereSeparator:\.isNewline).count
            HStack(spacing:10) {
                Button {
                    entering = false
                    adding = false
                } label:{
                    Image(systemName:"chevron.backward").font(.headline)
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Back to accounts").accessibilityIdentifier("account.back")
                Button {
                    guard !tooLong,model.addLabels(value) else { return }
                    model.showsAccounts = false
                } label:{
                    Text(size.isAccessibilitySize ? "Add" : "Add and use first · \(count)")
                        .frame(maxWidth:.infinity)
                }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("account.add")
                    .disabled(count == 0 || error != nil)
            }
        } else if model.profiles.count < 32 {
            Button {
                query = ""
                adding = true
            } label:{
                Label("Add labels",systemImage:"plus").frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.plain).foregroundStyle(Color.hubAccent).font(.headline)
                .accessibilityIdentifier("account.begin")
        } else {
            Text("32 of 32 labels in use").font(.footnote).foregroundStyle(Color.hubSecondary)
        }
    }

    @ViewBuilder private var labelForm:some View {
        Text("Use one nickname per line. The first label will open when you add the list.")
            .font(.body).fixedSize(horizontal:false,vertical:true)
        TextField("Design team\nEngineering",text:Binding(get:{ value },set:{ newText in
            tooLong = newText.utf8.count > 3300
            if tooLong { revision &+= 1 }
            else { value = newText }
        }),axis:.vertical)
            .accessibilityLabel("Account nicknames, one per line").accessibilityIdentifier("account.names")
            .lineLimit(3...6).textFieldStyle(.plain).autocorrectionDisabled().focused($entering)
            .padding(14).background(Color.hubCard,in:RoundedRectangle(cornerRadius:13))
            .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(
                error != nil ? Color.hubAmber : entering ? Color.hubAccent : Color.hubRule,lineWidth:1.5))
            .id(revision)
        if let error {
            Label(error,systemImage:"exclamationmark.circle").font(.callout).foregroundStyle(Color.hubAmber)
                .fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("account.error")
        }
        if tooLong {
            Button(value.isEmpty ? "Try again" : "Keep previous list") { tooLong = false }.frame(minHeight:44)
        }
        Text("Room for \(32 - model.profiles.count) labels. Use up to 28 characters per name.").font(.subheadline).foregroundStyle(Color.hubSecondary)
        Label("Use nicknames only. Keep emails, keys and passwords out of this list.",systemImage:"lock")
            .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
    }

    @ViewBuilder private var labelList:some View {
        let visible = model.profiles(matching:query)
        Label("Local account labels",systemImage:"person.2").font(.headline).foregroundStyle(Color.hubAccent)
        Text("Each label has its own drafts. Check your actual account in ChatGPT before sending.").font(.callout).foregroundStyle(Color.hubSecondary)
        Toggle("Hide names",isOn:$model.privacy)
            .accessibilityIdentifier("account.hide")
            .onChange(of:model.privacy) { _,_ in query = "" }
        #if os(iOS)
        if model.nameMemory.available && !searching {
            RememberNamesControl(model:model)
        }
        #endif
        if model.profiles.count > 5 {
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").foregroundStyle(Color.hubSecondary).accessibilityHidden(true)
                TextField(model.privacy ? "Find account number" : "Find a label",text:$query)
                    .textFieldStyle(.plain).autocorrectionDisabled()
                    .onChange(of:query) { _,text in if text.count > 80 { query = String(text.prefix(80)) } }
                    .accessibilityIdentifier("account.search").focused($searching)
                    .onSubmit { searching = false }
                if !query.isEmpty {
                    Button { query = "" } label:{
                        Image(systemName:"xmark.circle.fill").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Clear account search")
                }
                if searching {
                    Button { searching = false } label:{
                        Image(systemName:"keyboard.chevron.compact.down").frame(width:44,height:44).contentShape(Rectangle())
                    }.accessibilityLabel("Hide keyboard")
                }
            }.padding(.leading,12).frame(minHeight:46)
                .background(Color.hubCard,in:RoundedRectangle(cornerRadius:13))
            if visible.isEmpty {
                Text("No matching labels. Try a different search.")
                    .font(.subheadline).foregroundStyle(Color.hubSecondary)
                    .accessibilityIdentifier("account.noMatch")
            }
        }
        ForEach(visible) { profile in
            Button {
                model.changeAccount(profile.id)
                model.showsAccounts = false
            } label:{
                HStack {
                    Image(systemName:model.account == profile.id ? "checkmark.circle.fill" : "person.circle")
                        .foregroundStyle(Color.hubAccent)
                    Text(verbatim:model.title(profile.id)).font(.headline)
                    Spacer()
                    if model.account == profile.id { Text("Selected").font(.caption) }
                }.padding(14).frame(minHeight:48).background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("account." + String(model.profiles.firstIndex(of:profile) ?? 0))
                .accessibilityAddTraits(profile.id == model.account ? .isSelected : [])
        }
        if !model.nameMemory.available {
            Text(model.nameMemory.note).font(.footnote).foregroundStyle(Color.hubSecondary)
        }
    }
}

struct MobileDrafts:View {
    @Bindable var model:CompanionModel
    @ScreenState private var removing:DraftTicket?
    var body:some View {
        let owner = model.account
        return CompanionSheet(title:"Drafts") {
            Label(model.accountTitle,systemImage:"person.crop.circle").font(.headline).foregroundStyle(Color.hubAccent)
            #if os(iOS)
            if model.hasRequest {
                if !model.draftsHere.isEmpty || model.requestRows.count > 1 {
                    Text("Your requests").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hubSecondary).accessibilityAddTraits(.isHeader)
                }
                ForEach(model.requestRows) { row in
                    Button { model.resumeRequest(owner:owner,project:row.id) } label:{
                        HStack(spacing:12) {
                            Image(systemName:row.isQuick ? "square.and.pencil" : "folder").font(.title2)
                            VStack(alignment:.leading,spacing:4) {
                                Text(verbatim:row.isQuick ? "Continue request" : row.title)
                                    .font(.headline).fixedSize(horizontal:false,vertical:true)
                                Text(verbatim:row.intent.rawValue).font(.subheadline)
                                    .foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                            }.multilineTextAlignment(.leading)
                            Spacer(minLength:0)
                            Image(systemName:"chevron.forward").font(.footnote)
                        }.padding(15).frame(minHeight:52).contentShape(Rectangle())
                            .background(Color.hubCard,in:RoundedRectangle(cornerRadius:16))
                    }.buttonStyle(.plain).foregroundStyle(Color.hubAccent)
                        .accessibilityIdentifier(row.isQuick ? "drafts.request" : "drafts.project.\(row.number)")
                }
                Label("Only on this device. Quitting clears your drafts.",systemImage:"lock")
                    .font(.footnote).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                if !model.draftsHere.isEmpty {
                    Text("Practice replies").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.hubSecondary).accessibilityAddTraits(.isHeader)
                }
            }
            #endif
            if model.draftsHere.isEmpty && !model.hasRequest {
                ContentUnavailableView("No drafts here",systemImage:"square.and.pencil",
                    description:Text("Write a request or start a practice reply to continue it here."))
                    .accessibilityIdentifier("drafts.empty")
            } else if !model.draftsHere.isEmpty {
                if model.unfinishedCount > 1 {
                    Text("Most recently edited first").font(.subheadline).foregroundStyle(Color.hubSecondary)
                }
                QueuedDraftsPanel(model:model) { removing = $0 }
                Label("Drafts stay in this account until you quit the preview.",systemImage:"lock")
                    .font(.subheadline).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
            }
        }.alert("Discard the draft?",isPresented:Binding(get:{removing != nil},set:{ if !$0 { removing = nil } }),
                 presenting:removing) { ticket in
            Button("Discard",role:.destructive) { model.discardIfCurrent(ticket) }
            Button("Keep",role:.cancel) {}
        } message:{ ticket in
            if ticket.key.account == model.account, let row = model.draftsHere.first(where:{ $0.id == ticket.key.item }) {
                Text("This removes your reply for \(row.project) from \(model.accountTitle).")
            }
        }
    }
}

struct ChoiceSheet:View {
    @Bindable var model:CompanionModel
    let choice:ChoiceReview
    var body:some View {
        CompanionSheet(title:"Replace your draft?",closeTitle:"Back",shortReview:true) {
            if model.choiceReview == choice, let item = model.current, choice.key.account == model.account {
                Text(item.project + "  ·  " + model.accountTitle).font(.headline)
                Text("Your typed reply will be replaced by this quick reply.")
                    .font(.callout).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                Text(verbatim:choice.text).fixedSize(horizontal:false,vertical:true)
                    .padding(15).frame(maxWidth:.infinity,alignment:.leading).background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                Button { model.choiceReview = nil } label:{ Text("Keep my draft").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.keepDraft")
                Button("Use quick reply",role:.destructive) { model.acceptChoice(choice) }
                    .frame(minHeight:44).accessibilityIdentifier("reply.replace")
            }
        }
    }
}

struct MobileReview:View {
    @Bindable var model:CompanionModel
    let request:MobileReply
    var body:some View {
        CompanionSheet(title:"Review reply",closeTitle:"Back",shortReview:true) {
            if let item = model.current, model.review == request, request.key.account == model.account {
                Label(item.project + " · " + item.agent,systemImage:item.symbol).font(.headline).foregroundStyle(Color.hubAccent)
                Label(model.accountTitle + " · " + model.assignee(item).label,systemImage:"person.circle")
                    .foregroundStyle(Color.hubSecondary)
                Text(item.title).font(.callout.weight(.medium))
                Text("Your reply").font(.subheadline.bold()).foregroundStyle(Color.hubAccent)
                Text(verbatim:request.text).fixedSize(horizontal:false,vertical:true)
                    .padding(15).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Color.hubAccent.opacity(0.09),in:RoundedRectangle(cornerRadius:14))
                Label("This sample stays here. Nothing is sent and nothing changes on your Mac.",systemImage:"lock.shield")
                    .font(.callout).foregroundStyle(Color.hubSecondary)
                Button { _ = model.confirm(request) } label:{ Text("Save sample reply").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.save")
                Button { model.review = nil } label:{ Text("Keep editing").frame(maxWidth:.infinity,minHeight:44) }
                    .buttonStyle(.plain).foregroundStyle(Color.hubAccent)
            }
        }
    }
}

struct AssignmentSheet:View {
    @Bindable var model:CompanionModel
    let ticket:AssignmentReview
    @Environment(\.dynamicTypeSize) private var size
    var body:some View {
        CompanionSheet(title:"Review handoff",closeTitle:"Back",shortReview:true) {
            if model.assignment == ticket, let item = model.current, ticket.key.account == model.account {
                Text(item.project).font(.title2.bold())
                Text(item.title).font(.headline)
                Label(model.accountTitle,systemImage:"person.crop.circle").foregroundStyle(Color.hubSecondary)
                let stacked = size >= .xxLarge
                let layout = stacked ? AnyLayout(VStackLayout(spacing:8)) : AnyLayout(HStackLayout(spacing:16))
                layout {
                    Label(ticket.from.rawValue,systemImage:"person.crop.circle").foregroundStyle(Color.hubSecondary)
                    Image(systemName:stacked ? "arrow.down" : "arrow.forward").foregroundStyle(Color.hubAccent)
                    Label(ticket.to.rawValue,systemImage:"person.crop.circle.fill").bold().foregroundStyle(Color.hubAccent)
                }.font(.title3).padding(16).frame(maxWidth:.infinity)
                    .background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel("Change owner from \(ticket.from.rawValue) to \(ticket.to.rawValue)")
                Text("Only the sample owner changes. Your draft stays with you. Nobody receives a message or new permissions.")
                    .font(.callout).foregroundStyle(Color.hubSecondary)
                Button { model.acceptAssignment(ticket) } label:{ Text("Assign in preview").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.commitTeam")
                Button { model.assignment = nil } label:{ Text("Cancel").frame(maxWidth:.infinity,minHeight:44) }
                    .buttonStyle(.plain).foregroundStyle(Color.hubAccent)
            }
        }
    }
}

struct MobileSetup:View {
    @Bindable var model:CompanionModel
    var body:some View {
        CompanionSheet(title:"Connect your Mac") {
            Label("Setup checklist · \(model.setupSteps.count) of 3",systemImage:"laptopcomputer").font(.headline)
            ProgressView(value:Double(model.setupSteps.count),total:3)
            Text("Tick the steps you’ve tried in ChatGPT. This preview can’t check or pair a device.").fixedSize(horizontal:false,vertical:true)
            step(1,"On the Mac","Open ChatGPT settings, choose Connections and set up Control this Mac.")
            step(2,"On the phone or iPad","Use the same ChatGPT account and workspace. Follow the private pairing steps in Codex or Remote, if available.")
            step(3,"Before leaving","Test over mobile data. Keep the Mac online, powered and awake. This demo can’t wake it.")
            Divider()
            #if os(iOS)
            Label("Copy project names",systemImage:"qrcode.viewfinder").font(.headline)
            Text("In AgentHub on your Mac, choose File → Project names for iPhone or iPad. Select and review names, then choose Show QR code. Here, tap Add projects and Scan from Mac. You can also type or paste names. This code doesn’t pair devices.").font(.callout)
            Label("Without pairing",systemImage:"square.and.pencil").font(.headline)
            Text("Use Compose to write and review a request. Copy it, then paste it into the right ChatGPT project on this device.").font(.callout)
            #endif
            Label("Privacy",systemImage:"lock.shield").font(.headline)
            Text("Your device checks your identity. Switching apps hides the inbox. No credentials or project files are stored in this demo.").font(.callout)
            Text("This independent preview uses modified Remodex components under Apache 2.0. See Licenses in the app bundle.").font(.footnote).foregroundStyle(Color.hubSecondary)
        }
    }
    private func step(_ number:Int,_ title:String,_ text:String) -> some View {
        let marked = model.setupSteps.contains(number)
        return Button {
            if marked { model.setupSteps.remove(number) } else { model.setupSteps.insert(number) }
        } label:{
            HStack(alignment:.top,spacing:10) {
                Image(systemName:marked ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(Color.hubAccent).frame(width:32,height:32)
            VStack(alignment:.leading,spacing:4) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(Color.hubSecondary).fixedSize(horizontal:false,vertical:true)
                }
            }.frame(maxWidth:.infinity,minHeight:44,alignment:.leading).contentShape(Rectangle())
        }.buttonStyle(.plain).multilineTextAlignment(.leading).accessibilityIdentifier("setup." + String(number)).accessibilityValue(marked ? "Marked by you" : "Not marked")
    }
}
