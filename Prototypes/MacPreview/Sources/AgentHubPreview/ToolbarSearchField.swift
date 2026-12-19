// Adapted from loocor/codmate, views/Search/ToolbarSearchField.swift at 2091c39609db97f6779030d014d0c60b5e4ee571.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Updated coordinator bindings, IME-safe focus requests and accessibility.
import SwiftUI

#if os(macOS)
import AppKit

struct ToolbarSearchField: NSViewRepresentable {
  let placeholder: String
  @Binding var text: String
  var onFocusChange: (Bool) -> Void
  var onSubmit: () -> Void
  var focusTick: Int = 0
  var autofocus: Bool = false
  var onCancel: (() -> Void)? = nil

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField(frame: .zero)
    field.placeholderString = placeholder
    field.setAccessibilityLabel(placeholder)
    field.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
    field.delegate = context.coordinator
    field.focusRingType = .default
    field.sendsSearchStringImmediately = false
    field.sendsWholeSearchString = true
    field.cell?.usesSingleLineMode = true
    field.translatesAutoresizingMaskIntoConstraints = false
    field.bezelStyle = .roundedBezel
    if autofocus {
      DispatchQueue.main.async {
        if field.window?.firstResponder !== field {
          field.window?.makeFirstResponder(field)
        }
      }
    }
    return field
  }

  func updateNSView(_ nsView: NSSearchField, context: Context) {
    let shouldAutofocus = context.coordinator.parent.focusTick != focusTick
    context.coordinator.parent = self
    let editor = nsView.currentEditor()
    let window = nsView.window
    let isFirstResponder = {
      guard let window else { return false }
      if let editor { return window.firstResponder === editor }
      return window.firstResponder === nsView
    }()

    if !isFirstResponder, nsView.stringValue != text {
      nsView.stringValue = text
    }
    if nsView.placeholderString != placeholder {
      nsView.placeholderString = placeholder
    }



    if shouldAutofocus && !isFirstResponder {
      DispatchQueue.main.async { [weak nsView] in
        guard let nsView, let window = nsView.window else { return }
        window.makeFirstResponder(nsView)
      }
    }
  }

  @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
    var parent: ToolbarSearchField

    init(_ parent: ToolbarSearchField) {
      self.parent = parent
    }

    @MainActor
    func controlTextDidBeginEditing(_ obj: Notification) {
      parent.onFocusChange(true)
    }

    @MainActor
    func controlTextDidEndEditing(_ obj: Notification) {
      parent.onFocusChange(false)
    }

    @MainActor
    func controlTextDidChange(_ obj: Notification) {
      guard let field = obj.object as? NSSearchField else { return }
      if let editor = field.currentEditor() as? NSTextView, editor.hasMarkedText() { return }
      parent.text = field.stringValue
    }

    @MainActor
    func searchFieldDidEndSearching(_ sender: NSSearchField) {
      parent.text = sender.stringValue
      parent.onFocusChange(false)
    }

    @MainActor
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
      switch commandSelector {
      case #selector(NSResponder.insertNewline(_:)):
        parent.onSubmit()
        return true
      case #selector(NSResponder.cancelOperation(_:)):
        let wasEmpty = parent.text.isEmpty
        parent.text = ""
        parent.onFocusChange(false)
        if wasEmpty { parent.onCancel?() }
        return true
      default:
        return false
      }
    }
  }
}
#endif
