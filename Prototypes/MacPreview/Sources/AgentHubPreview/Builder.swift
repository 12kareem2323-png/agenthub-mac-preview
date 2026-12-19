import SwiftUI
import DemoModel

struct BuilderScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat
    @ViewState private var raw = false
    @ViewState private var copied: StarterSelection?

    var body: some View {
        HStack(spacing: 0) {
            options
            Hairline(vertical: true)
            GeometryReader { frame in
                let compact = frame.size.width < 595 || frame.size.height < 620
                let current = studio.starter
                let file = studio.project.documents.first { $0.id == (current.target == "antigravity" ? "codex" : current.target) }
                let output = (try? current.text()) ?? ""
                VStack(alignment: .leading, spacing: compact ? 14 : 20) {
                    SectionHeader(title: "Create project instructions",
                                  detail: "Choose a task and an agent. Adjust the rules, then copy them into your project or chat.")
                    targets
                    Card {
                        HStack(spacing: 9) {
                            Image(systemName: "doc.text").font(.system(size: 14)).foregroundStyle(Color.sea)
                            Text(file?.path ?? "Chat instructions").font(.system(size: 13,weight: .semibold,design: .monospaced))
                                .lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 0)
                            Picker("Preview style",selection: $raw) {
                                Text("Preview").tag(false)
                                Text("Text").tag(true)
                            }.pickerStyle(.segmented).labelsHidden().frame(width: 133)
                        }.padding(.horizontal, 17).frame(height: 48)
                        Hairline()
                        ScrollView {
                            if raw {
                                Text(verbatim: output).font(.system(size: 13.5, design: .monospaced))
                                    .lineSpacing(4).textSelection(.enabled).fixedSize(horizontal: false,vertical: true)
                                    .frame(maxWidth: .infinity,alignment: .leading).padding(20)
                            } else {
                                formatted(compact: compact)
                            }
                        }.id(current.task.rawValue + current.target + String(raw))
                        Hairline()
                        HStack(spacing: 8) {
                            Image(systemName: "checklist").font(.system(size: 13)).foregroundStyle(Color.sea)
                            Text("\(current.task.core.count + current.options.count) instructions")
                                .font(.system(size: 12)).foregroundStyle(Color.sub)
                            Spacer(minLength: 0)
                            if !compact {
                                ActionButton(title: "Compare", icon: "arrow.left.arrow.right") {
                                    studio.compareStarter()
                                }.help("Compare this text with your existing rules")
                            } else {
                                TinyButton(icon: "arrow.left.arrow.right", label: "Compare with your existing rules") {
                                    studio.compareStarter()
                                }
                            }
                            ActionButton(title: copied == current ? "Copied" : "Copy instructions",
                                         icon: copied == current ? "checkmark" : "doc.on.doc",primary: true,titleWidth: 132) {
                                studio.copyStarter(announceSuccess:false)
                                if studio.errorText == nil { copied = current }
                            }
                            .task(id: copied != nil) {
                                guard copied != nil else { return }
                                try? await Task.sleep(for: .seconds(2.0))
                                if !Task.isCancelled { copied = nil }
                            }
                            .disabled(output.isEmpty)
                            .help("Copy only this generated text to the Mac clipboard")
                            .accessibilityIdentifier("builder.copy")
                        }.padding(.horizontal, 16).frame(height: 60)
                    }
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb").font(.system(size: 14, weight: .medium)).foregroundStyle(Color.sea)
                        Text(helpText(file?.path ?? "the project file"))
                            .font(.system(size: 12.7)).foregroundStyle(Color.sub).lineSpacing(2)
                            .fixedSize(horizontal: false,vertical: true)
                    }.padding(.horizontal, 2)
                }
                .padding(compact ? 19 : 29).frame(maxWidth: 970)
                .onChange(of: current) { copied = nil }
            }
        }
    }

    private var options: some View {
        GeometryReader { frame in
            let small = frame.size.height < 640
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your task").font(.system(size: 21,weight: .bold)).tracking(-0.4)
                        .padding(.leading, 10).padding(.top, small ? 17 : 25).padding(.bottom, small ? 8 : 15)
                    ForEach(Starter.allCases) { task in
                        let selected = studio.starter.task == task
                        SelectRow(chosen: selected,action: { studio.starter.task = task }) {
                            HStack(spacing: 10) {
                                Glyph(name: task.symbol,tone: task.tone,side: small ? 31 : 36)
                                VStack(alignment:.leading,spacing: 4) {
                                    Text(task.title).font(.system(size: 13.6,weight: .semibold))
                                        .lineLimit(1).minimumScaleFactor(0.9)
                                    if !small || listWidth > 250 {
                                        Text(task.detail).font(.system(size: 11.9)).foregroundStyle(Color.sub)
                                            .lineLimit(2).fixedSize(horizontal: false,vertical: true)
                                    }
                                }
                                Spacer(minLength: 0)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.sea)
                                        .font(.system(size: 15))
                                }
                            }
                        }.accessibilityIdentifier("task." + task.rawValue)
                    }
                    Hairline().padding(.horizontal, 10).padding(.vertical, small ? 9 : 17)
                    MiniTitle("Include these rules").padding(.leading, 10).padding(.bottom, small ? 5 : 8)
                    ForEach(Guardrail.allCases) { option in
                        let chosen = studio.starter.options.contains(option)
                        Toggle(isOn: Binding(get: { studio.starter.options.contains(option) }, set: { on in
                            if on { studio.starter.options.insert(option) }
                            else { studio.starter.options.remove(option) }
                        })) {
                            Text(option.title)
                                .font(.system(size: 13.1,weight: chosen ? .medium : .regular))
                                .frame(maxWidth: .infinity,alignment: .leading).padding(.leading, 4)
                                .contentShape(Rectangle())
                        }.toggleStyle(.checkbox).help(option.body)
                            .frame(minHeight: small ? 26 : 32).padding(.horizontal, 11)
                            .accessibilityIdentifier("option." + option.rawValue)
                    }
                    if studio.starter.options != Guardrail.defaults {
                        Button("Restore default rules") { studio.starter.options = Guardrail.defaults }
                            .font(.system(size: 12.2, weight: .medium)).buttonStyle(.plain)
                            .foregroundStyle(Color.sea).padding(.leading, 11).padding(.top, 11)
                    }
                }.padding(.horizontal, 10).padding(.bottom, 14)
            }
        }.frame(width: listWidth).background(Color.surface)
    }

    private var targets: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(StarterSelection.targets, id: \.self) { target in agentButton(target) }
            }.fixedSize()
            HStack(spacing: 7) {
                ForEach(StarterSelection.targets.prefix(2), id: \.self) { target in agentButton(target) }
                let more = StarterSelection.targets.dropFirst(2)
                let picked = more.contains(studio.starter.target)
                Picker("More agents",selection: $studio.starter.target) {
                    if !picked { Text("More agents").tag(studio.starter.target) }
                    ForEach(more,id:\.self) { id in Text(studio.agent(id)).tag(id) }
                }
                .pickerStyle(.menu).labelsHidden().frame(width: 151)
                .controlSize(.large).accessibilityLabel("More agents")
            }.fixedSize()
            Picker("Agent",selection: $studio.starter.target) {
                ForEach(StarterSelection.targets,id:\.self) { id in Text(studio.agent(id)).tag(id) }
            }.frame(maxWidth: 285)
        }
    }

    private func agentButton(_ id: String) -> some View {
        let active = id == studio.starter.target
        return Button { studio.starter.target = id } label: {
            HStack(spacing: 5) {
                AgentDot(id: id, side: 15)
                Text(studio.agent(id)).font(.system(size: 12.3, weight: active ? .semibold : .medium))
            }.padding(.horizontal, 10).frame(height: 34)
                .foregroundStyle(active ? Color.sea : Color.ink)
                .background(active ? Color.pickedSoft : Color.surface, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? Color.selectedLine : Color.stroke))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier("target." + id)
    }

    private func formatted(compact: Bool) -> some View {
        let items = studio.starter.task.core + Guardrail.allCases.filter { studio.starter.options.contains($0) }.map(\.body)
        return VStack(alignment: .leading, spacing: compact ? 11 : 16) {
            Text("Project instructions").font(.system(size: compact ? 18 : 21,weight: .bold)).tracking(-0.3)
                .padding(.bottom, 2)
            ForEach(Array(items.enumerated()),id: \.element) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(format: "%02d", index + 1)).font(.system(size: 11.7, weight: .semibold,design: .monospaced))
                        .foregroundStyle(Color.sea).accessibilityHidden(true)
                    Text(line).font(.system(size: compact ? 13.5 : 14.4))
                        .lineSpacing(3).fixedSize(horizontal: false,vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }.padding(compact ? 17 : 24).textSelection(.enabled)
    }

    private func helpText(_ file: String) -> String {
        if studio.starter.target == "claude-desktop" { return "Paste into a new Claude chat before describing the task. Review the text first. There’s no automatic connection to Claude." }
        if studio.starter.target == "cursor" {
            return "The copied text includes Cursor’s rule header. Review the Text tab before combining it with an existing rule."
        }
        return "Paste into a chat, or use \(file) in your project folder. Already have rules? Compare them before you replace anything."
    }
}
