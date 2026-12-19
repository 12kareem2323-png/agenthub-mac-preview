import Foundation

struct TokenResult: Decodable, Sendable {
    let access_token:String
    let token_type:String
    let refresh_token,id_token,scope:String?
    let expires_in:Int
    func grant(replacing old:Credentials? = nil, now:Date = Date()) throws -> Credentials {
        let id = id_token ?? old?.idToken
        let renewable = refresh_token ?? old?.refresh
        guard let id, !id.isEmpty, token_type.lowercased() == "bearer",
              (1...31_536_000).contains(expires_in),
              (1...64_000).contains(access_token.utf8.count),
              access_token.utf8.allSatisfy({(33...126).contains($0)}),
              (renewable?.utf8.count ?? 1) > 0, (renewable?.utf8.count ?? 0) <= 64_000,
              (scope?.utf8.count ?? 0) <= 4096 else { throw LoginProblem.identity }
        let scopes = scope.map { Set($0.split(separator:" ").map(String.init)) } ?? old?.scopes ?? []
        return Credentials(idToken:id,access:access_token,refresh:renewable,
                           expires:now.addingTimeInterval(Double(expires_in)),scopes:scopes)
    }
}

protocol LoginNetwork: Sendable {
    func discover() async throws
    func exchange(_ values:[String:String]) async throws -> TokenResult
    func keys() async throws -> Data
    func revoke(client:String,refresh:String) async throws
}

final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session:URLSession,task:URLSessionTask,
                    willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,
                    completionHandler:@escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}

struct OpenAITransport: LoginNetwork {
    /// Only classify a machine-readable token endpoint error. Unknown payloads,
    /// error descriptions and infrastructure failures never invalidate credentials.
    static func rejection(_ body:Data,refresh:Bool) -> LoginProblem {
        struct Flat:Decodable { let error:String }
        struct Envelope:Decodable {
            struct Reason:Decodable { let code:String }
            let error:Reason
        }
        let decoder = JSONDecoder()
        let code = (try? decoder.decode(Flat.self,from:body).error)
            ?? (try? decoder.decode(Envelope.self,from:body).error.code)
        switch code {
        case "invalid_client": return .setup
        case "invalid_grant": return .expired
        case "invalid_refresh_token","token_expired","refresh_token_expired",
             "refresh_token_invalidated","refresh_token_reused":
            return refresh ? .expired : .denied
        default: return .denied
        }
    }

    private static let session:URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 25
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration:config,delegate:NoRedirect(),delegateQueue:nil)
    }()

    private func request(_ url:URL,params:[String:String]? = nil) async throws -> Data {
        guard [OpenAIEndpoints.config,OpenAIEndpoints.exchange,OpenAIEndpoints.keys,OpenAIEndpoints.revoke].contains(url),
              (url == OpenAIEndpoints.exchange || url == OpenAIEndpoints.revoke) == (params != nil)
        else { throw LoginProblem.setup }
        var req = URLRequest(url:url)
        req.setValue("application/json",forHTTPHeaderField:"Accept")
        req.setValue("no-store",forHTTPHeaderField:"Cache-Control")
        if let params {
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded",forHTTPHeaderField:"Content-Type")
            req.httpBody = Data(Authorization.form(params).utf8)
        }
        do {
            let (source,response) = try await Self.session.bytes(for:req)
            guard let http = response as? HTTPURLResponse, http.url == url, response.expectedContentLength <= 262_144
            else { throw LoginProblem.network }
            var data = Data()
            for try await byte in source {
                guard data.count < 262_144 else { throw LoginProblem.network }
                data.append(byte)
            }
            if http.statusCode == 400 || http.statusCode == 401 {
                guard url == OpenAIEndpoints.exchange else { throw LoginProblem.denied }
                throw Self.rejection(data,refresh:params?["grant_type"] == "refresh_token")
            }
            guard http.statusCode == 200 else { throw LoginProblem.network }
            return data
        } catch is CancellationError { throw CancellationError() }
        catch let issue as LoginProblem { throw issue }
        catch { throw LoginProblem.network }
    }

    func discover() async throws {
        let data = try await request(OpenAIEndpoints.config)
        guard let settings = try? JSONDecoder().decode(OpenAIEndpoints.Discovery.self,from:data) else { throw LoginProblem.setup }
        try settings.check()
    }
    func exchange(_ values:[String:String]) async throws -> TokenResult {
        let data = try await request(OpenAIEndpoints.exchange,params:values)
        guard let grant = try? JSONDecoder().decode(TokenResult.self,from:data) else { throw LoginProblem.identity }
        return grant
    }
    func keys() async throws -> Data { try await request(OpenAIEndpoints.keys) }
    func revoke(client:String,refresh:String) async throws {
        let result = try await request(OpenAIEndpoints.revoke,
            params:["client_id":client,"token":refresh,"token_type_hint":"refresh_token"])
        guard result.isEmpty else { throw LoginProblem.network }
    }
}
