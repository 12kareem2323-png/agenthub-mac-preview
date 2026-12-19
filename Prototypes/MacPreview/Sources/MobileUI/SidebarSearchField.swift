// Adapted from Emanuele-web04/remodex, CodexMobile/CodexMobile/Views/Sidebar/SidebarSearchField.swift at c06dcb16a7059603a41e26a2cb4a81b6d4b5514d.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// iPhone, iPad, and Mac preview. System symbols and adaptive materials. No bridge.
import SwiftUI

struct SidebarSearchField: View {
    @Binding var text: String
    @Binding var isActive: Bool
    @FocusState private var isFocused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Group {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.body)
                        .foregroundStyle(Color.hubSecondary)

                    TextField("Search requests",text:$text,prompt:Text("Search requests").foregroundStyle(Color.hubSecondary))
                        .font(.body)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                        .focused($isFocused)
                        .accessibilityIdentifier("inbox.search")
                        .submitLabel(.search)
                        .onSubmit {
                            isFocused = false
                        }
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight:44).background(Color.hubCard,in:RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(
                    isFocused ? Color.hubAccent : Color.hubRule,lineWidth:isFocused ? 2 : 1))

                if shouldShowDismissButton {
                    dismissButton
                        .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .animation(reduce ? nil : .easeInOut(duration: 0.2), value: shouldShowDismissButton)
        .onChange(of: isFocused) { _, newValue in
            isActive = newValue
        }
        .onChange(of: isActive) { _, newValue in
            if !newValue {
                isFocused = false
            }
        }
    }

    private var shouldShowDismissButton: Bool {
        isFocused || !text.isEmpty
    }

    private var dismissButton: some View {
        Button {
            text = ""
            isFocused = false
        } label: {
            Image(systemName: "xmark").font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(.regularMaterial,in:Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text.isEmpty ? "Dismiss search" : "Clear search")
    }
}
