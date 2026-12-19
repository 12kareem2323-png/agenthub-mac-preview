import AppKit
import ChatLogin
import DemoModel
import SwiftUI

struct AccountButton:View {
    @Bindable var studio:Studio
    let slim:Bool
    var body:some View {
        let launch = studio.launch
        let count = launch.accounts.book.items.count
        let activeName = launch.accounts.book.items.first { $0.id == launch.currentProfile }?.name
        let caption = launch.currentProfile == nil ? "ChatGPT accounts" : (launch.accounts.hidden ? launch.currentCaption : activeName ?? launch.currentCaption)
        Button { studio.sheet = .accounts } label:{
            HStack(spacing:9) {
                Image(systemName:count == 0 ? "person.crop.circle.badge.plus" : "person.2")
                    .font(.system(size:15,weight:.medium)).frame(width:31,height:31)
                    .foregroundStyle(Color.sea).background(Color.picked,in:Circle())
                if !slim {
                    VStack(alignment:.leading,spacing:3) {
                        Text(verbatim:caption).font(.system(size:13,weight:.semibold)).lineLimit(1)
                        Text(count == 0 ? "Add an account" : count == 1 ? "Manage account" : "\(count) accounts")
                            .font(.system(size:11.7)).foregroundStyle(Color.sub)
                    }
                    Spacer(minLength:0)
                    Image(systemName:"chevron.up.chevron.down").foregroundStyle(Color.sub).font(.system(size:10,weight:.medium))
                }
            }.padding(.horizontal,slim ? 0 : 14).frame(maxWidth:.infinity,minHeight:54)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("ChatGPT accounts").accessibilityValue(caption).help("ChatGPT accounts (⌘,)")
    }
}

struct AccountPanel:View {
    @Bindable var studio:Studio
    private var launch:Launchpad { studio.launch }
    private var accounts:WorkspaceAccounts { launch.accounts }
    private var context:ProjectLink? { launch.usingExamples || studio.area != .projects ? nil : launch.selected }
    private var scope:ProjectLink? { input.perProject ? context : nil }
    private var selected:UUID? { accounts.book.active(scope) }
    private var sharesChoice:Bool {
        guard let project = scope else { return false }
        return launch.entries.contains { $0.id != project.id && $0.sharesAccountRoute(with:project) }
    }
    @Bindable var input:EditingSession
    @ViewState private var expanded = false
    @ViewState private var review:ProfileChangeSet?
    @ViewState private var signOut:UUID?
    @ViewState private var describing = ""
    @ViewState private var closeOnSave = false
    @FocusState private var firstField:Bool

    var body:some View {
        @Bindable var accounts = accounts
        VStack(alignment:.leading,spacing:14) {
            HStack(spacing:12) {
                Glyph(name:"person.2.fill",tone:"jade",side:39)
                VStack(alignment:.leading,spacing:3) {
                    Text("ChatGPT accounts").font(.system(size:21,weight:.bold))
                    Text("Choose a workspace for each project. Drafts stay separate.").font(.system(size:12.5)).foregroundStyle(Color.sub)
                }
                Spacer()
                if !input.adding && review == nil && signOut == nil {
                    Button { accounts.conceal(); accounts.hidden.toggle() } label:{
                        Image(systemName:accounts.hidden ? "eye.slash.fill" : "eye").frame(width:32,height:30)
                    }.accessibilityLabel(accounts.hidden ? "Show account labels" : "Hide account labels")
                        .help(accounts.hidden ? "Show account labels" : "Hide account labels")
                }
            }
            if let current = accounts.browserProfile {
                Spacer()
                VStack(spacing:15) {
                    ProgressView().controlSize(.large)
                    Text("Finish in your browser").font(.title3.bold())
                    Text("Choose the account for \(accounts.name(current)) and check the workspace.\nAgentHub will check the response when you return.")
                        .multilineTextAlignment(.center).foregroundStyle(Color.sub)
                    ActionButton(title:"Cancel sign-in") { accounts.cancel() }.keyboardShortcut(.cancelAction)
                }.frame(maxWidth:.infinity)
                Spacer()
            } else {
                if let review { reviewPane(review) }
                else if let id = signOut { signOutPane(id) }
                else if input.adding { entry }
                else { overview }
                if let issue = accounts.problem {
                    Text(issue).foregroundStyle(Color.warn).font(.system(size:12.5,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                } else if let message = accounts.message {
                    Text(message).foregroundStyle(Color.sea).font(.system(size:12.5,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                }
                Hairline()
                footer.disabled(accounts.working)
            }
        }
        .padding(22).frame(width:610,height:min(540,(NSScreen.main?.visibleFrame.height ?? 800)-86))
        .background(Color.canvas).interactiveDismissDisabled(accounts.working)
        .task { await accounts.inspect() }
        .onDisappear { accounts.conceal() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) { _ in accounts.conceal() }
        .alert("Your ChatGPT plan is connected",isPresented:Binding(get:{ accounts.notice != nil },set:{ _ in }),presenting:accounts.notice) { id in
            Button("Manage usage") {
                guard accounts.notice == id else { return }
                accounts.endNotice(id)
                NSWorkspace.shared.open(LoginService.usage)
            }
            Button("Got it") { accounts.endNotice(id) }
        } message: { id in
            Text("Eligible AI requests for \(accounts.name(id)) can use plan allowance or credits. Signing in doesn’t send a draft or share project files.")
        }
    }

    @ViewBuilder private var overview:some View {
        if let context, !accounts.book.items.isEmpty {
            HStack(spacing:12) {
                Picker("Use account for",selection:$input.perProject) {
                    Text("This project").tag(true)
                    Text("Default").tag(false)
                }.pickerStyle(.segmented).labelsHidden().frame(width:211)
                Text(verbatim:input.perProject ? context.label : "Projects with no saved choice")
                    .font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.sub).lineLimit(1)
                Spacer(minLength:0)
            }
        }
        ScrollView {
            VStack(alignment:.leading,spacing:11) {
                if let project = scope, accounts.book.hasRoutingConflict(for:project) {
                    Label("This shortcut has conflicting saved choices. Select an account or use the default to resolve them.",systemImage:"exclamationmark.triangle")
                        .font(.callout).foregroundStyle(Color.warn).fixedSize(horizontal:false,vertical:true)
                }
                if sharesChoice {
                    Label("Shortcuts to this same location share one account choice. Drafts stay separate.",systemImage:"link")
                        .font(.callout).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                }
                if accounts.book.items.isEmpty {
                    Card {
                        VStack(alignment:.leading,spacing:14) {
                            Text("Which account is for work?").font(.system(size:19,weight:.semibold))
                            Text("Give your accounts short names like Personal and Study. You can use labels offline, or sign in to each one with OpenAI in your browser.")
                                .font(.system(size:14)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                            HStack {
                                ActionButton(title:"Add an account",icon:"plus",primary:true) { start() }
                                ActionButton(title:"Paste a list",icon:"list.bullet.clipboard") { start(list:true) }
                            }.disabled(accounts.locked || accounts.working)
                        }.padding(20)
                    }
                } else {
                    let plan = AccountMenuLayoutPlanner.plan(accounts:accounts.book.items,selected:selected,expanded:expanded)
                    ForEach(Array(plan.enumerated()),id:\.offset) { _,row in
                        switch row {
                        case .card(let id),.compact(let id):
                            if let account = accounts.book.items.first(where:{$0.id == id}) {
                                accountRow(account,compact:row == .compact(id))
                            }
                        case .collapsed(let count):
                            Button("Show \(count) more") { expanded = true }.padding(5)
                        case .collapse:
                            Button("Show fewer accounts") { expanded = false }.padding(5)
                        }
                    }
                    if let project = scope, accounts.book.hasAccountRule(for:project) {
                        Button("Use default for this project") { propose(.inherit(project),"Use the default whenever you open \(project.label).",close:true) }
                    }
                    if selected != nil {
                        Button(scope == nil ? "Clear the default" : "Use this project without an account") {
                            propose(.select(nil,scope),"Keep the account saved and return to the unassigned draft.",close:true)
                        }
                    }
                }
                VStack(alignment:.leading,spacing:8) {
                    Label("How sign-in works",systemImage:"lock.shield").font(.system(size:13,weight:.semibold))
                    Text("OpenAI asks for identity and eligible ChatGPT plan access. AgentHub stores its credentials in Mac Keychain. Workspaces are named by you. Your desktop ChatGPT login stays separate.")
                    Text("Never paste passwords, login files or API keys. Local labels and their undo history stay on this Mac.")
                }.font(.system(size:12.5)).foregroundStyle(Color.sub).lineSpacing(2)
                    .fixedSize(horizontal:false,vertical:true).padding(.horizontal,5).padding(.vertical,6)
            }.padding(1)
        }.disabled(accounts.working || accounts.locked)
    }

    private func accountRow(_ account:AccountLabel,compact:Bool) -> some View {
        let id = account.id
        let chosen = id == selected
        let state = accounts.status[id] ?? .local
        let label = accounts.name(id)
        let canReveal:Bool = { if case .connected = state { return true }; return false }()
        let canConnect = !state.hasSession || state == .renew || state == .connected(plan:false,showNotice:false)
        return VStack(alignment:.leading,spacing:9) {
            HStack(spacing:10) {
                Image(systemName:chosen ? "checkmark.circle.fill" : "person.crop.circle")
                    .font(.system(size:22)).foregroundStyle(chosen ? Color.sea : Color.sub)
                    .accessibilityHidden(true)
                VStack(alignment:.leading,spacing:4) {
                    HStack(spacing:7) {
                        Text(verbatim:label).lineLimit(1).font(.system(size:14,weight:.semibold))
                        if chosen { Text("Selected").foregroundStyle(Color.sea).font(.caption.weight(.medium)) }
                    }
                    Text(verbatim:accounts.revealed?.0 == id ? (accounts.revealed?.1 ?? "") : state.summary)
                        .foregroundStyle(Color.sub).font(.system(size:12)).lineLimit(1)
                }.accessibilityElement(children:.combine)
                Spacer(minLength:0)
                if !chosen {
                    ActionButton(title:scope == nil ? "Set default" : "Use here",compact:true) {
                        let target = scope?.label ?? "projects without a saved account"
                        propose(.select(id,scope),"Use \(label) for \(target). Each account keeps its own draft.",close:true)
                    }.accessibilityLabel("Use \(label)")
                }
                Menu {
                    if canConnect { Button("Continue with ChatGPT") { accounts.connect(id) } }
                    if state.hasSession {
                        Button("Check signed-in email for 10 seconds") { accounts.reveal(id) }.disabled(accounts.hidden || !canReveal)
                        Button("Sign out…") { clearFeedback(); signOut = id }
                    }
                    Divider()
                    Button("Rename label…") { start(account) }.disabled(accounts.hidden)
                    Button("Move to top") { propose(.top(id),"Move \(label) to the top of the account list.") }
                        .disabled(accounts.book.items.first == account)
                    Button("Remove label…",role:.destructive) {
                        propose(.remove(id),"Remove \(label) from all projects and clear its open drafts. The label stays in local undo history.")
                    }.disabled(state.hasSession)
                } label:{ Image(systemName:"ellipsis.circle").font(.system(size:18)) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().frame(width:30,height:28)
                    .accessibilityLabel("Options for " + label)
            }
            if !compact || chosen {
                HStack(spacing:10) {
                    if state == .renew {
                        ActionButton(title:"Renew",compact:true) { accounts.renew(id) }
                    }
                    if canConnect {
                        Button { accounts.connect(id) } label:{
                            Text("Continue with ChatGPT").font(.system(size:13,weight:.semibold))
                                .padding(.horizontal,15).frame(height:33).background(Color.ink,in:Capsule())
                                .foregroundStyle(Color.surface)
                        }.buttonStyle(.plain).help("Opens OpenAI sign-in in your browser")
                    } else if state == .locked {
                        Button("Retry Keychain") { Task { await accounts.inspect() } }
                    } else {
                        Button("Manage usage") { NSWorkspace.shared.open(LoginService.usage) }
                        Button("Sign out…") { clearFeedback(); signOut = id }
                    }
                }.padding(.leading,32)
            }
        }
        .padding(13).background(chosen ? Color.pickedSoft : Color.surface,in:RoundedRectangle(cornerRadius:13))
        .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(chosen ? Color.selectedLine : Color.stroke))
    }

    private var entry:some View {
        VStack(alignment:.leading,spacing:12) {
            Text(input.edit != nil ? "Rename this label" : input.bulk ? "Add several accounts" : "Add a ChatGPT account")
                .font(.system(size:17,weight:.semibold))
            if input.bulk {
                Text("Use one name per line. To add a workspace, separate it with |, for example School | Engineering.")
                    .font(.system(size:13)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
                TextEditor(text:Binding(get:{ input.name },set:{ input.setLabel($0,field:.list) })).font(.body).focused($firstField).scrollContentBackground(.hidden)
                    .padding(10).background(Color.surface,in:RoundedRectangle(cornerRadius:9)).frame(minHeight:80,maxHeight:148)
                    .autocorrectionDisabled().accessibilityLabel("Account names, one per line")
            } else {
                Text("Nickname").font(.headline)
                TextField("Personal, Study or Work",text:Binding(get:{ input.name },set:{ input.setLabel($0,field:.nickname) })).focused($firstField).textFieldStyle(.roundedBorder)
                    .controlSize(.large).accessibilityLabel("Account nickname")
                Text("Workspace label (optional)").font(.headline)
                TextField("For example, Design team",text:$input.workspace).textFieldStyle(.roundedBorder)
                    .controlSize(.large).accessibilityLabel("Workspace label")
            }
            Text("Only names belong here. Use the OpenAI page to sign in after saving. Each login needs its own approval.")
                .font(.system(size:12.6)).foregroundStyle(Color.sub).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
            if input.rejectedLabel {
                HStack {
                    Text("That paste was too large. Your previous text is still here.")
                        .font(.callout).foregroundStyle(Color.warn).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button("Keep previous text") { input.keepLabel() }
                }
            }
            if input.edit == nil {
                Button(input.bulk ? "Enter a single account" : "Paste several names") {
                    clearFeedback()
                    input.bulk.toggle()
                    firstField = true
                }
            }
            Spacer(minLength:0)
        }
        .id(input.fieldVersion)
        .onAppear { firstField = true }
    }

    private func reviewPane(_ plan:ProfileChangeSet) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Check your change").font(.title3.bold())
            Text(verbatim:describing).fixedSize(horizontal:false,vertical:true)
            ScrollView {
                VStack(alignment:.leading,spacing:8) {
                    reviewLine("Before",book:plan.before.book)
                    reviewLine("After",book:plan.after)
                }
            }
            Text("This saves your choice locally. It won’t send a message or switch accounts in the ChatGPT desktop app.")
                .font(.system(size:12.5)).lineSpacing(2).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func reviewLine(_ title:String,book:ProfileBook) -> some View {
        let labels = CodexAccountSwitcherLabeling.labels(for:book.items,hidePersonalInfo:accounts.hidden)
        let names = book.items.compactMap { labels[$0.id] }.joined(separator:", ")
        let active = book.active(scope).flatMap { labels[$0] } ?? "No account"
        return VStack(alignment:.leading,spacing:6) {
            MiniTitle(title)
            Text(verbatim:names.isEmpty ? "Empty list" : names).font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
            Text("Selected · " + active).font(.system(size:12)).foregroundStyle(Color.sub)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(12).background(Color.surface,in:RoundedRectangle(cornerRadius:10))
    }
    private func signOutPane(_ id:UUID) -> some View {
        VStack(alignment:.leading,spacing:15) {
            Text("Sign out of \(accounts.name(id))?").font(.title3.bold())
            Text("AgentHub will ask OpenAI to end this session, clear its tokens from Keychain and discard this account’s temporary drafts. Your label remains available. Other logins stay connected.")
                .font(.body).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            Spacer()
        }
    }
    @ViewBuilder private var footer:some View {
        HStack(spacing:10) {
            if let plan = review {
                ActionButton(title:"Back") { review = nil; clearFeedback() }.keyboardShortcut(.cancelAction)
                Spacer()
                ActionButton(title:plan.undo ? "Restore list" : "Save on this Mac",primary:true) {
                    Task {
                        if await accounts.apply(plan,launch:launch) {
                            review = nil; input.finishLabel()
                            if closeOnSave {
                                studio.sheet = nil
                                studio.announce("Account choice saved")
                            } else { expanded = true }
                        }
                    }
                }.keyboardShortcut(.defaultAction)
            } else if let id = signOut {
                ActionButton(title:"Cancel") { signOut = nil }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Sign out",role:.destructive) { signOut = nil; accounts.signOut(id,launch:launch) }
            } else if input.adding {
                ActionButton(title:"Cancel") { input.finishLabel(); clearFeedback() }.keyboardShortcut(.cancelAction)
                Spacer()
                ActionButton(title:"Review",icon:"arrow.right",primary:true) { submit() }.keyboardShortcut(.defaultAction).disabled(input.rejectedLabel)
            } else {
                if !accounts.book.items.isEmpty {
                    ActionButton(title:"Add account",icon:"plus") { start() }.disabled(accounts.locked)
                }
                if let old = accounts.snapshot.previous {
                    ActionButton(title:"Undo…",icon:"arrow.uturn.backward") {
                        clearFeedback()
                        closeOnSave = false
                        describing = "Restore the previous names and project choices. This won’t restore tokens or drafts."
                        do { review = try ProfileChangeSet(before:accounts.snapshot,after:old,undo:true) }
                        catch { accounts.problem = ProfileIssue.stale.localizedDescription }
                    }
                }
                Spacer()
                if accounts.working { ProgressView().controlSize(.small) }
                ActionButton(title:"Done",primary:true) { studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }
        }
    }
    private func clearFeedback() { accounts.problem = nil; accounts.message = nil; accounts.conceal() }
    private func start(_ original:AccountLabel? = nil,list:Bool = false) {
        clearFeedback()
        input.finishLabel()
        input.edit = original
        input.bulk = list
        input.name = original?.name ?? ""
        input.workspace = original?.workspace ?? ""
        input.adding = true
    }
    private func submit() {
        guard !input.rejectedLabel else { return }
        do {
            if let edit = input.edit {
                let row = try AccountLabel(id:edit.id,name:input.name,workspace:input.workspace)
                guard row != edit else { accounts.problem = "Change a name first."; return }
                propose(.rename(row),"Rename this label only. The linked ChatGPT account stays the same.")
            } else {
                let labels = try input.bulk ? AccountLabel.parse(input.name) : [AccountLabel(name:input.name,workspace:input.workspace)]
                propose(.add(labels),labels.count == 1 ? "Add one account label. You can connect it after saving." : "Add \(labels.count) labels. You can connect them separately.")
            }
        } catch { accounts.problem = (error as? ProfileIssue)?.localizedDescription ?? ProfileIssue.invalid.localizedDescription }
    }
    private func propose(_ action:ProfileEdit,_ text:String,close:Bool = false) {
        clearFeedback()
        closeOnSave = close
        switch action {
        case .select, .inherit: describing = sharesChoice ? text + " Shortcuts to this location share the same choice." : text
        default: describing = text
        }
        do { review = try ProfileChangeSet(before:accounts.snapshot,after:accounts.book.changing(action)) }
        catch { accounts.problem = (error as? ProfileIssue)?.localizedDescription ?? ProfileIssue.stale.localizedDescription }
    }
}
