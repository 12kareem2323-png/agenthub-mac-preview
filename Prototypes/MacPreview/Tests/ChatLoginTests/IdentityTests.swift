import Foundation
import Testing
import Security
import os
@testable import ChatLogin

/// Generated in process, never a real user identity or a persisted key.
private struct Issuer {
    let key:SecKey
    let keys:Data

    init() throws {
        let attrs:[String:Any] = [kSecAttrKeyType as String:kSecAttrKeyTypeRSA,kSecAttrKeySizeInBits as String:2048,
                                  kSecAttrIsPermanent as String:false]
        guard let key = SecKeyCreateRandomKey(attrs as CFDictionary,nil),
              let pub = SecKeyCopyPublicKey(key),
              let der = SecKeyCopyExternalRepresentation(pub,nil) as? Data, der.count == 270,
              der.prefix(9) == Data([48,130,1,10,2,130,1,1,0]) else { throw LoginProblem.setup }
        self.key = key
        keys = try JSONSerialization.data(withJSONObject:["keys":[["kty":"RSA","alg":"RS256","use":"sig","kid":"fixture",
                                                                   "n":der.subdata(in:9..<265).web64,"e":"AQAB"]]])
    }
    func token(_ auth:Authorization, _ overrides:[String:Any] = [:], alg:String = "RS256") throws -> String {
        let now = Int(Date().timeIntervalSince1970)
        var claims:[String:Any] = ["iss":OpenAIEndpoints.issuer,"sub":"local-user","aud":"sample-issued","exp":now+600,"iat":now-1,
                                   "nonce":auth.nonce,"email":"demo@example.org","email_verified":true]
        claims.merge(overrides) { _,new in new }
        let head = try JSONSerialization.data(withJSONObject:["alg":alg,"kid":"fixture"]).web64
        let body = try JSONSerialization.data(withJSONObject:claims).web64
        let signed = head + "." + body
        guard let signature = SecKeyCreateSignature(key,.rsaSignatureMessagePKCS1v15SHA256,Data(signed.utf8) as CFData,nil)
        else { throw LoginProblem.setup }
        return signed + "." + (signature as Data).web64
    }
}

private final class Memory:LoginStorage,Sendable {
    let state = OSAllocatedUnfairLock(initialState:[String:Data]())
    func lock() throws -> LoginLock? { nil }
    func read(_ key:String) throws -> Data? { state.withLock { $0[key] } }
    func save(_ data:Data,key:String,replacing:Bool) throws {
        try state.withLock {
            guard ($0[key] != nil) == replacing else { throw LoginProblem.conflict }
            $0[key] = data
        }
    }
}

private actor FixtureNetwork:LoginNetwork {
    var identity:String
    let publicKeys:Data
    var offline = false
    var revocations = 0
    private var refreshAction:(@Sendable () throws -> Void)?
    private var replacementID:String?
    init(identity:String,keys:Data) { self.identity = identity; publicKeys = keys }
    func configure(_ value:String,offline:Bool = false) { identity = value; self.offline = offline }
    func configureRenewal(id:String? = nil,action:(@Sendable () throws -> Void)? = nil) {
        replacementID = id
        refreshAction = action
    }
    func discover() {}
    func keys() -> Data { publicKeys }
    func exchange(_ values:[String:String]) throws -> TokenResult {
        if values["client_id"] != "sample-issued" { throw LoginProblem.identity }
        let renewing = values["grant_type"] == "refresh_token"
        if renewing && (values["scope"] != nil || values["refresh_token"] != "renewable-example") { throw LoginProblem.identity }
        if renewing { try refreshAction?() }
        return TokenResult(access_token:renewing ? "rotated" : "sample",token_type:"Bearer",
                           refresh_token:renewing ? "renewed-example" : "renewable-example",
                           id_token:renewing ? replacementID : identity,scope:renewing ? nil : OpenAIEndpoints.scopes,expires_in:3600)
    }
    func revoke(client:String,refresh:String) throws {
        revocations += 1
        guard client == "sample-issued" && !refresh.isEmpty && !offline else { throw LoginProblem.network }
    }
}

@Suite("Verified accounts and rotating sessions")
struct IdentityTests {
    @Test func appleSignatureAndClaims() throws {
        let issuer = try Issuer()
        let auth = try Authorization(host:UUID(),port:44444)
        let valid = try issuer.token(auth)
        func check(_ token:String) throws -> Identity {
            try Identity.verified(token:token,keys:issuer.keys,client:"sample-issued",nonce:auth.nonce)
        }
        #expect(try check(valid).email == "demo@example.org")
        #expect(try check(issuer.token(auth,["email_verified":false])).email == nil)
        #expect(throws:LoginProblem.identity) { try check(valid+"AA") }
        #expect(throws:LoginProblem.identity) { try check(issuer.token(auth,alg:"none")) }
        #expect(throws:LoginProblem.identity) { try check(issuer.token(auth,alg:"HS256")) }
        for bad:[String:Any] in [["aud":"other"],["nonce":"another"],["iss":"https://example.org"],
                                 ["exp":10],["nbf":4_000_000_000],["azp":"other"],["sub":""],
                                 ["aud":["sample-issued","other"]],["iat":5_000_000_000]] {
            let token = try issuer.token(auth,bad)
            #expect(throws:LoginProblem.identity) { try check(token) }
        }
        let wrongKey = try Issuer().token(auth)
        #expect(throws:LoginProblem.identity) { try check(wrongKey) }
    }
    @Test func twoConnectionsAndSignOut() async throws {
        let store = Memory()
        let host = try #require(try store.currentHost(create:true))
        let first = UUID(), second = UUID()
        let auth = try Authorization(host:host,port:4444)
        let issuer = try Issuer()
        let client = "sample-issued"
        let response = Authorization.Return(client:client,code:"code")
        let transport = try FixtureNetwork(identity:issuer.token(auth),keys:issuer.keys)
        let api = LoginService(vault:store,network:transport)
        #expect(await api.status(first) == .local)
        let signed = try await api.finish(profile:first,auth:auth,callback:response,existing:nil)
        #expect(signed == .connected(plan:true,showNotice:true))
        try await api.acknowledge(first)
        #expect(try await api.renew(first) == .connected(plan:true,showNotice:false))
        let saved = try #require(try store.lookup(profile:first,host:host))
        #expect(saved.credentials?.refresh == "renewed-example")
        #expect(saved.credentials?.access == "rotated")
        #expect(await api.status(second) == .local)
        let returning = try Authorization(host:host,port:5555,client:client)
        await transport.configure(try issuer.token(returning,["sub":"another-person"]))
        await #expect(throws:LoginProblem.identity) {
            try await api.finish(profile:first,auth:returning,callback:response,existing:saved)
        }
        #expect(try store.lookup(profile:first,host:host) == saved)
        #expect(try await api.signOut(first))
        let after = try #require(try store.lookup(profile:first,host:host))
        #expect(after.subject == "local-user" && after.client == client)
        #expect(after.credentials == nil && after.email == nil)
        #expect(await api.status(first) == .signedOut)
        #expect(try store.currentHost(create:false) == host)
    }
    @Test func offlineRevocationStopsLocalAccess() async throws {
        let store = Memory()
        let profile = UUID()
        let host = try #require(try store.currentHost(create:true))
        let auth = try Authorization(host:host,port:4431)
        let issuer = try Issuer()
        let transport = try FixtureNetwork(identity:issuer.token(auth),keys:issuer.keys)
        let api = LoginService(vault:store,network:transport)
        _ = try await api.finish(profile:profile,auth:auth,callback:.init(client:"sample-issued",code:"test"),existing:nil)
        await transport.configure("",offline:true)
        #expect(try await api.signOut(profile) == false)
        #expect(await transport.revocations == 3)
        #expect(try store.lookup(profile:profile,host:host)?.credentials == nil)
    }
    @Test func badIdentityRetainsOnlyPendingRegistration() async throws {
        let storage = Memory()
        let user = UUID()
        let host = try #require(try storage.currentHost(create:true))
        let attempt = try Authorization(host:host,port:9000)
        let network = FixtureNetwork(identity:"invalid",keys:Data())
        let login = LoginService(vault:storage,network:network)
        await #expect(throws:LoginProblem.identity) {
            try await login.finish(profile:user,auth:attempt,callback:.init(client:"sample-issued",code:"code"),existing:nil)
        }
        let value = try #require(try storage.lookup(profile:user,host:host))
        #expect(value.credentials == nil && value.subject == nil && value.client == "sample-issued")
        #expect(throws:LoginProblem.keychain) { try value.check(profile:UUID(),host:host) }
    }
    private func fixtureSession(expired:Bool = false) throws -> (Memory,Registration,FixtureNetwork,LoginService) {
        let store = Memory()
        let host = try #require(try store.currentHost(create:true))
        let grant = Credentials(idToken:"fixture",access:"sample",refresh:"renewable-example",
                                expires:Date().addingTimeInterval(expired ? -60 : 3600),
                                scopes:[OpenAIEndpoints.permission,"resource.invoke"])
        let saved = Registration(profile:UUID(),host:host,client:"sample-issued",subject:"local-user",
                                 email:"demo@example.org",credentials:grant)
        try store.commit(saved,prior:nil)
        let network = FixtureNetwork(identity:"fixture",keys:Data())
        return (store,saved,network,LoginService(vault:store,network:network))
    }
    @Test func staleHostAndCancelledCallbacksLeaveSavedIdentityAlone() async throws {
        let (store,first,_,service) = try fixtureSession()
        let callback = Authorization.Return(client:first.client,code:"sample")
        let foreign = try Authorization(host:UUID(),port:4555,client:first.client)
        await #expect(throws:LoginProblem.identity) {
            try await service.finish(profile:first.profile,auth:foreign,callback:callback,existing:first)
        }
        let fresh = try Authorization(host:first.host,port:4545,client:first.client)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.finish(profile:first.profile,auth:fresh,callback:callback,existing:first)
        }
        await #expect(throws:CancellationError.self) { try await cancelled.value }
        #expect(try store.lookup(profile:first.profile,host:first.host) == first)
    }
    @Test func cachedStatusExpiresWithoutASecondKeychainRead() async throws {
        let (_,first,_,service) = try fixtureSession()
        let validUntil = try #require(first.credentials?.expires)
        let report = await service.report(first.profile)
        #expect(report.status(at:validUntil.addingTimeInterval(-1)) == .connected(plan:true,showNotice:true))
        #expect(report.status(at:validUntil) == .renew)
        #expect(report.status(at:validUntil.addingTimeInterval(1)) == .renew)
        let local = await service.report(UUID())
        #expect(local.validUntil == nil && local.status(at:validUntil) == .local)
    }
    @Test func terminalRefreshClearsOnlyUnusableCredentials() async throws {
        let (store,first,network,service) = try fixtureSession(expired:true)
        let other = Registration(profile:UUID(),host:first.host,client:"other",subject:"sample",credentials:first.credentials)
        try store.commit(other,prior:nil)
        await network.configureRenewal { throw LoginProblem.expired }
        await #expect(throws:LoginProblem.expired) { try await service.renew(first.profile) }
        let result = try #require(try store.lookup(profile:first.profile,host:first.host))
        #expect(result.email == nil && result.credentials == nil)
        #expect(result.client == first.client && result.subject == first.subject)
        #expect(try store.lookup(profile:other.profile,host:first.host) == other)
        #expect(await service.status(first.profile) == .signedOut)
    }
    @Test func temporaryOrUnclassifiedFailurePreservesSession() async throws {
        let (store,first,network,service) = try fixtureSession()
        for issue in [LoginProblem.network,.setup,.denied,.identity] {
            await network.configureRenewal { throw issue }
            await #expect(throws:issue) { try await service.renew(first.profile) }
            #expect(try store.lookup(profile:first.profile,host:first.host) == first)
        }
    }
    @Test func lateRefreshFailureCannotRemoveNewerSession() async throws {
        let (store,first,network,service) = try fixtureSession()
        let newer = Registration(profile:first.profile,host:first.host,client:first.client,subject:first.subject,
                                 email:first.email,credentials:first.credentials,planNoticeShown:true)
        await network.configureRenewal {
            try store.commit(newer,prior:first)
            throw LoginProblem.expired
        }
        await #expect(throws:LoginProblem.conflict) { try await service.renew(first.profile) }
        #expect(try store.lookup(profile:first.profile,host:first.host) == newer)
    }
    @Test func expiredOrUnverifiedEmailIsNotDisplayed() async throws {
        let (store,first,_,service) = try fixtureSession(expired:true)
        #expect(try await service.verifiedEmail(first.profile) == nil)
        let issuer = try Issuer()
        let authorization = try Authorization(host:first.host,port:4433,client:first.client)
        let network = FixtureNetwork(identity:"fixture",keys:issuer.keys)
        await network.configureRenewal(id:try issuer.token(authorization,["email_verified":false]))
        let renewal = LoginService(vault:store,network:network)
        _ = try await renewal.renew(first.profile)
        #expect(try await renewal.verifiedEmail(first.profile) == nil)
    }
    @Test func missingPermissionDoesNotAuthorizeUsage() throws {
        let response = TokenResult(access_token:"sample",token_type:"Bearer",refresh_token:nil,id_token:"fixture",scope:"openid email",expires_in:60)
        #expect(try !response.grant().hasPermission)
        #expect(throws:LoginProblem.setup) { try Authorization(host:UUID(),port:8080,client:"dynamic_agent_client") }
    }
}
