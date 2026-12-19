import Foundation
import Security
import CryptoKit

package enum LoginProblem: Error, LocalizedError, Equatable {
    case setup, keychain, callback, denied, timeout, browser, network, identity, expired, conflict, grant, cancelled
    package var errorDescription: String? {
        switch self {
        case .setup: "The OpenAI sign-in settings couldn’t be verified. Please try again later."
        case .keychain: "AgentHub couldn’t use your Mac Keychain. Unlock it and retry. There’s no file fallback."
        case .callback: "AgentHub couldn’t verify the browser response. Start a new sign-in."
        case .denied: "Permission wasn’t granted. Your previous account is unchanged."
        case .timeout: "Sign-in expired. Start again when you’re ready."
        case .browser: "The browser couldn’t open. Check your default browser and try again."
        case .network: "Couldn’t reach OpenAI. Check your connection and try again."
        case .identity: "The signed identity didn’t match. Check the account in the browser or add a separate account."
        case .expired: "This sign-in needs to be renewed. Choose Continue with ChatGPT again."
        case .conflict: "An account change is already in progress. Finish or cancel that change first."
        case .grant: "This connection doesn’t have ChatGPT plan access. Check eligibility and permissions in ChatGPT."
        case .cancelled: "Sign-in cancelled. Your previous account is unchanged."
        }
    }
}

extension Data {
    var web64: String {
        base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_")
            .replacingOccurrences(of:"=",with:"")
    }
    init?(web64 value:String) {
        guard !value.isEmpty, value.utf8.count <= 65_536, value.utf8.allSatisfy(isSafeByte) else { return nil }
        let raw = value.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        let padded = raw + String(repeating:"=",count:(4-raw.utf8.count%4)%4)
        guard let data = Data(base64Encoded:padded), data.web64 == value else { return nil }
        self = data
    }
}
private func isSafeByte(_ b:UInt8) -> Bool {
    (65...90).contains(b) || (97...122).contains(b) || (48...57).contains(b) || b == 45 || b == 95
}

enum OpenAIEndpoints {
    static let issuer = "https://auth.openai.com"
    static let config = URL(string:issuer + "/.well-known/openid-configuration")!
    static let authorize = URL(string:issuer + "/api/accounts/authorize")!
    static let keys = URL(string:issuer + "/.well-known/jwks.json")!
    static let exchange = URL(string:issuer + "/api/accounts/oauth/token")!
    static let revoke = URL(string:issuer + "/api/accounts/oauth/revoke")!
    static let resource = "https://api.openai.com/v1"
    static let initial = "dynamic_agent_client"
    static let permission = "chatgpt.tokens.use.direct"
    static let scopes = "openid profile email offline_access resource.invoke " + permission

    struct Discovery: Decodable {
        let issuer, authorization_endpoint, token_endpoint, revocation_endpoint, jwks_uri:String
        let id_token_signing_alg_values_supported, code_challenge_methods_supported:[String]
        func check() throws {
            guard issuer == OpenAIEndpoints.issuer,
                  authorization_endpoint == authorize.absoluteString,
                  token_endpoint == exchange.absoluteString,
                  revocation_endpoint == revoke.absoluteString, jwks_uri == keys.absoluteString,
                  id_token_signing_alg_values_supported.contains("RS256"),
                  code_challenge_methods_supported.contains("S256") else { throw LoginProblem.setup }
        }
    }
}

struct Authorization: Sendable {
    let host:UUID
    let port:UInt16
    let client:String?
    let state,nonce,verifier:String
    var challenge:String { Data(SHA256.hash(data:Data(verifier.utf8))).web64 }
    var redirect:String { "http://127.0.0.1:\(port)/auth/callback" }
    init(host:UUID,port:UInt16,client:String? = nil) throws {
        guard port > 0, client.map(Self.issued) ?? true else { throw LoginProblem.setup }
        self.host = host
        self.port = port
        self.client = client
        func random() throws -> String {
            var buffer = [UInt8](repeating:0,count:32)
            guard SecRandomCopyBytes(kSecRandomDefault,buffer.count,&buffer) == errSecSuccess else { throw LoginProblem.setup }
            return Data(buffer).web64
        }
        state = try random()
        nonce = try random()
        verifier = try random()
    }
    static func issued(_ id:String) -> Bool {
        (1...256).contains(id.utf8.count) && id != OpenAIEndpoints.initial && id.utf8.allSatisfy(isSafeByte)
    }

    func destination() throws -> URL {
        guard var uri = URLComponents(url:OpenAIEndpoints.authorize,resolvingAgainstBaseURL:false) else { throw LoginProblem.setup }
        var items = ["client_id":client ?? OpenAIEndpoints.initial,
                     "ext_agent_host_id":"urn:uuid:" + host.uuidString.lowercased(),
                     "response_type":"code","redirect_uri":redirect,"scope":OpenAIEndpoints.scopes,
                     "resource":OpenAIEndpoints.resource,"state":state,"nonce":nonce,
                     "code_challenge_method":"S256","code_challenge":challenge]
        // No token or login hint in browser history. Reauthorization uses the account selector.
        if client == nil { items["agent_name_hint"] = "AgentHub" }
        uri.percentEncodedQuery = Self.form(items)
        guard let url = uri.url else { throw LoginProblem.setup }
        return url
    }
    static func form(_ items:[String:String]) -> String {
        let safe = CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return items.keys.sorted().map { key in
            key + "=" + (items[key]?.addingPercentEncoding(withAllowedCharacters:safe) ?? "")
        }.joined(separator:"&")
    }
    func tokenParameters(_ result:Return) -> [String:String] {
        ["grant_type":"authorization_code","client_id":result.client,"code":result.code,
         "code_verifier":verifier,"redirect_uri":redirect,"resource":OpenAIEndpoints.resource]
    }
    struct Return: Sendable {
        let client,code:String
    }
    func callback(_ target:String) throws -> Return {
        guard target.utf8.count <= 8192, target.hasPrefix("/auth/callback?"), !target.contains("#"),
              !target.contains("\\"),
              let uri = URLComponents(string:target), uri.path == "/auth/callback",
              let items = uri.queryItems, items.count <= 20 else { throw LoginProblem.callback }
        var values = [String:String]()
        for item in items {
            guard let value = item.value, values[item.name] == nil, !value.contains(where:\.isNewline)
            else { throw LoginProblem.callback }
            values[item.name] = value
        }
        guard values["state"] == state, (values["iss"] ?? OpenAIEndpoints.issuer) == OpenAIEndpoints.issuer else {
            throw LoginProblem.callback
        }
        guard values["error"] == nil else { throw LoginProblem.denied }
        guard let cid = values["client_id"] ?? client, Self.issued(cid),
              client == nil || client == cid, let code = values["code"], (1...4096).contains(code.utf8.count),
              code.utf8.allSatisfy({ (33...126).contains($0) }) else { throw LoginProblem.callback }
        return Return(client:cid,code:code)
    }
}
