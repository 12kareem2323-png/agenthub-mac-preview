import Foundation

package enum ConnectionState: Sendable, Equatable {
    case local
    case signedOut
    case connected(plan:Bool,showNotice:Bool)
    case renew
    case locked
    package var summary:String {
        switch self {
        case .local: "Local label"
        case .signedOut: "Signed out"
        case .connected(let plan,_): plan ? "Connected · Plan authorised" : "Connected · No plan access"
        case .renew: "Renew sign-in"
        case .locked: "Check Keychain"
        }
    }
    package var hasSession:Bool {
        switch self { case .connected,.renew,.locked:true; default:false }
    }
    init(registration:Registration?,now:Date = Date()) {
        guard let registration else { self = .local; return }
        guard let tokens = registration.credentials else { self = .signedOut; return }
        guard tokens.expires > now else { self = .renew; return }
        self = .connected(plan:tokens.hasPermission,showNotice:tokens.hasPermission && !registration.planNoticeShown)
    }
}

/// Credential-free state for the UI. The expiry travels with the status so a
/// long-lived window can invalidate its badge without reading Keychain again.
package struct ConnectionReport:Sendable {
    private let initial:ConnectionState
    package let validUntil:Date?

    init(registration:Registration?) {
        initial = ConnectionState(registration:registration)
        if case .connected = initial { validUntil = registration?.credentials?.expires }
        else { validUntil = nil }
    }
    private init() {
        initial = .locked
        validUntil = nil
    }
    static let locked = ConnectionReport()
    package func status(at now:Date = Date()) -> ConnectionState {
        if let validUntil, now >= validUntil { return .renew }
        return initial
    }
}

package actor LoginService {
    private let vault:any LoginStorage
    private let network:any LoginNetwork
    private var busy = false
    package static let usage = URL(string:"https://chatgpt.com/settings/usage")!

    package init() { vault = TokenVault(); network = OpenAITransport() }
    init(vault:any LoginStorage,network:any LoginNetwork) { self.vault = vault; self.network = network }

    private func begin() throws -> LoginLock? {
        guard !busy else { throw LoginProblem.conflict }
        let lock = try vault.lock()
        busy = true
        return lock
    }

    private func saved(_ profile:UUID) throws -> Registration? {
        guard let host = try vault.currentHost(create:false) else {
            guard try vault.read(profile.uuidString) == nil else { throw LoginProblem.keychain }
            return nil
        }
        return try vault.lookup(profile:profile,host:host)
    }

    package func status(_ profile:UUID) -> ConnectionState {
        report(profile).status()
    }
    package func report(_ profile:UUID) -> ConnectionReport {
        do { return try ConnectionReport(registration:saved(profile)) }
        catch { return .locked }
    }

    /// Only the user-facing label and status reach the UI. A verified email is
    /// fetched exclusively for a short, user-initiated identity check.
    package func verifiedEmail(_ profile:UUID) throws -> String? {
        guard let row = try saved(profile), let grant = row.credentials, grant.expires > Date() else { return nil }
        return row.email
    }

    package func signIn(_ profile:UUID, open:@MainActor @Sendable (URL) -> Bool) async throws -> ConnectionState {
        let lock = try begin()
        defer { withExtendedLifetime(lock) {}; busy = false }
        try Task.checkCancellation()
        try await network.discover()
        try Task.checkCancellation()
        let existing = try saved(profile)
        guard let host = try vault.currentHost(create:true) else { throw LoginProblem.keychain }
        let (auth,callback) = try await Self.authorize(host:host,client:existing?.client,open:open)
        try Task.checkCancellation()
        return try await finish(profile:profile,auth:auth,callback:callback,existing:existing)
    }

    private static func authorize(host:UUID, client:String?, open:@MainActor @Sendable (URL) -> Bool) async throws
      -> (Authorization,Authorization.Return) {
        let listener = try Loopback()
        let auth = try Authorization(host:host,port:listener.port,client:client)
        let url = try auth.destination()
        try Task.checkCancellation()
        guard await open(url) else { throw LoginProblem.browser }
        let result = try await listener.wait(for:auth)
        return (auth,result)
    }

    // Preserve an issued registration on an interrupted initial exchange. No
    // profile becomes authenticated until its signed identity has been verified.
    func finish(profile:UUID,auth:Authorization,callback:Authorization.Return,existing:Registration?) async throws -> ConnectionState {
        try Task.checkCancellation()
        guard auth.client == existing?.client, existing?.profile == nil || existing?.profile == profile,
              existing == nil || existing?.host == auth.host,
              auth.client == nil || auth.client == callback.client else { throw LoginProblem.identity }
        let pending = existing ?? Registration(profile:profile,host:auth.host,client:callback.client)
        if existing == nil { try vault.commit(pending,prior:nil) }
        let response = try await network.exchange(auth.tokenParameters(callback))
        try Task.checkCancellation()
        let grants = try response.grant()
        let keys = try await network.keys()
        let identity = try Identity.verified(token:grants.idToken,keys:keys,client:pending.client,
                                            nonce:auth.nonce,expectedSubject:pending.subject)
        try Task.checkCancellation()
        var connected = pending
        connected.subject = identity.subject
        connected.email = identity.email
        connected.credentials = grants
        try vault.commit(connected,prior:pending)
        return ConnectionState(registration:connected)
    }

    package func acknowledge(_ profile:UUID) throws {
        let lock = try begin()
        defer { withExtendedLifetime(lock) {}; busy = false }
        guard let old = try saved(profile), let credentials = old.credentials,
              credentials.expires > Date(), credentials.hasPermission, !old.planNoticeShown else { return }
        var updated = old
        updated.planNoticeShown = true
        try vault.commit(updated,prior:old)
    }

    /// Renew only on request. One actor plus a process lock serialises a
    /// rotating refresh token. Never combine scopes or tokens from two accounts.
    package func renew(_ profile:UUID) async throws -> ConnectionState {
        let lock = try begin()
        defer { withExtendedLifetime(lock) {}; busy = false }
        guard let old = try saved(profile), let tokens = old.credentials, let refresh = tokens.refresh,
              let subject = old.subject else { throw LoginProblem.expired }
        try await network.discover()
        try Task.checkCancellation()
        let response:TokenResult
        do {
            response = try await network.exchange(["grant_type":"refresh_token","client_id":old.client,
                "refresh_token":refresh,"resource":OpenAIEndpoints.resource])
        } catch LoginProblem.expired {
            // Only a terminal rejection of this exact refresh token can retire
            // its credentials. Preserve the issued client and identity binding.
            try retireCredentials(old)
            throw LoginProblem.expired
        }
        var updated = old
        let grant = try response.grant(replacing:tokens)
        if let id = response.id_token {
            let keys = try await network.keys()
            let verified = try Identity.verified(token:id,keys:keys,client:old.client,nonce:nil,expectedSubject:subject)
            // A new identity token supersedes the previous email claim.
            updated.email = verified.email
        }
        updated.credentials = grant
        try vault.commit(updated,prior:old)
        return ConnectionState(registration:updated)
    }

    /// True means the provider confirmed revocation. Always report local-only
    /// sign-out if the revocation server could not be reached.
    package func signOut(_ profile:UUID) async throws -> Bool {
        let lock = try begin()
        defer { withExtendedLifetime(lock) {}; busy = false }
        guard let old = try saved(profile), let grant = old.credentials else { return true }
        var confirmed = false
        if let token = grant.refresh {
            for retry in 0..<3 {
                do {
                    if retry > 0 { try await Task.sleep(for:.milliseconds(250 * (1 << retry))) }
                    try await network.revoke(client:old.client,refresh:token)
                    confirmed = true
                    break
                } catch LoginProblem.network { continue }
                catch { break }
            }
        }
        try retireCredentials(old)
        return confirmed
    }

    private func retireCredentials(_ old:Registration) throws {
        var cleared = old
        cleared.credentials = nil
        cleared.email = nil
        try vault.commit(cleared,prior:old)
    }

    #if PREVIEW_QA
    package func verifyFixture() async throws -> Bool {
        try await network.discover()
        let keys = try await network.keys()
        let socket = try Loopback()
        return try !keys.isEmpty && socket.port > 0 && TokenVault().roundTripFixture()
    }
    #endif
}
