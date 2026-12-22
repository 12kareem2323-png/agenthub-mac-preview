import Foundation
import Observation

/// Save a snapshot only after consent. One task drains newer name changes
/// in order. A failed write stays visible until a retry or explicit removal.
@MainActor @Observable final class NameMemory {
    enum Phase:Equatable { case opening,temporary,saving,saved,unsaved,blocked,removing,removeFailed }
    private(set) var phase:Phase
    @ObservationIgnored private let file:NameFile?
    @ObservationIgnored private var pending:NameList?
    @ObservationIgnored private var operation:Task<Void,Never>?
    private var opened = false

    init(file:NameFile?) {
        self.file = file
        phase = file == nil ? .temporary : .opening
    }

    var available:Bool { file != nil }
    var busy:Bool { [.opening,.saving,.removing].contains(phase) }
    var problem:Bool { [.unsaved,.blocked,.removeFailed].contains(phase) }
    var savingEnabled:Bool { phase == .saved || phase == .saving || phase == .unsaved }
    var note:String {
        switch phase {
        case .opening: "Checking for saved names…"
        case .temporary: "Names and drafts stay here until you quit AgentHub."
        case .saving: "Saving names on this device… Drafts stay temporary."
        case .saved: "Names are saved on this device. Drafts clear when you quit."
        case .unsaved: "Couldn’t save the latest names. Check your passcode, available space and names, then retry."
        case .blocked: "Saved names couldn’t be opened. Nothing was replaced. Reopen the app to retry or remove the saved list."
        case .removing: "Removing the saved list…"
        case .removeFailed: "Couldn’t confirm removal of saved names. Check the device and try again."
        }
    }

    func load(_ restore:(NameList)->Void) async {
        guard let file, phase == .opening, !opened else { return }
        do {
            let names = try await file.read()
            guard !Task.isCancelled, !opened else { return }
            opened = true
            if let names {
                restore(names)
                phase = .saved
            } else { phase = .temporary }
        } catch {
            if !Task.isCancelled && !opened { opened = true; phase = .blocked }
        }
    }

    func save(_ names:NameList,explicit:Bool = false) {
        guard let file, opened else { return }
        switch phase {
        case .temporary,.unsaved: guard explicit else { return }
        case .saved,.saving: break
        default: return
        }
        pending = names
        if phase == .saving { return }
        phase = .saving
        operation = Task {
            do {
                while let next = pending {
                    pending = nil
                    try await file.save(next)
                }
                phase = .saved
            } catch {
                pending = nil
                phase = .unsaved
            }
            operation = nil
        }
    }

    func forget() {
        guard let file, opened, !busy, phase != .temporary else { return }
        phase = .removing
        operation = Task {
            do {
                try await file.forget()
                phase = .temporary
            } catch { phase = .removeFailed }
            operation = nil
        }
    }

    func settled() async { await operation?.value }
}
