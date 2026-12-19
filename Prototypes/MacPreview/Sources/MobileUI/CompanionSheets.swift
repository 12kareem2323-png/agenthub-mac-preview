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
                Text(title).font(.title2.bold())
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
    @ScreenState private var issue = false
    var body:some View {
        CompanionSheet(title:"Accounts") {
            Label("Sample accounts",systemImage:"person.2").font(.headline).foregroundStyle(Color.hubAccent)
            Text("These names keep drafts separate. Sign in on your Mac to verify a real ChatGPT account.").font(.callout).foregroundStyle(Color.hubSecondary)
            Toggle("Hide names",isOn:$model.privacy)
            ForEach(model.profiles) { profile in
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
                }.buttonStyle(.plain).accessibilityIdentifier("account." + String(model.profiles.firstIndex(of:profile) ?? 0)).accessibilityAddTraits(profile.id == model.account ? .isSelected : [])
            }
            Divider()
            Text("Add account names").font(.headline)
            Text("One nickname per line. The first one will open now.").font(.callout).foregroundStyle(Color.hubSecondary)
            TextField("Design team\nEngineering",text:$value,axis:.vertical)
                .accessibilityLabel("Account nicknames, one per line").accessibilityIdentifier("account.names")
                .lineLimit(2...5).textFieldStyle(.plain).autocorrectionDisabled()
                .padding(13).background(Color.hubCard,in:RoundedRectangle(cornerRadius:12))
                .onChange(of:value) { _,new in issue = new.utf8.count > 3300
                    if issue { value = String(new.prefix(3301)) } }
            if issue { Text("Check for duplicates. Use up to 28 characters per name and 32 accounts in total. Leave out emails and keys.").font(.footnote) }
            Button("Add and use first · \(value.split(whereSeparator:\.isNewline).count)") {
                if model.addLabels(value) { model.showsAccounts = false } else { issue = true }
            }.buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("account.add").disabled(value.isEmpty)
            Text("Quitting the preview clears these names and drafts.").font(.footnote).foregroundStyle(Color.hubSecondary)
        }
    }
}

struct MobileDrafts:View {
    @Bindable var model:CompanionModel
    @ScreenState private var removing:DiscardTicket?
    var body:some View {
        CompanionSheet(title:"Drafts") {
            Text(verbatim:model.accountTitle).font(.headline)
            if model.draftsHere.isEmpty {
                Text("No unfinished replies. Choose a request and start typing.").foregroundStyle(Color.hubSecondary)
            } else {
                QueuedDraftsPanel(drafts:model.draftsHere,onRestore:{ id in
                    guard let row = model.draftsHere.first(where:{$0.id == id}) else { return }
                    model.select(row)
                    model.showsDrafts = false
                },onRemove:{ id in removing = model.draftsHere.first(where:{$0.id == id}).map { model.discardTicket($0) } })
            }
            Text("Quit the preview and these drafts will be cleared.").font(.footnote).foregroundStyle(Color.hubSecondary)
        }.alert("Discard the draft?",isPresented:Binding(get:{removing != nil},set:{ if !$0 { removing = nil } })) {
            Button("Discard",role:.destructive) { if let item = removing { _ = model.discardIfCurrent(item) } }
            Button("Keep",role:.cancel) {}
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
                Text(item.project + "  ·  " + item.agent).font(.headline)
                Label(model.accountTitle + "  ·  " + model.assignee(item).rawValue,systemImage:"person.circle").foregroundStyle(Color.hubSecondary)
                Text(item.title).font(.callout.weight(.medium))
                Text("Your reply").font(.subheadline.bold()).foregroundStyle(Color.hubAccent)
                Text(verbatim:request.text).fixedSize(horizontal:false,vertical:true)
                    .padding(15).frame(maxWidth:.infinity,alignment:.leading).background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                Label("This demo saves the reply here. It cannot run a command or change your Mac.",systemImage:"shield")
                    .font(.callout).foregroundStyle(Color.hubSecondary)
                Button { _ = model.confirm(request) } label:{ Text("Save sample reply").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.save")
                Button("Keep editing") { model.review = nil }.frame(minHeight:44)
            }
        }
    }
}

struct AssignmentSheet:View {
    @Bindable var model:CompanionModel
    let ticket:AssignmentReview
    var body:some View {
        CompanionSheet(title:"Review handoff",closeTitle:"Back",shortReview:true) {
            if model.assignment == ticket, let item = model.current, ticket.key.account == model.account {
                Text(item.project).font(.title2.bold())
                Text(item.title).font(.headline)
                Label(model.accountTitle,systemImage:"person.crop.circle").foregroundStyle(Color.hubSecondary)
                HStack(spacing:16) {
                    Text(ticket.from.rawValue); Image(systemName:"arrow.right")
                    Text(ticket.to.rawValue).bold()
                }.font(.title3).padding(17).frame(maxWidth:.infinity).background(Color.hubCard,in:RoundedRectangle(cornerRadius:15))
                Text("Only the example owner will change. Your draft stays private. No message or permission will be sent.").font(.callout).foregroundStyle(Color.hubSecondary)
                Button { model.acceptAssignment(ticket) } label:{ Text("Assign in preview").frame(maxWidth:.infinity) }
                    .buttonStyle(CompanionButtonStyle()).accessibilityIdentifier("reply.commitTeam")
                Button("Cancel") { model.assignment = nil }.frame(minHeight:44)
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
