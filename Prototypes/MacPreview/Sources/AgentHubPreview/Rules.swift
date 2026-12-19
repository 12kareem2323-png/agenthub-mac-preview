import SwiftUI
import DemoModel

struct RulesScreen: View {
    @Bindable var studio: Studio
    let listWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            PaneList(width: listWidth, title: "Rule files", subtitle: "Project instructions") {
                ForEach(studio.project.documents) { doc in
                    SelectRow(chosen: studio.docID == doc.id, action: { studio.inputWarning = nil; studio.docID = doc.id }) {
                        HStack(spacing: 10) {
                            AgentDot(id: doc.id, side: 23)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(doc.name).font(.system(size: 13.4, weight: .semibold))
                                Text(doc.managed ? "From master rules" : doc.label)
                                    .font(.system(size: 11.8)).foregroundStyle(Color.sub)
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            if studio.dirty(doc) {
                                Image(systemName: "pencil").font(.system(size: 11)).foregroundStyle(Color.warn)
                                    .accessibilityLabel("Unsaved draft")
                            }
                        }
                    }
                }
            } footer: {
                StatusLine(title: "Drafts last until you quit.", symbol: "pencil")
            }
            GeometryReader { frame in
                let small = frame.size.width < 575 || frame.size.height < 620
                let document = studio.document
                VStack(alignment: .leading, spacing: small ? 13 : 19) {
                    HStack(spacing: 10) {
                        SectionHeader(title: document.name, detail: document.agents.map(studio.agent).joined(separator: " · "))
                        ActionButton(title: "Review save", icon: "checkmark", primary: true) { studio.reviewEditor() }
                            .disabled(!studio.dirty(document)).help("Review this sample draft (⌘S)")
                    }
                    RulePad(studio: studio, content: $studio.ruleDraft, title: document.path,
                            edited: studio.dirty(document)) { studio.sheet = .discard(studio.draftToken) }
                        .id(studio.draftToken)
                    if let overlap = RuleOutline.firstOverlap(draft: studio.ruleDraft, active: document.id,
                                                              documents: studio.project.documents) {
                        Notice(title: "Compare with \(overlap.other)",
                               text: "“\(overlap.heading)” appears in both files with different wording.",
                               symbol: "text.badge.checkmark", warning: true)
                    }
                }
                .padding(small ? 19 : 29)
            }
        }
    }
}

struct MasterScreen: View {
    @Bindable var studio: Studio
    var changed: Bool { !studio.masterDraft.utf8.elementsEqual(studio.project.master.utf8) }

    var body: some View {
        GeometryReader { frame in
            let compact = frame.size.width < 940 || frame.size.height < 615
            VStack(alignment: .leading, spacing: compact ? 16 : 23) {
                HStack {
                    SectionHeader(title: "Master rules", detail: "Write once, then review a copy for each selected file.")
                    ActionButton(title: "Review export", icon: "square.and.arrow.up", primary: true) {
                        studio.reviewEditor()
                    }
                    .disabled(studio.selection.isEmpty || studio.masterDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                HStack(alignment: .top, spacing: compact ? 16 : 22) {
                    RulePad(studio: studio, content: $studio.masterDraft, title: "Master", edited: changed) {
                        studio.sheet = .discard(studio.masterToken)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Card {
                                HStack {
                                    Text("Export to").font(.system(size: 14.5, weight: .semibold))
                                    Spacer()
                                    Text("\(studio.selection.count) selected").font(.system(size: 11.8)).foregroundStyle(Color.sub)
                                }.padding(15)
                                ForEach(studio.project.documents) { doc in
                                    Hairline().padding(.horizontal, 14)
                                    Toggle(isOn: Binding(get: { studio.selection.contains(doc.id) }, set: { on in
                                        if on { studio.selection.insert(doc.id) }
                                        else { studio.selection.remove(doc.id) }
                                    })) {
                                        HStack(spacing: 8) {
                                            AgentDot(id: doc.id)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(doc.name).font(.system(size: 13.2, weight: .medium))
                                                Text(studio.dirty(doc) ? "Unsaved draft" : (doc.managed ? "Managed copy" : "Confirm replacement"))
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(studio.dirty(doc) ? Color.warn : Color.sub)
                                            }
                                            Spacer(minLength: 0)
                                        }
                                    }.toggleStyle(.checkbox).padding(.horizontal, 14).padding(.vertical, compact ? 10 : 13)
                                }
                            }
                            Notice(title: "Standalone copies", text: "A copy keeps its own text until the next export. No live links or files are created.", symbol: "doc.on.doc")
                        }
                    }
                    .frame(width: compact ? 242 : 286)
                }
            }.padding(compact ? 19 : 29)
        }
    }
}
