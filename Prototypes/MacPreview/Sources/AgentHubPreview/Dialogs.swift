import SwiftUI
import DemoModel

struct EditSheet: View {
    @Bindable var studio: Studio
    let server: Server
    @ViewState private var endpoint: String
    @ViewState private var arguments: String
    @ViewState private var problem: String?

    init(studio: Studio, server: Server) {
        self.studio = studio
        self.server = server
        _endpoint = ViewState(initialValue: server.endpoint)
        _arguments = ViewState(initialValue: server.args.joined(separator: "\n"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            SheetTitle(symbol: "slider.horizontal.3", title: "Edit \(server.name)",
                       detail: "\(server.agent.name) · Example values only. Keep keys and passwords out of the preview.")
            VStack(alignment: .leading, spacing: 7) {
                MiniTitle(server.remote ? "URL" : "Command")
                TextField(server.remote ? "https://example.com/mcp" : "Program name", text: $endpoint)
                    .textFieldStyle(.plain).autocorrectionDisabled()
                    .font(.system(size: 13.2,design: .monospaced))
                    .padding(.horizontal, 12).frame(height: 37)
                    .background(Color.surface,in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.stroke))
                    .accessibilityLabel(server.remote ? "URL" : "Command")
            }
            if !server.remote {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        MiniTitle("Arguments")
                        Spacer()
                        Text("One per line").font(.system(size: 11.5)).foregroundStyle(Color.sub)
                    }
                    Card {
                        NativeEditor(text: $arguments, hint: "Arguments, one per line",highlights: false,onIssue: { problem = $0 })
                            .frame(height: 104).padding(2)
                    }
                }
            }
            if let problem {
                Notice(title: "Check your changes",text: problem,symbol: "exclamationmark.triangle",warning: true)
            } else {
                Text(server.remote ? "Use an HTTP or HTTPS example without credentials, fragments or query strings." :
                        "The preview can flag risky patterns. It never starts a process.")
                .font(.system(size: 12.4)).foregroundStyle(Color.sub)
                .fixedSize(horizontal: false,vertical: true)
            }
            HStack(spacing: 9) {
                Spacer()
                ActionButton(title: "Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title: "Review changes",icon: "arrow.right",primary: true) {
                    do {
                        let args = arguments.split(whereSeparator: \.isNewline).map(String.init)
                        let plan = try studio.lab.propose(.edit(server.id,endpoint,args))
                        studio.present(.review(plan))
                    } catch { problem = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .onChange(of: endpoint) { problem = nil }
        .onChange(of: arguments) { problem = nil }
        .padding(23).frame(width: 534).background(Color.canvas)
    }
}

struct SourceSheet: View {
    @Bindable var studio: Studio
    let server: Server
    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            SheetTitle(symbol: "curlybraces", title: "Sample source",
                       detail: "\(server.agent.name) · One definition from the built-in examples. Environment values are omitted.")
            ScrollView {
                VStack(alignment: .leading,spacing: 13) {
                    snippet(server.agent.config,server.configExcerpt)
                    if let other = server.agent.stateFile { snippet(other,server.stateExcerpt) }
                }
            }
            HStack {
                Spacer()
                ActionButton(title: "Done",primary: true) { studio.sheet = nil }.keyboardShortcut(.defaultAction)
            }
        }.onExitCommand { studio.sheet = nil }
            .padding(23).frame(width: 562, height: 435).background(Color.canvas)
    }
    private func snippet(_ title: String, _ value: String) -> some View {
        Card {
            Text(verbatim: title).font(.system(size: 12.5,weight: .semibold))
                .textSelection(.enabled).padding(14)
            Hairline()
            Text(verbatim: value).font(.system(size: 12.5, design: .monospaced))
                .lineSpacing(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(14)
        }
    }
}

struct ResetSheet: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 21) {
            SheetTitle(symbol: "arrow.counterclockwise", title: "Reset the sample workspace?",
                       detail: "This will clear comparison text, restore the builder defaults and forget drafts and changes in both sample profiles.")
            HStack {
                Spacer()
                ActionButton(title: "Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title: "Reset samples",primary: true) { studio.reset() }
            }
        }.padding(25).frame(width: 424).background(Color.canvas)
    }
}

struct AboutSheet: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Mark(side: 48)
                SectionHeader(title: "AgentHub Preview", detail: "Version \(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "Preview") · Karim Eldamaty")
            }
            Card {
                row("folder", "Local shortcuts", "Project shortcuts, account labels and their undo history stay in this Mac’s sandbox. Credentials go in Keychain.")
                Hairline()
                row("iphone", "Remote access", "AgentHub contacts OpenAI for sign-in and account access. ChatGPT handles live remote work. The team inbox and cloud examples use sample data.")
                Hairline()
                row("clock.arrow.circlepath", "Local tools", "Drafts clear and the timer stops when you quit. Other apps on this Mac may read copied text. Keep keys, passwords and recovery phrases out of the app.")
            }
            HStack {
                ActionButton(title: "Credits") { studio.present(.credits) }
                ActionButton(title: "Reset samples…") { studio.present(.reset) }
                Spacer()
                ActionButton(title: "Done",primary: true) { studio.sheet = nil }.keyboardShortcut(.defaultAction)
            }
        }.onExitCommand { studio.sheet = nil }
            .padding(23).frame(width: 515).background(Color.canvas)
    }
    private func row(_ icon: String,_ title: String,_ note: String) -> some View {
        HStack(alignment:.top,spacing: 10) {
            Image(systemName: icon).foregroundStyle(Color.sea).font(.system(size: 16))
                .frame(width: 23)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13.3, weight: .semibold))
                Text(note).font(.system(size: 12.6)).lineSpacing(2).foregroundStyle(Color.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(14)
    }
}
