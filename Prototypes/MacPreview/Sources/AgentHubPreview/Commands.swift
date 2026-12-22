import SwiftUI
import DemoModel

private struct PaletteItem: Identifiable {
    var icon: String
    var label: String
    var context: String
    var action: () -> Void
    var id: String { label + "|" + context }
}

struct CommandSheet: View {
    @Bindable var studio: Studio
    @ViewState private var search = ""
    @ViewState private var index = 0
    @FocusState private var typing: Bool

    private var commands: [PaletteItem] {
        var output: [PaletteItem] = []
        for (n, section) in Area.allCases.enumerated() {
            output.append(PaletteItem(icon: section.icon, label: section.rawValue, context: "⌘\((n+1)%10)") {
                studio.navigate(section)
            })
        }
        output.append(PaletteItem(icon:"iphone",label:"Team inbox on iPhone and iPad",context:"⇧⌘I") { studio.present(.companion) })
        output.append(PaletteItem(icon:"cpu",label:"Local AI",context:"⇧⌘L") { studio.present(.localAI) })
        output.append(PaletteItem(icon:"person.2",label:"ChatGPT accounts",context:"⌘,") { studio.present(.accounts) })
        output.append(PaletteItem(icon: "questionmark.circle",label: "Quick guide",context: "Help") { studio.present(.guide) })
        if studio.launch.maySave {
            output.append(PaletteItem(icon:"square.stack",label:"Add several folders",context:"⇧⌘N") {
                studio.addProject(several:true)
            })
            output.insert(PaletteItem(icon:"folder.badge.plus",label:"Add a project",context:"⌘N") {
                studio.addProject()
            },at:0)
        }
        if studio.canChooseNames {
            output.append(PaletteItem(icon:"iphone",label:"Project names for iPhone or iPad",context:"Review") {
                studio.showNames()
            })
        }
        if studio.lab.canUndo {
            output.insert(PaletteItem(icon: "arrow.uturn.backward",label: "Undo last change",context: "Review") {
                studio.review(.undo)
            }, at: 0)
        }
        output.append(PaletteItem(icon: "square.and.arrow.up",label: "Export master rules",context: "Choose files") {
            studio.navigate(.master)
        })
        for profile in Profile.allCases where studio.lab.profile != profile {
            output.append(PaletteItem(icon: profile.symbol, label: "Switch to \(profile.label)",context: "Profile") {
                studio.review(.profile(profile))
            })
        }
        if let previous = studio.launch.lastProject {
            output.append(PaletteItem(icon:"arrow.uturn.backward",label:"Back to " + previous.label,context:"⌘J") {
                studio.launch.jumpBack()
                studio.navigate(.projects)
            })
        }
        for item in studio.launch.snapshot.entries {
            output.append(PaletteItem(icon:"folder",label:item.label,context:"On this Mac") {
                studio.launch.usingExamples = false
                studio.launch.resetFilters()
                studio.launch.selection = item.id
                studio.navigate(.projects)
            })
        }
        for project in studio.lab.visibleProjects {
            output.append(PaletteItem(icon: "folder", label: "Open \(project.name)",context: "Sample project") {
                studio.switchProject(project.id)
            })
        }
        for rule in studio.project.documents {
            output.append(PaletteItem(icon: "doc.text",label: "Open \(rule.name)",context: "Rule file") {
                studio.navigate(.rules)
                studio.docID = rule.id
            })
        }
        for server in studio.project.servers {
            output.append(PaletteItem(icon: server.symbol,label: "View \(server.name)",context: server.agent.name) {
                studio.openServer(server)
            })
            if server.agent.canToggle {
                let label = "Toggle \(server.name) " + (server.enabled ? "off" : "on")
                output.append(PaletteItem(icon: "power",label: label,context: server.agent.name) {
                    studio.openServer(server)
                    studio.review(.toggle(server.id))
                })
            }
        }
        output.append(PaletteItem(icon: "info.circle", label: "About AgentHub Preview",context: "Help") {
            studio.present(.about)
        })
        output.append(PaletteItem(icon: "arrow.counterclockwise",label: "Reset samples",context: "Workspace") {
            studio.present(.reset)
        })
        let words = search.split(whereSeparator: \.isWhitespace)
        return output.filter { item in
            let whole = item.label + " " + item.context
            return words.allSatisfy { whole.localizedCaseInsensitiveContains($0) }
        }
    }

    var body: some View {
        let choices = commands
        VStack(alignment: .leading,spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.sub)
                TextField("Search projects, actions or agents", text: $search)
                    .textFieldStyle(.plain).font(.system(size: 16)).focused($typing)
                    .onSubmit { if choices.indices.contains(index) { choose(choices[index]) } }
                    .onChange(of: search) { index = 0 }
                ActionButton(title: "Esc",compact: true) { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Close commands")
            }.padding(17)
            Hairline()
            if choices.isEmpty {
                EmptyPane(icon: "magnifyingglass", title: "No commands found",
                          detail: "Try a file name, an agent or a word like toggle.")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(choices.enumerated()),id: \.element.id) { position, command in
                                Button { choose(command) } label: {
                                    HStack(spacing: 11) {
                                        Image(systemName: command.icon).font(.system(size: 13.5))
                                            .foregroundStyle(position == index ? Color.sea : Color.sub).frame(width: 21)
                                        Text(command.label).font(.system(size: 13.6, weight: .medium)).lineLimit(1)
                                        Spacer()
                                        Text(command.context).font(.system(size: 12.5)).foregroundStyle(Color.sub)
                                    }.frame(height: 34).padding(.horizontal, 12)
                                        .background(position == index ? Color.picked : Color.clear,in: RoundedRectangle(cornerRadius: 8))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).id(position)
                                .accessibilityAddTraits(index == position ? .isSelected : [])
                            }
                        }.padding(9)
                    }
                    .onChange(of: index) { proxy.scrollTo(index) }
                    .onChange(of: search) { proxy.scrollTo(0,anchor: .top) }
                }
            }
            Hairline()
            HStack {
                Text("↑ ↓  Navigate     ↩  Select")
                Spacer()
                Text("\(choices.count) results")
            }.font(.system(size: 11.7)).foregroundStyle(Color.sub).padding(.horizontal, 18).frame(height: 34)
        }
        .frame(width: 542, height: 405).background(Color.surface)
        .onAppear { typing = true }
        .onKeyPress(.upArrow) {
            if !choices.isEmpty { index = (index - 1 + choices.count) % choices.count }
            return .handled
        }
        .onKeyPress(.downArrow) {
            if !choices.isEmpty { index = (index + 1) % choices.count }
            return .handled
        }
    }
    private func choose(_ command: PaletteItem) {
        command.action()
        if case .commands = studio.sheet { studio.sheet = nil }
    }
}
