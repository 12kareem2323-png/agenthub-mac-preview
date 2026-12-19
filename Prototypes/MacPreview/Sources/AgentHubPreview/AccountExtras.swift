import SwiftUI
import DemoModel
import ChatLogin

struct HandoffPanel:View {
    @Bindable var studio: Studio
    let ticket:DesktopRequest
    private var action:CodexTarget { ticket.target }
    private var item:ProjectLink { ticket.item }
    private var profile:UUID? { ticket.account }
    @ViewState private var checked = false
    private var needsCopy:Bool { ticket.copy }
    private var active:Bool { studio.canAccept(ticket) }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            SheetTitle(symbol:"person.crop.circle.badge.checkmark",title:"Check the desktop account",
                detail:"AgentHub can open a chat in Codex. The ChatGPT app chooses which account opens it.")
            Card {
                VStack(alignment:.leading,spacing:8) {
                    Text(verbatim:item.label).font(.title3.bold())
                    Label(studio.launch.accounts.name(profile),systemImage:"person.crop.circle").font(.body)
                    if case .existing = action {
                        Text("This shortcut opens an existing chat. Only continue if this account owns it.").foregroundStyle(Color.warn)
                    } else {
                        Text("Only the chosen folder and any built-in instructions go into the unsent draft.").foregroundStyle(Color.sub)
                    }
                }.padding(16)
            }
            if needsCopy {
                Text("Copy the request to this Mac’s clipboard, then paste it in Codex with ⌘V. Other apps may read your clipboard. Nothing is sent automatically.")
                    .font(.system(size:12.8)).foregroundStyle(Color.sub).fixedSize(horizontal:false,vertical:true)
            }
            if !active {
                Label("The project, draft or account changed. Review the current request again.",systemImage:"exclamationmark.triangle")
                    .font(.callout).foregroundStyle(Color.warn).fixedSize(horizontal:false,vertical:true)
            }
            Toggle("I checked the account and workspace in ChatGPT.",isOn:$checked).disabled(!active)
            HStack {
                ActionButton(title:"Accounts…") { studio.present(.accounts) }
                Spacer()
                ActionButton(title:"Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title:needsCopy ? "Copy & open" : "Open Codex",icon:"arrow.up.right",primary:true) {
                    if checked { studio.acceptHandoff(ticket) }
                }.disabled(!checked || !active)
            }
        }.padding(24).frame(width:520).background(Color.canvas)
    }
}

struct CreditsPanel:View {
    @Bindable var studio:Studio
    @ViewState private var chosen = "Credits"
    private let projects = ["Credits","CodMate","CodexBar","Turnrail","AgentHub","Remodex","llama.cpp"]
    private var content:String {
        guard projects.contains(chosen),let url = Bundle.main.resourceURL?.appending(path:"Licenses") else { return "" }
        let files = chosen == "Credits" ? ["CREDITS.md"] : [chosen+"/NOTICE",chosen+"/LICENSE",chosen+"/THIRD-PARTY-NOTICES.md",chosen+"/CPU-NOTICES"]
        return files.compactMap { try? String(contentsOf:url.appending(path:$0),encoding:.utf8) }.joined(separator:"\n\n")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Open-source credits").font(.title2.bold())
            Picker("Source",selection:$chosen) {
                ForEach(projects,id:\.self) { Text($0).tag($0) }
            }.labelsHidden().pickerStyle(.segmented)
            ScrollView {
                Text(verbatim:content).font(.system(size:12.5)).lineSpacing(2).textSelection(.enabled)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(15)
            }.id(chosen).background(Color.surface,in:RoundedRectangle(cornerRadius:12))
            HStack {
                Spacer()
                ActionButton(title:"Done",primary:true){ studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }
        }.frame(width:594,height:429).padding(22).background(Color.canvas)
    }
}
