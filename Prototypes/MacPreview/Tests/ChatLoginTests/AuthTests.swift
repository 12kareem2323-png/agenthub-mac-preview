import Testing
import Foundation
import Security
import CryptoKit
@testable import ChatLogin

@Suite("Browser sign-in")
struct AuthTests {
    @Test func firstAndReturning() throws {
        let host = UUID()
        let attempt = try Authorization(host:host,port:14444)
        let url = try attempt.destination()
        let query = Dictionary(uniqueKeysWithValues:URLComponents(url:url,resolvingAgainstBaseURL:false)!.queryItems!.map { ($0.name,$0.value!) })
        #expect(url.host == "auth.openai.com" && url.scheme == "https")
        #expect(query["client_id"] == "dynamic_agent_client" && query["agent_name_hint"] == "AgentHub")
        #expect(query["code_challenge_method"] == "S256" && query["code_challenge"] == Data(SHA256.hash(data:Data(attempt.verifier.utf8))).web64)
        #expect(query["redirect_uri"] == "http://127.0.0.1:14444/auth/callback")
        #expect(attempt.verifier.count == 43 && !url.absoluteString.contains(attempt.verifier))
        #expect(attempt.nonce != attempt.state && attempt.nonce != attempt.verifier)
        let back = "/auth/callback?state=" + attempt.state + "&client_id=oaiapp_sample&code=abc%2Bdef"
        let result = try attempt.callback(back)
        #expect(attempt.tokenParameters(result)["client_id"] == "oaiapp_sample")
        #expect(attempt.tokenParameters(result)["code"] == "abc+def")
        #expect(Authorization.form(["k":"a&b+%"]) == "k=a%26b%2B%25")
        let again = try Authorization(host:host,port:54321,client:result.client)
        #expect(again.nonce != attempt.nonce && again.state != attempt.state)
        let destination = try again.destination().absoluteString
        #expect(!destination.contains("agent_name_hint") && !destination.contains("id_token"))
        #expect(try again.callback("/auth/callback?state=\(again.state)&code=abc").client == result.client)
        #expect(throws:LoginProblem.callback) { try again.callback("/auth/callback?state=\(again.state)&code=abc&client_id=other") }
    }
    @Test func rejectMissingWrongOrRepeatedFields() throws {
        let auth = try Authorization(host:UUID(),port:12345)
        let good = "/auth/callback?state=\(auth.state)&code=abc"
        for path in [good,good+"&client_id=dynamic_agent_client",good+"&client_id=valid&state=again",good+"&client_id=a&%63ode=foo",good+"&client_id=x#fragment",
                     good+"&client_id=oaiapp_a&iss=https://example.com","/callback?state=\(auth.state)&client_id=test&code=abc",
                     "/auth/callback?state=wrong&client_id=test&code=abc",good+"&client_id=" + String(repeating:"b",count:8400)] {
            #expect(throws:LoginProblem.callback) { try auth.callback(path) }
        }
        #expect(throws:LoginProblem.denied) { try auth.callback("/auth/callback?state=\(auth.state)&error=access_denied") }
        #expect(throws:LoginProblem.callback) { try auth.callback("/auth/callback?state=bad&error=access_denied") }
    }
    @Test func localRequestsOnly() throws {
        func request(_ host:String = "127.0.0.1:4567",_ verb:String = "GET",_ extra:String = "") -> Data {
            Data("\(verb) /auth/callback?state=test HTTP/1.1\r\nHost: \(host)\r\n\(extra)\r\n".utf8)
        }
        #expect(try Loopback.target(request(),port:4567) == "/auth/callback?state=test")
        for invalid in [request("localhost:4567"),request("192.0.2.1"),request("127.0.0.1:4568"),request("127.0.0.1:4567","POST"),
                        request("127.0.0.1:4567","GET","Host: 127.0.0.1:4567\r\n"),request("127.0.0.1:4567","GET","Transfer-Encoding: chunked\r\n"),
                        request()+Data("body".utf8),Data(repeating:77,count:17000)] {
            #expect(throws:LoginProblem.callback) { try Loopback.target(invalid,port:4567) }
        }
    }
    @Test func liveLoopbackAndRejectedAttempt() async throws {
        let listener = try Loopback()
        let auth = try Authorization(host:UUID(),port:listener.port)
        let waiter = Task { try await listener.wait(for:auth,limit:.seconds(5)) }
        let session = URLSession(configuration:.ephemeral)
        let (bad,invalid) = try await session.data(from:URL(string:auth.redirect + "?code=wrong&state=wrong&client_id=fake")!)
        #expect((invalid as? HTTPURLResponse)?.statusCode == 400 && !String(decoding:bad,as:UTF8.self).contains("wrong"))
        let (body,ok) = try await session.data(from:URL(string:auth.redirect + "?code=sample123&state=\(auth.state)&client_id=sample_xyz")!)
        #expect((ok as? HTTPURLResponse)?.statusCode == 200)
        #expect((ok as? HTTPURLResponse)?.value(forHTTPHeaderField:"Cache-Control") == "no-store")
        #expect(!String(decoding:body,as:UTF8.self).contains("sample123"))
        #expect(try await waiter.value.client == "sample_xyz")
    }
    @Test func cancellationAndTimeout() async throws {
        let listener = try Loopback()
        let auth = try Authorization(host:UUID(),port:listener.port)
        await #expect(throws:LoginProblem.timeout) { try await listener.wait(for:auth,limit:.milliseconds(10)) }
        let waiter = Task { try await listener.wait(for:auth) }
        waiter.cancel()
        await #expect(throws:CancellationError.self) { try await waiter.value }
    }
    @Test func onlyDocumentedRefreshErrorsEndASession() throws {
        let codes = ["invalid_grant","invalid_refresh_token","token_expired","refresh_token_expired",
                     "refresh_token_invalidated","refresh_token_reused"]
        for code in codes {
            let data = try JSONSerialization.data(withJSONObject:["error":code,"extra":6] as [String:Any])
            #expect(OpenAITransport.rejection(data,refresh:true) == .expired)
            let wrapped = try JSONSerialization.data(withJSONObject:["error":["code":code]])
            #expect(OpenAITransport.rejection(wrapped,refresh:true) == .expired)
        }
        #expect(OpenAITransport.rejection(Data(#"{"error":"invalid_client"}"#.utf8),refresh:true) == .setup)
        #expect(OpenAITransport.rejection(Data(#"{"error":"server_error","message":"invalid_grant"}"#.utf8),refresh:true) == .denied)
        #expect(OpenAITransport.rejection(Data(#"{"error":"refresh_token_reused"}"#.utf8),refresh:false) == .denied)
        #expect(OpenAITransport.rejection(Data("invalid_grant".utf8),refresh:true) == .denied)
    }
    @Test func discoveryRejectsEndpointChange() throws {
        let payload:[String:Any] = [
            "issuer":OpenAIEndpoints.issuer,"authorization_endpoint":OpenAIEndpoints.authorize.absoluteString,
            "token_endpoint":"https://example.com/token","revocation_endpoint":OpenAIEndpoints.revoke.absoluteString,
            "jwks_uri":OpenAIEndpoints.keys.absoluteString,"id_token_signing_alg_values_supported":["RS256"],"code_challenge_methods_supported":["S256"]
        ]
        let decoded = try JSONDecoder().decode(OpenAIEndpoints.Discovery.self,from:JSONSerialization.data(withJSONObject:payload))
        #expect(throws:LoginProblem.setup) { try decoded.check() }
    }
}
