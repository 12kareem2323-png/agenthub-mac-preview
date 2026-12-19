import SwiftUI
import DemoModel

struct FoldersScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat
    private var linked: [Folder] { studio.project.folders.filter(\.linked) }
    private var all: Bool { studio.folderID == "*" }
    private var visible: [Folder] { all ? linked : (studio.folder.linked ? [studio.folder] : []) }

    var body: some View {
        HStack(spacing: 0) {
            PaneList(width: listWidth, title: "Cloud folders", subtitle: "Example storage locations") {
                SelectRow(chosen: all, action: { studio.folderID = "*" }) {
                    HStack(spacing: 10) {
                        Glyph(name: "square.grid.2x2.fill", tone: "slate")
                        VStack(alignment: .leading, spacing: 4) {
                            Text("All linked folders").font(.system(size: 13.2, weight: .semibold))
                            Text("\(linked.flatMap(\.items).count) example files")
                                .font(.system(size: 12)).foregroundStyle(Color.sub)
                        }
                    }
                }
                Hairline().padding(.vertical, 9).padding(.horizontal, 9)
                ForEach(studio.project.folders) { folder in
                    SelectRow(chosen: studio.folderID == folder.id, action: { studio.folderID = folder.id }) {
                        HStack(spacing: 10) {
                            Glyph(name: folder.symbol, tone: folder.tone)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(folder.title).font(.system(size: 13.3, weight: .semibold))
                                Text(folder.linked ? folder.label : "Unlinked").font(.system(size: 12)).foregroundStyle(Color.sub)
                            }
                            Spacer(minLength: 0)
                            if folder.linked {
                                Image(systemName: "link").font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.sea).accessibilityLabel("Linked")
                            }
                        }
                    }
                }
            } footer: {
                StatusLine(title: "\(linked.count) of \(studio.project.folders.count) folders linked", symbol: "link")
            }
            GeometryReader { frame in
                let tight = frame.size.width < 585
                let folder = studio.folder
                ScrollView {
                    VStack(alignment: .leading, spacing: 23) {
                        HStack(spacing: 14) {
                            Glyph(name: all ? "square.grid.2x2.fill" : folder.symbol,
                                  tone: all ? "slate" : folder.tone, side: tight ? 41 : 53)
                            SectionHeader(title: all ? "Linked folders" : folder.title,
                                          detail: all ? "\(linked.count) locations in \(studio.project.name)" : folder.label)
                            if !all {
                                ActionButton(title: folder.linked ? "Unlink" : "Link folder",
                                             icon: folder.linked ? "link.badge.minus" : "link",
                                             primary: !folder.linked) { studio.review(.link(folder.id)) }
                            }
                        }
                        Notice(title: "Offline examples", text: "Linking adds example filenames to this project. No account sign-in, upload or download takes place.",
                               symbol: "lock.shield")
                        if visible.isEmpty {
                            EmptyPane(icon: "folder.badge.plus", title: "No linked files",
                                      detail: all ? "Choose a provider and link an example folder." :
                                        "Choose Link folder to see the example files in \(folder.label).")
                                .padding(.top, 13)
                        }
                        ForEach(visible) { item in
                            VStack(alignment: .leading, spacing: 11) {
                                HStack(spacing: 9) {
                                    Image(systemName: item.symbol).foregroundStyle(Color.tone(item.tone))
                                    Text(item.title).font(.system(size: 14, weight: .semibold))
                                    Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(Color.sub)
                                    Text(item.label).font(.system(size: 14)).foregroundStyle(Color.sub)
                                    Spacer()
                                    Text("\(item.items.count) files").font(.system(size: 12)).foregroundStyle(Color.sub)
                                }
                                Card {
                                    ForEach(item.items, id: \.self) { name in
                                        if name != item.items.first { Hairline().padding(.leading, 49) }
                                        HStack(spacing: 13) {
                                            Image(systemName: fileSymbol(name))
                                                .font(.system(size: 16, weight: .medium))
                                                .foregroundStyle(Color.sub).frame(width: 20)
                                            Text(name).font(.system(size: 13.5, weight: .medium)).textSelection(.enabled)
                                            Spacer()
                                            Text(name.split(separator: ".").last?.uppercased() ?? "")
                                                .font(.system(size: 11.5)).foregroundStyle(Color.sub)
                                        }.padding(16)
                                    }
                                }
                            }
                        }
                    }.padding(tight ? 20 : 30)
                }.id(studio.folderID)
            }
        }
    }

    private func fileSymbol(_ name: String) -> String {
        switch name.split(separator: ".").last {
        case "png", "svg": "photo"
        case "csv": "tablecells"
        case "pdf": "doc.richtext"
        default: "doc.text"
        }
    }
}
