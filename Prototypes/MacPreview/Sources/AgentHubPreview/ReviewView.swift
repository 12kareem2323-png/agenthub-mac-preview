import SwiftUI
import DemoModel

private enum DiffMode: String, CaseIterable {
    case changes = "Changes", before = "Before", after = "After"
}

struct ComparisonView: View {
    let change: Comparison
    @ViewState private var mode = DiffMode.changes
    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "doc.text").foregroundStyle(Color.sub)
                Text(verbatim: change.label).font(.system(size: 12.5,weight: .medium))
                    .lineLimit(2).truncationMode(.middle).help(change.label)
                Spacer(minLength: 0)
                Picker("Review mode", selection: $mode) {
                    ForEach(DiffMode.allCases,id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 199)
            }.padding(.horizontal, 13).frame(height: 50)
            Hairline()
            ScrollView {
                switch mode {
                case .changes:
                    let lines = change.lines
                    LazyVStack(spacing: 0) {
                        ForEach(lines.indices, id: \.self) { index in
                            diffLine(lines[index])
                        }
                    }.textSelection(.enabled).padding(.vertical, 11)
                case .before: plain(change.before)
                case .after: plain(change.after)
                }
            }.id(mode).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private func plain(_ value: String) -> some View {
        Text(verbatim: value.isEmpty ? "(empty)" : value)
            .font(.system(size: 12.5, design: .monospaced)).lineSpacing(3)
            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
    }
    private func diffLine(_ line: ReviewLine) -> some View {
        let kind = line.kind
        let tint = kind == .minus ? Color.removed : (kind == .plus ? Color.sea : Color.ink)
        let sign = kind == .minus ? "−" : (kind == .plus ? "+" : " ")
        let hint = kind == .minus ? "Removed, " : (kind == .plus ? "Added, " : "")
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(sign).font(.system(size: 13, weight: .bold, design: .monospaced)).frame(width: 18)
            Text(verbatim: line.text.isEmpty ? " " : line.text)
                .font(.system(size: 12.5, design: .monospaced))
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint)
        .padding(.trailing, 12).padding(.leading, 7).padding(.vertical, 3)
        .background(kind == .minus ? Color.removedSoft : (kind == .plus ? Color.pickedSoft : .clear),in: Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(hint + line.text)
    }
}

struct SheetTitle: View {
    var symbol: String
    var title: String
    var detail: String
    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Glyph(name: symbol,side: 38)
            VStack(alignment: .leading,spacing: 5) {
                Text(title).font(.system(size: 18, weight: .bold)).tracking(-0.25)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail).font(.system(size: 12.7)).foregroundStyle(Color.sub)
                    .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct ReviewSheet: View {
    @Bindable var studio: Studio
    let plan: Proposal
    @ViewState private var selected = 0
    @ViewState private var approved: Set<String> = []
    @ViewState private var viewed: Set<Int> = [0]
    private var change: Comparison { plan.comparisons[selected] }
    private var missing: Int? {
        plan.comparisons.indices.first {
            let item = plan.comparisons[$0]
            return !viewed.contains($0) || (item.confirm && !approved.contains(item.id))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetTitle(symbol: plan.symbol, title: plan.title, detail: plan.explanation)
            if plan.comparisons.count > 1 {
                HStack(spacing: 7) {
                    ForEach(plan.comparisons.indices, id: \.self) { i in
                        let item = plan.comparisons[i]
                        let ok = viewed.contains(i) && (!item.confirm || approved.contains(item.id))
                        Button { move(i) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: ok ? "checkmark.circle.fill" : "\(i+1).circle")
                                    .font(.system(size: 11.8, weight: .medium))
                                Text(item.label.split(separator: "/").last.map(String.init) ?? item.label)
                                    .lineLimit(1).font(.system(size: 11.6, weight: .medium))
                                    .minimumScaleFactor(0.90)
                            }
                            .padding(.horizontal, 8).frame(height: 25)
                            .foregroundStyle(selected == i ? Color.sea : Color.sub)
                            .background(selected == i ? Color.picked : Color.insetField, in: RoundedRectangle(cornerRadius: 7))
                        }.buttonStyle(.plain).help(item.label)
                            .accessibilityAddTraits(selected == i ? .isSelected : [])
                    }
                }
            }
            ComparisonView(change: change).id(change.id)
            if change.confirm {
                Toggle(isOn: Binding(get: { approved.contains(change.id) }, set: { value in
                    if value { approved.insert(change.id) } else { approved.remove(change.id) }
                })) {
                    Text("Replace the existing sample \(change.label)").font(.system(size: 12.8,weight: .medium))
                }
                .toggleStyle(.checkbox).accessibilityIdentifier("review.confirm")
            }
            HStack(spacing: 9) {
                Label("Sample only",systemImage:"shield.lefthalf.filled")
                    .font(.system(size: 12.2)).foregroundStyle(Color.sub)
                Spacer()
                ActionButton(title: "Cancel") { studio.sheet = nil }.keyboardShortcut(.cancelAction)
                if let next = missing {
                    ActionButton(title: "Next file", icon: "arrow.right", primary: true) {
                        move(next)
                    }.disabled(next == selected)
                } else {
                    ActionButton(title: plan.isUndo ? "Undo change" : (plan.isProfile ? "Switch profile" : "Apply to sample"),
                                 icon: "checkmark", primary: true) {
                        studio.apply(plan,approved: approved)
                    }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("review.apply")
                }
            }
        }.padding(23).frame(width: 620, height: 495).background(Color.canvas)
    }
    private func move(_ i: Int) {
        viewed.insert(i)
        selected = i
    }
}

struct HistoryScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            PaneList(width: listWidth, title: "Activity", subtitle: "This project · Current session") {
                if studio.lab.activity.isEmpty {
                    Text("No changes yet").font(.system(size: 13)).foregroundStyle(Color.sub)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                ForEach(studio.lab.activity) { event in
                    SelectRow(chosen: studio.event?.id == event.id, action: { studio.historyID = event.id }) {
                        HStack(spacing: 11) {
                            Glyph(name: event.symbol, tone: event.isUndo ? "slate" : "jade", side: 30)
                            VStack(alignment: .leading,spacing: 4) {
                                Text(event.title).font(.system(size: 12.9,weight: .semibold))
                                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                                Text(event.date.formatted(date: .omitted, time: .standard))
                                    .font(.system(size: 11.5)).foregroundStyle(Color.sub)
                            }
                        }
                    }
                }
            } footer: {
                StatusLine(title: "Undo in reverse order", symbol: "arrow.uturn.backward")
            }
            if let event = studio.event {
                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 17) {
                            HStack(spacing: 10) {
                                SectionHeader(title: event.title,
                                              detail: event.date.formatted(date: .long,time: .standard))
                                if event.id == studio.lab.undoID {
                                    ActionButton(title: "Undo",icon: "arrow.uturn.backward",primary: true) {
                                        studio.review(.undo)
                                    }
                                }
                            }
                            ForEach(event.comparisons) { change in
                                ComparisonView(change: change).frame(height: max(240, min(380,proxy.size.height - 150)))
                            }
                        }.padding(proxy.size.width < 555 ? 19 : 29)
                    }.id(event.id)
                }
            } else {
                VStack(spacing: 2) {
                    EmptyPane(icon: "clock.arrow.circlepath", title: "Your changes will appear here",
                              detail: "Try switching off a sample server. After you review and apply it, you can undo the change here.")
                        .fixedSize(horizontal: false, vertical: true)
                    ActionButton(title: "Browse servers", icon: "server.rack", primary: true) {
                        studio.navigate(.servers)
                    }
                }.frame(maxWidth: .infinity,maxHeight: .infinity)
            }
        }
    }
}
