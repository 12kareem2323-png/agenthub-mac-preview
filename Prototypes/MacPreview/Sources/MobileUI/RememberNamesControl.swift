#if os(iOS)
import SwiftUI

/// One local setting for all labels. Saving and removal each require a
/// separate explicit decision. The current session does not lose its work.
struct RememberNamesControl:View {
    let model:CompanionModel
    @ScreenState private var confirmation:Choice?
    private enum Choice { case enable,remove }

    var body:some View {
        let memory = model.nameMemory
        VStack(alignment:.leading,spacing:9) {
            if memory.phase != .blocked && memory.phase != .removeFailed {
                Toggle(isOn:Binding(get:{ memory.savingEnabled },set:{ value in
                    guard !memory.busy else { return }
                    confirmation = value ? .enable : .remove
                })) {
                    Text("Remember names on this device").fixedSize(horizontal:false,vertical:true)
                }.disabled(memory.busy).tint(Color.hubButton)
                    .frame(minHeight:44).accessibilityIdentifier("names.remember")
            }
            HStack(alignment:.top,spacing:8) {
                if memory.busy { ProgressView().controlSize(.small) }
                else { Image(systemName:memory.problem ? "exclamationmark.circle" : "lock") }
                Text(memory.note).fixedSize(horizontal:false,vertical:true)
                    .accessibilityIdentifier("names.status")
            }.foregroundStyle(memory.problem ? Color.hubAmber : Color.hubSecondary).font(.footnote)
            if memory.phase == .unsaved {
                Button("Retry saving names") { model.rememberNames() }
                    .frame(minHeight:44).accessibilityIdentifier("names.retry")
            } else if memory.phase == .blocked || memory.phase == .removeFailed {
                Button("Remove saved list…",role:.destructive) { confirmation = .remove }
                    .frame(minHeight:44).accessibilityIdentifier("names.remove")
            }
        }
        .alert(confirmation == .enable ? "Remember names on this device?" : "Forget the saved list?",
            isPresented:Binding(get:{ confirmation != nil },set:{ if !$0 { confirmation = nil } }),
            presenting:confirmation) { choice in
            if choice == .enable {
                Button("Remember names") { model.rememberNames() }
            } else {
                Button("Forget saved names",role:.destructive) { model.forgetNames() }
            }
            Button("Cancel",role:.cancel) {}
        } message:{ choice in
            if choice == .enable {
                Text("Save all account nicknames and project names, including future changes, on this device. They appear after unlock. Drafts and logins stay out. Removing the device passcode can make the list unreadable.")
            } else {
                Text("This removes only AgentHub’s saved list and its local key. The names and drafts already open here will stay until you quit. Your Mac is unaffected.")
            }
        }
    }
}
#endif
