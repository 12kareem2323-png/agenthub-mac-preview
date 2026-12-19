import AppKit

/// Only events delivered inside this app are counted. Never inspect the
/// characters, key codes, location, or activity in any other app.
@MainActor final class WorkspaceIdleLock {
    private var deadline:ContinuousClock.Instant?
    private var sleeping:Task<Void,Never>?
    private var monitor:Any?
    private var timeout:Duration = .seconds(300)
    private var expire:(@MainActor () -> Void)?

    func arm(after delay:Duration = .seconds(300), onExpiry:@escaping @MainActor () -> Void) {
        disarm()
        timeout = delay
        expire = onExpiry
        deadline = ContinuousClock.now.advanced(by:delay)
        let mask:NSEvent.EventTypeMask = [.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown,
            .leftMouseDragged,.rightMouseDragged,.scrollWheel,.magnify,.swipe,.pressure]
        monitor = NSEvent.addLocalMonitorForEvents(matching:mask) { [weak self] event in
            let forward = MainActor.assumeIsolated { self?.activity() ?? true }
            return forward ? event : nil
        }
        sleeping = Task { @MainActor [weak self] in
            while !Task.isCancelled, let end = self?.deadline {
                do { try await Task.sleep(until:end,clock:.continuous) }
                catch { return }
                guard !Task.isCancelled else { return }
                if self?.expireIfDue() == true { return }
            }
        }
    }

    @discardableResult func activity() -> Bool {
        guard !expireIfDue() else { return false }
        if deadline != nil { deadline = ContinuousClock.now.advanced(by:timeout) }
        return true
    }

    private func expireIfDue() -> Bool {
        guard let deadline, ContinuousClock.now >= deadline else { return false }
        let callback = expire
        disarm()
        callback?()
        return true
    }

    func disarm() {
        deadline = nil
        expire = nil
        sleeping?.cancel()
        sleeping = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
