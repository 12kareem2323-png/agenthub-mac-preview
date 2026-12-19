import SwiftUI
import DemoModel

struct PaneList<Content: View, Footer: View>: View {
    let width: CGFloat
    let title: String
    var subtitle = ""
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 21, weight: .bold)).tracking(-0.4)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.system(size: 12.5)).foregroundStyle(Color.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.horizontal, 20).padding(.top, 25).padding(.bottom, 18)
            ScrollView {
                VStack(spacing: 4) { content }
                    .padding(.horizontal, 10).padding(.bottom, 14)
            }
            footer
        }
        .frame(width: width).background(Color.surface)
        Hairline(vertical: true)
    }
}

struct StatusLine: View {
    let title: String
    let symbol: String
    var body: some View {
        Hairline()
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 12))
            Text(title).font(.system(size: 11.7)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.sub).padding(.horizontal, 17).padding(.vertical, 15)
    }
}

struct ServersScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat
    private var current: Server? { studio.selectedResult }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("MCP servers").font(.system(size: 21, weight: .bold)).tracking(-0.4)
                    Text("\(studio.results.count)").font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.sub)
                    Spacer()
                    filter
                }.padding(.horizontal, 19).padding(.top, 24)
                Text("Tools your agents can use").font(.system(size: 12.3)).foregroundStyle(Color.sub)
                    .padding(.horizontal, 19).padding(.top, 4)
                SearchBox(text: $studio.query, prompt: "Search servers", tick: studio.focusTick)
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 15)
                if studio.focusAgent != nil || studio.filter != .all {
                    HStack(spacing: 6) {
                        Text(studio.focusAgent.map(studio.agent) ?? studio.filter.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.sea).lineLimit(1)
                        if studio.focusAgent != nil && studio.filter != .all {
                            Text(studio.filter.rawValue).font(.system(size: 11)).foregroundStyle(Color.sub)
                        }
                        Spacer()
                        Button("Clear") { studio.showAgent(nil) }.buttonStyle(.plain)
                            .font(.system(size: 12)).foregroundStyle(Color.sea)
                    }.padding(.horizontal, 19).padding(.bottom, 9)
                }
                if studio.results.isEmpty {
                    VStack(spacing: 12) {
                        Text("No matches").font(.system(size: 14, weight: .semibold))
                        ActionButton(title: "Clear filters", compact: true) { studio.showAgent(nil) }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 4) {
                                ForEach(studio.results) { row in
                                    serverRow(row).id(row.key)
                                }
                            }.padding(.horizontal, 10).padding(.vertical, 1)
                        }
                        .onChange(of: current?.key) { _, key in
                            if let key { proxy.scrollTo(key) }
                        }
                    }
                }
                StatusLine(title: "\(studio.project.enabledCount) of \(studio.project.servers.count) definitions enabled",
                           symbol: "square.stack")
            }.frame(width: listWidth).background(Color.surface)
            Hairline(vertical: true)
            if let current {
                ServerInspector(studio: studio, item: current).id(current.id)
            } else {
                EmptyPane(icon: "magnifyingglass", title: "Find a server",
                          detail: "Try a different server name or clear the agent and status filters.")
            }
        }
    }

    private var filter: some View {
        Menu {
            ForEach(FilterMode.allCases, id: \.self) { mode in
                Button {
                    studio.filter = mode
                } label: {
                    if studio.filter == mode { Label(mode.rawValue, systemImage: "checkmark") }
                    else { Text(mode.rawValue) }
                }
            }
        } label: {
            Image(systemName: studio.filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(studio.filter == .all ? Color.sub : Color.sea)
                .frame(width: 23, height: 24)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Filter servers")
        .accessibilityLabel("Filter servers, " + studio.filter.rawValue)
    }

    private func serverRow(_ row: Server) -> some View {
        let configs = studio.project.definitions(row.key)
        let chosen = row.key == current?.key
        let display = chosen ? (current ?? row) : row
        let count = configs.count
        let detail = count > 1 ? "\(display.agent.shortName) + \(count - 1)" : display.agent.shortName
        let status = display.enabled ? "On" : "Off"
        return SelectRow(chosen: chosen, action: { studio.serverID = display.id }) {
            HStack(spacing: 10) {
                Glyph(name: row.symbol, tone: row.tone, side: listWidth < 250 ? 31 : 36)
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.name).font(.system(size: 13.3, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.88)
                    HStack(spacing: 5) {
                        if !display.findings.isEmpty {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)).foregroundStyle(Color.warn)
                        }
                        Text(detail).lineLimit(1)
                    }
                    .font(.system(size: 11.8)).foregroundStyle(Color.sub)
                }
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Circle().fill(display.enabled ? Color.sea : Color.quiet.opacity(0.6)).frame(width: 6, height: 6)
                    Text(status).font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(display.enabled ? Color.sea : Color.sub)
                }.fixedSize()
            }
        }
        .accessibilityLabel("\(row.name), \(detail), \(status)" + (display.findings.isEmpty ? "" : ", needs review"))
        .accessibilityIdentifier("server." + row.key)
        .help(configs.map(\.agent.name).joined(separator: ", "))
    }
}

struct ServerInspector: View {
    @Bindable var studio: Studio
    let item: Server
    private var definitions: [Server] { studio.project.definitions(item.key) }
    private var token: String { studio.project.id + "/" + item.id }
    private var checked: Bool { studio.checked.contains(token) }

    var body: some View {
        GeometryReader { frame in
            let tight = frame.size.width < 580
            ScrollView {
                VStack(alignment: .leading, spacing: tight ? 19 : 25) {
                    heading(tight: tight)
                    agents
                    details
                    if !item.findings.isEmpty {
                        Notice(title: "Review this connection", text: item.findings.joined(separator: " "),
                               symbol: "exclamationmark.triangle.fill", warning: true)
                    }
                    verification
                }.padding(tight ? 20 : 30).frame(maxWidth: 930)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    private func heading(tight: Bool) -> some View {
        HStack(spacing: 14) {
            Glyph(name: item.symbol, tone: item.tone, side: tight ? 48 : 56)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 9) {
                    Text(item.name).font(.system(size: tight ? 21 : 25, weight: .bold))
                        .tracking(-0.6).lineLimit(1).minimumScaleFactor(0.84)
                    Pill(title: item.transport)
                }
                Text(item.summary).font(.system(size: 13.1)).foregroundStyle(Color.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if item.agent.canToggle {
                VStack(spacing: 5) {
                    Toggle("", isOn: Binding(get: { item.enabled }, set: { _ in studio.review(.toggle(item.id)) }))
                        .toggleStyle(.switch).labelsHidden().tint(Color.brand)
                        .accessibilityLabel("Enable \(item.name) in \(item.agent.name)")
                        .accessibilityIdentifier("server.enabled")
                        .help("Review a change to this sample definition")
                    Text(item.enabled ? "Enabled" : "Disabled")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(item.enabled ? Color.sea : Color.sub)
                }.frame(minWidth: 54)
            } else { Pill(title: "Read only", symbol: "lock") }
        }
    }

    private var agents: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                MiniTitle("Defined in")
                Spacer()
                if definitions.count > 1 {
                    Text("Each agent has its own settings").font(.system(size: 11.7)).foregroundStyle(Color.sub)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) { agentButtons }.fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 5) { agentButtons }
            }
        }
    }

    @ViewBuilder private var agentButtons: some View {
        ForEach(definitions) { definition in
            let chosen = definition.id == item.id
            Button {
                if !chosen { studio.openServer(definition) }
            } label: {
                HStack(spacing: 6) {
                    AgentDot(id: definition.agent.id, side: 16)
                    Text(definition.agent.shortName).font(.system(size: 12.6, weight: chosen ? .semibold : .medium))
                    if !definition.enabled {
                        Text("Off").font(.system(size: 10.5)).foregroundStyle(Color.sub)
                    }
                }
                .fixedSize().padding(.horizontal, 11).frame(height: 32)
                .background(chosen ? Color.pickedSoft : Color.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(chosen ? Color.selectedLine : Color.stroke))
            }
            .buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
            .help(definition.agent.config)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Configuration").font(.system(size: 16, weight: .semibold))
                Spacer()
                ActionButton(title: "View source", icon: "chevron.left.forwardslash.chevron.right", compact: true) {
                    studio.sheet = .config(item)
                }
                if item.agent.canToggle {
                    ActionButton(title: "Edit", icon: "pencil", primary: true, compact: true) {
                        studio.sheet = .edit(item)
                    }.disabled(!item.enabled).help(item.enabled ? "Edit sample definition" : "Enable this sample first")
                }
            }
            Card {
                ValueRow(name: item.remote ? "URL" : "Command", value: item.endpoint)
                if !item.remote {
                    Hairline().padding(.leading, 16)
                    ValueRow(name: "Arguments", value: item.args.isEmpty ? "None" : item.args.joined(separator: "  "))
                }
                Hairline().padding(.leading, 16)
                ValueRow(name: "Environment", value: item.keys.isEmpty ? "None" : item.keys.joined(separator: ", "),
                         trailing: item.keys.isEmpty ? nil : "Names only")
                Hairline().padding(.leading, 16)
                ValueRow(name: "Source file", value: item.agent.config)
                if let separate = item.agent.stateFile {
                    Hairline().padding(.leading, 16)
                    ValueRow(name: "State file", value: separate)
                }
                Hairline()
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "info.circle").font(.system(size: 12.5))
                    Text(item.agent.switchNote).font(.system(size: 12.3)).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }.foregroundStyle(Color.sub).padding(.horizontal, 16).padding(.vertical, 13)
                    .background(Color.insetField.opacity(0.50))
            }
        }
    }

    private var verification: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Checks").font(.system(size: 16, weight: .semibold))
            Card {
                HStack(spacing: 12) {
                    Image(systemName: checked ? (item.findings.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill") : "waveform.path.ecg")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(checked && !item.findings.isEmpty ? Color.warn : Color.sea)
                        .frame(width: 33, height: 33).background(Color.pickedSoft, in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(checked ? (item.findings.isEmpty ? "No common warning signs" : "Review the warning above") : "Check settings")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text(checked ? "Binary, environment and connection remain untested." : "Inspect the example without starting a server.")
                            .font(.system(size: 12.3)).foregroundStyle(Color.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    ActionButton(title: checked ? "Check again" : "Check", compact: true) {
                        if checked { studio.announce("Checked this sample again") }
                        studio.checked.insert(token)
                    }
                }.padding(15)
                if checked {
                    Hairline()
                    VStack(alignment: .leading, spacing: 6) {
                        checkLine("Definition and command patterns", item.findings.isEmpty ? "No flags" : "Warning")
                        checkLine("Binary and environment", "Skipped")
                        checkLine("Server connection", "Skipped")
                    }.padding(16)
                }
            }
        }
    }

    private func checkLine(_ name: String, _ state: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(state).foregroundStyle(state == "Warning" ? Color.warn : Color.sub)
        }.font(.system(size: 12.4))
    }
}

struct ValueRow: View {
    let name, value: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(.system(size: 12.6)).foregroundStyle(Color.sub)
                .frame(width: 95, alignment: .leading)
            Text(verbatim: value).font(.system(size: 12.5, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).font(.system(size: 11.5)).foregroundStyle(Color.sub).fixedSize()
            }
        }.padding(.horizontal, 16).padding(.vertical, 14)
    }
}
