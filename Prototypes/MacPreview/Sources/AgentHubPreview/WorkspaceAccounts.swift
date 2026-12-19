import AppKit
import ChatLogin
import DemoModel
import Foundation
import Observation

@MainActor @Observable final class WorkspaceAccounts {
    let vault = ProfileVault()
    let service = LoginService()
    private(set) var snapshot = ProfileSnapshot.empty
    var book:ProfileBook { snapshot.book }
    var hidden = false
    private(set) var working = false {
        didSet { if working { inspection = nil } }
    }
    var locked = false
    var message:String?
    var problem:String?
    var browserProfile:UUID?
    private(set) var notice:UUID?
    private var signInTask:Task<Void,Never>?
    private(set) var status:[UUID:ConnectionState] = [:]
    private(set) var revealed:(UUID,String)?
    private var hideTask:Task<Void,Never>?
    @ObservationIgnored private var inspection:UUID?
    @ObservationIgnored private var reports:[UUID:ConnectionReport] = [:]
    @ObservationIgnored private var expiryTask:Task<Void,Never>?

    private func includes(_ id:UUID) -> Bool { book.items.contains { $0.id == id } }
    private func connected(_ id:UUID) -> Bool {
        if case .connected = status[id] { return true }
        return false
    }

    // Only one timer is needed, even for a full account list. Expiry never
    // initiates a request or silently renews an account.
    private func updateBadges() {
        expiryTask?.cancel()
        expiryTask = nil
        let now = Date()
        reports = reports.filter { includes($0.key) }
        status = reports.mapValues { $0.status(at:now) }
        if let id = revealed?.0, !connected(id) { conceal() }
        let pending = book.items.first { status[$0.id] == .connected(plan:true,showNotice:true) }
        if notice.flatMap({ status[$0] }) != .connected(plan:true,showNotice:true) { notice = pending?.id }
        guard let next = reports.values.compactMap(\.validUntil).filter({ $0 > now }).min() else { return }
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(min(next.timeIntervalSince(now),86_400))) } catch { return }
            guard !Task.isCancelled else { return }
            self?.updateBadges()
        }
    }
    private func refresh(_ id:UUID) async {
        let report = await service.report(id)
        guard includes(id) else { return }
        reports[id] = report
        updateBadges()
    }

    func name(_ id:UUID?) -> String {
        guard let id else { return "No account" }
        return CodexAccountSwitcherLabeling.labels(for:book.items,hidePersonalInfo:hidden)[id] ?? "Unavailable"
    }
    func conceal() { hideTask?.cancel(); revealed = nil }
    func reveal(_ account:UUID) {
        conceal()
        guard !hidden, !working, !locked, includes(account), connected(account) else { return }
        hideTask = Task {
            guard let email = try? await service.verifiedEmail(account), !Task.isCancelled, !hidden,
                  !working, includes(account), connected(account) else {
                if !Task.isCancelled { message = "No verified email was returned. Check your account in ChatGPT." }
                return
            }
            revealed = (account,email)
            try? await Task.sleep(for:.seconds(10))
            if !Task.isCancelled { revealed = nil }
        }
    }

    func load() async { await load(inspecting:false) }
    func inspect() async { await load(inspecting:true) }
    private func load(inspecting:Bool) async {
        guard !working, !Task.isCancelled else { return }
        let id = UUID()
        inspection = id
        defer { if inspection == id { inspection = nil } }
        do {
            let current = try await vault.load()
            guard inspection == id, !Task.isCancelled else { return }
            snapshot = current
            locked = false
        } catch {
            guard inspection == id, !Task.isCancelled else { return }
            locked = true
            reports.removeAll()
            updateBadges()
            problem = "Couldn’t verify the account list. Your stored accounts have been left alone."
            return
        }
        if inspecting {
            // Publish a single consistent set. A new inspection, account write
            // or cancelled sheet invalidates every outstanding read.
            var latest = [UUID:ConnectionReport]()
            for row in book.items {
                let report = await service.report(row.id)
                guard inspection == id, !Task.isCancelled else { return }
                latest[row.id] = report
            }
            reports = latest
        }
        updateBadges()
    }

    func apply(_ change:ProfileChangeSet,launch:Launchpad) async -> Bool {
        guard !working, !locked else { return false }
        problem = nil
        message = nil
        working = true
        defer { working = false }
        do {
            for id in change.removedIDs {
                guard !(await service.status(id)).hasSession else {
                    problem = "Sign out of this account before removing its label. Undo can’t restore credentials."
                    return false
                }
            }
            snapshot = try await vault.approve(change)
            launch.forgetDrafts(for:change.removedIDs)
            updateBadges()
            if !change.removedIDs.isEmpty { conceal() }
            message = change.undo ? "Previous account list restored." : "Saved on this Mac."
            return true
        } catch {
            problem = (error as? ProfileIssue)?.localizedDescription ?? "Couldn’t store the account list. Reopen Accounts and try again."
            return false
        }
    }

    func connect(_ id:UUID) {
        guard !working, !locked, includes(id) else { return }
        working = true
        browserProfile = id
        message = nil
        problem = nil
        conceal()
        signInTask = Task {
            defer {
                browserProfile = nil
                signInTask = nil
                working = false
            }
            do {
                #if PREVIEW_QA
                // An automated UI test must never open the user's browser.
                _ = try await service.signIn(id) { _ in false }
                #else
                _ = try await service.signIn(id) { url in
                    guard url.scheme == "https", url.host == "auth.openai.com", !Task.isCancelled else { return false }
                    return NSWorkspace.shared.open(url)
                }
                #endif
                await refresh(id)
                guard connected(id) else { throw LoginProblem.keychain }
                message = "Connected to ChatGPT. Choose where you want to use this account."
                if !Task.isCancelled { NSApp.activate() }
            } catch {
                problem = Task.isCancelled ? LoginProblem.cancelled.localizedDescription :
                  (error as? LoginProblem)?.localizedDescription ?? LoginProblem.network.localizedDescription
                await refresh(id)
            }
        }
    }
    func cancel() { signInTask?.cancel() }

    func endNotice(_ id:UUID) {
        guard !working, !locked, notice == id, includes(id) else { return }
        working = true
        notice = nil
        Task {
            defer { working = false }
            do { try await service.acknowledge(id); await refresh(id) }
            catch { problem = "Couldn’t save the usage notice in Keychain." }
        }
    }
    func signOut(_ id:UUID,launch:Launchpad) {
        guard !working, !locked, includes(id) else { return }
        working = true
        message = nil
        problem = nil
        conceal()
        Task {
            defer { working = false }
            do {
                let verified = try await service.signOut(id)
                launch.forgetDrafts(for:[id])
                if verified { message = "Signed out of ChatGPT. The label is available for next time." }
                else { problem = "Signed out here. OpenAI didn’t confirm revocation. Disconnect AgentHub in ChatGPT settings." }
            } catch { problem = "Couldn’t clear this connection in Keychain. Check ChatGPT settings before trying again." }
            await refresh(id)
        }
    }
    func renew(_ id:UUID) {
        guard !working, !locked, includes(id) else { return }
        working = true
        problem = nil
        message = nil
        conceal()
        Task {
            defer { working = false }
            do {
                _ = try await service.renew(id)
                message = "Connection renewed."
            } catch { problem = (error as? LoginProblem)?.localizedDescription ?? LoginProblem.network.localizedDescription }
            await refresh(id)
            if connected(id) { return }
            message = nil
            if problem == nil { problem = "Check the saved connection and try again." }
        }
    }
}
