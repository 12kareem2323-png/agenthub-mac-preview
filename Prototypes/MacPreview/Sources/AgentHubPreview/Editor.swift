import AppKit
import SwiftUI
import DemoModel

/// A plain text editor. Temporary colours never alter the string compared in a review.
struct NativeEditor: NSViewRepresentable {
    @Binding var text: String
    var hint: String
    var highlights = true
    var onIssue: (String?) -> Void = { _ in }
    @Environment(\.colorScheme) private var appearance

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = NSTextView.scrollableTextView()
        view.drawsBackground = false
        view.hasHorizontalScroller = false
        view.hasVerticalScroller = true
        view.autohidesScrollers = true
        guard let editor = view.documentView as? NSTextView else { return view }
        editor.drawsBackground = false
        editor.isRichText = false
        editor.importsGraphics = false
        editor.isAutomaticLinkDetectionEnabled = false
        editor.isAutomaticDataDetectionEnabled = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.isContinuousSpellCheckingEnabled = false
        editor.isGrammarCheckingEnabled = false
        editor.usesFindBar = false
        editor.isIncrementalSearchingEnabled = false
        editor.isAutomaticTextCompletionEnabled = false
        if #available(macOS 15.0, *) { editor.writingToolsBehavior = .none }
        editor.unregisterDraggedTypes()
        editor.allowsUndo = true
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 12, height: 15)
        editor.font = NSFont.monospacedSystemFont(ofSize: 13.3, weight: .regular)
        editor.textColor = NSColor.labelColor
        editor.insertionPointColor = NSColor(Color.sea)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3.2
        editor.defaultParagraphStyle = style
        editor.setAccessibilityLabel(hint)
        editor.string = text
        editor.delegate = context.coordinator
        context.coordinator.paint(editor)
        return view
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        guard let editor = view.documentView as? NSTextView else { return }
        context.coordinator.owner = self
        if !editor.string.utf8.elementsEqual(text.utf8), !editor.hasMarkedText() {
            editor.string = text
            context.coordinator.edits.removeAllActions()
            editor.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
        context.coordinator.paint(editor)
    }

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var owner: NativeEditor
        let edits = UndoManager()
        func undoManager(for view: NSTextView) -> UndoManager? { edits }
        private var painted: String?
        private var style: ColorScheme?
        init(_ owner: NativeEditor) { self.owner = owner; edits.levelsOfUndo = 50 }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView, !editor.hasMarkedText() else { return }
            owner.text = editor.string
            paint(editor)
        }

        func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange,
                      replacementString replacement: String?) -> Bool {
            guard let replacement, !replacement.isEmpty else {
                owner.onIssue(nil)
                return true
            }
            guard let swiftRange = Range(range, in: textView.string), replacement.utf8.count <= 32_768 else {
                owner.onIssue(PreviewIssue.large.localizedDescription)
                return false
            }
            do {
                let proposed = textView.string.replacingCharacters(in: swiftRange,with: replacement)
                try Lab.guardExample(proposed)
                owner.onIssue(nil)
                return true
            } catch {
                owner.onIssue(error.localizedDescription)
                return false
            }
        }

        func paint(_ editor: NSTextView) {
            guard owner.highlights, let layout = editor.layoutManager else { return }
            let source = editor.string
            guard style != owner.appearance || painted?.utf8.elementsEqual(source.utf8) != true else { return }
            painted = source
            style = owner.appearance
            let raw = source as NSString
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: NSRange(location: 0, length: raw.length))
            var location = 0
            while location < raw.length {
                let line = raw.lineRange(for: NSRange(location: location, length: 0))
                guard line.length > 0 else { break }
                let value = raw.substring(with: line)
                if value.hasPrefix("#") || value.hasPrefix("<!--") || value.hasPrefix("---") {
                    layout.addTemporaryAttribute(.foregroundColor, value: NSColor(Color.sea), forCharacterRange: line)
                } else if value.hasPrefix("- ") || value.hasPrefix("* ") {
                    layout.addTemporaryAttribute(.foregroundColor, value: NSColor(Color.sea),
                                                 forCharacterRange: NSRange(location: location, length: 1))
                }
                location = NSMaxRange(line)
            }
        }
    }
}

struct RulePage: View {
    var text: String
    private var lines: [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    var body: some View {
        ScrollView {
            let all = lines
            LazyVStack(alignment: .leading, spacing: 5) {
                ForEach(all.indices, id: \.self) { i in
                    let line = all[i]
                    if line.isEmpty {
                        Color.clear.frame(height: 6)
                    } else if line.hasPrefix("# ") {
                        Text(verbatim: String(line.dropFirst(2))).font(.system(size: 23, weight: .bold))
                    } else if line.hasPrefix("## ") || line.hasPrefix("### ") {
                        Text(verbatim: String(line.drop(while: { $0 == "#" || $0 == " " })))
                            .font(.system(size: 16.5, weight: .semibold)).padding(.top, 6)
                    } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Text("•").foregroundStyle(Color.sea)
                            Text(verbatim: String(line.dropFirst(2)))
                        }
                    } else {
                        Text(verbatim: line)
                    }
                }
            }
            .font(.system(size: 14)).lineSpacing(3).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
    }
}

struct RulePad: View {
    @Bindable var studio: Studio
    @Binding var content: String
    let title: String
    var edited: Bool
    var reset: () -> Void

    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "doc.plaintext").foregroundStyle(Color.sub)
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                if edited { Text("Draft").font(.system(size: 11.5, weight: .medium)).foregroundStyle(Color.warn) }
                Spacer(minLength: 0)
                if edited {
                    TinyButton(icon: "arrow.counterclockwise", label: "Revert this draft", size: 13, action: reset)
                }
                Picker("Editor mode", selection: $studio.showMarkdown) {
                    Text("Edit").tag(false)
                    Text("Preview").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 136)
            }.padding(.horizontal, 15).frame(height: 48)
            Hairline()
            Group {
                if studio.showMarkdown {
                    if content.isEmpty {
                        EmptyPane(icon: "doc", title: "Empty draft", detail: "Choose Edit to add instructions.")
                    } else {
                        RulePage(text: content)
                    }
                } else {
                    NativeEditor(text: $content, hint: title, onIssue: { studio.inputWarning = $0 })
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Hairline()
            if let warning = studio.inputWarning {
                Text(warning).font(.system(size: 12)).foregroundStyle(Color.warn).padding(9)
            }
            HStack(spacing: 8) {
                Text("\(content.split(whereSeparator: \.isWhitespace).count) words")
                Text("·")
                Text("≈ \((content.utf8.count + 3) / 4) tokens")
                    .help("Rough estimate using four UTF-8 bytes per token.")
                Spacer(minLength: 0)
                Text(content.utf8.count >= 32_000 ? "32 KB limit" : "Sample only")
            }.font(.system(size: 11.7)).foregroundStyle(Color.sub).padding(.horizontal, 15).frame(height: 35)
        }
    }
}
