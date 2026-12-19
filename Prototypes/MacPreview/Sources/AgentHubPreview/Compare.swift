import SwiftUI
import DemoModel

struct CompareScreen: View {
    @Bindable var studio: Studio
    private var full: Bool {
        !studio.textCheck.earlier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !studio.textCheck.later.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var body: some View {
        GeometryReader { size in
            let compact = size.size.width < 850 || size.size.height < 620
            VStack(alignment: .leading,spacing: compact ? 14 : 21) {
                HStack(spacing: 10) {
                    SectionHeader(title: "Compare instructions",detail: "See which lines changed before you combine two sets of rules.")
                    if studio.textCheck.empty {
                        ActionButton(title: "Try an example",icon: "wand.and.stars") {
                            studio.textCheck.earlier = (try? Starter.everyday.instructions(for: "codex", including: [.originals,.secrets])) ?? ""
                            studio.textCheck.later = (try? Starter.code.instructions(for: "codex", including: [.originals,.secrets,.plain])) ?? ""
                        }
                    } else {
                        ActionButton(title: "Clear both",icon: "xmark") { studio.sheet = .discard("compare") }
                    }
                }
                if let result = studio.comparison {
                    HStack(spacing: 10) {
                        let rows = result.lines
                        let plus = rows.filter { $0.kind == .plus }.count
                        let minus = rows.filter { $0.kind == .minus }.count
                        if plus == 0 && minus == 0 {
                            Label("Both versions match",systemImage: "checkmark.circle.fill").foregroundStyle(Color.sea)
                        } else {
                            Pill(title: "\(plus) added",symbol: "plus",foreground: .sea,background: .picked)
                            Pill(title: "\(minus) removed",symbol: "minus",foreground: .removed,background: .removedSoft)
                        }
                        Spacer()
                        ActionButton(title: "Back to text",icon: "arrow.left") { studio.comparison = nil }
                    }
                    ComparisonView(change: result)
                } else {
                    HStack(spacing: compact ? 12 : 20) {
                        input("Original",prompt: "Paste the rules you use now.",value: $studio.textCheck.earlier)
                        input("New version",prompt: "Paste the rules you want to check.",value: $studio.textCheck.later)
                    }
                    HStack(spacing: 12) {
                        ActionButton(title: "Swap sides",icon: "arrow.left.arrow.right") {
                            studio.textCheck.swapSides()
                            studio.inputWarning = nil
                        }.disabled(studio.textCheck.empty)
                        Spacer()
                        ActionButton(title: "Compare text",icon: "text.badge.checkmark",primary: true) {
                            do { studio.comparison = try studio.textCheck.review() }
                            catch { studio.inputWarning = error.localizedDescription }
                        }.disabled(!full).accessibilityIdentifier("compare.run")
                    }
                }
                if let warning = studio.inputWarning {
                    Notice(title:"Text not accepted",text: warning,symbol: "exclamationmark.triangle",warning: true)
                } else {
                    Notice(title: "Private to this session",
                           text: "Use plain text without private keys or passwords. The app compares it here and forgets it when you quit.",
                           symbol: "lock.shield")
                }
            }.padding(compact ? 20 : 29)
        }
    }
    private func input(_ title: String,prompt: String,value: Binding<String>) -> some View {
        Card {
            HStack {
                Text(title).font(.system(size: 14.2,weight: .semibold))
                Spacer()
                Text("\(value.wrappedValue.split(whereSeparator: \.isWhitespace).count) words")
                    .font(.system(size: 11.8)).foregroundStyle(Color.sub)
            }.padding(.horizontal, 16).frame(height: 48)
            Hairline()
            ZStack(alignment: .topLeading) {
                NativeEditor(text: value,hint: title,onIssue: { studio.inputWarning = $0 })
                    .frame(maxWidth: .infinity,maxHeight: .infinity).padding(2)
                if value.wrappedValue.isEmpty {
                    Text(prompt).foregroundStyle(Color.quiet).font(.system(size: 13.1))
                        .padding(19).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }
}

struct DiscardSheet: View {
    @Bindable var studio: Studio
    let token: String
    private var comparing: Bool { token == "compare" }
    private var incoming: Bool { token == "incoming" }
    var body: some View {
        VStack(alignment: .leading,spacing: 21) {
            SheetTitle(symbol: "arrow.counterclockwise",title: incoming ? "Replace the new version?" : comparing ? "Clear both versions?" : "Discard this draft?",
                       detail: incoming ? "Put the generated rules in the New version box. This replaces its current text and keeps the Original box." : comparing ? "This clears the two text boxes and their comparison from this session." :
                       "The editor will return to the last approved sample version.")
            HStack {
                Spacer()
                ActionButton(title: "Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                ActionButton(title: incoming ? "Use generated rules" : comparing ? "Clear both" : "Discard draft",primary: true) {
                    studio.inputWarning = nil
                    if incoming { studio.insertStarter() } else if comparing {
                        studio.textCheck = TextCheck()
                        studio.comparison = nil
                    } else { studio.drafts.removeValue(forKey: token) }
                    studio.sheet = nil
                }
            }
        }.padding(23).frame(width: 430).background(Color.canvas)
    }
}

struct ProfilesSheet: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment: .leading,spacing: 16) {
            SheetTitle(symbol:"person.2.fill",title:"Sample profiles",detail:"Switch between example projects without changing any accounts.")
            ForEach(Profile.allCases,id: \.self) { profile in
                let current = studio.lab.profile == profile
                SelectRow(chosen: current, action: {
                    if current { studio.sheet = nil }
                    else { studio.review(.profile(profile)) }
                }) {
                    HStack(spacing: 11) {
                        Glyph(name: profile.symbol,tone: profile == .work ? "ocean" : "violet")
                        Text(profile.label).font(.system(size: 14,weight: .semibold))
                        Spacer()
                        if current { Pill(title: "Current",symbol: "checkmark",foreground: .sea,background: .picked) }
                        else { Image(systemName:"chevron.right").foregroundStyle(Color.sub) }
                    }
                }
            }
            HStack {
                ActionButton(title:"Reset samples…") { studio.present(.reset) }
                Spacer()
                ActionButton(title:"Close") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width:440).background(Color.canvas)
    }
}

struct GuideSheet: View {
    @Bindable var studio: Studio
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            SheetTitle(symbol:"lightbulb.fill",title:"What would you like to do?",
                       detail:"Keep shortcuts here. Use Codex to work in a real project.")
            ScrollView {
            VStack(spacing: 3) {
                line(.projects, "Open a Mac project", "Add one shortcut with ⌘N or paste a list of folders with ⇧⌘N.")
                line(.remote, "Continue on another device", "Pair in ChatGPT and keep this Mac awake.")
                line(.builder, "Make instructions for an agent", "Choose a task, select rules and copy the result.")
                line(.compare, "Check two versions", "Paste two pieces of plain text to compare changes.")
                line(.servers, "See what an agent can use", "Try a sample tool switch. Review it, then undo it.")
                line(.phone, "Try the phone preview", "Answer an example question in a device mockup.")
            }
            }.frame(height:314)
            HStack {
                Text("⌘K Actions    ⌘F Search    ⌘J Last project").font(.system(size: 12.3)).foregroundStyle(Color.sub)
                Spacer()
                ActionButton(title:"Close") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width: 508).background(Color.canvas)
    }
    private func line(_ area: Area, _ title: String,_ detail: String) -> some View {
        SelectRow(chosen: false,action: { studio.sheet = nil; studio.navigate(area) }) {
            HStack(spacing: 13) {
                Glyph(name:area.icon,tone: area == .builder || area == .compare ? "jade" : "slate")
                VStack(alignment:.leading,spacing: 4) {
                    Text(title).font(.system(size: 13.8,weight: .semibold))
                    Text(detail).font(.system(size: 12.3)).foregroundStyle(Color.sub).fixedSize(horizontal: false,vertical:true)
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(Color.sub)
            }
        }
    }
}
