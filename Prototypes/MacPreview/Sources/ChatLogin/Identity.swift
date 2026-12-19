import CryptoKit
import Foundation
import Security

/// Signed-in identity comes from a verified ID token only. Never decode or
/// trust the opaque access token, nor fetch keys from a JWT-supplied URL.
struct Identity: Sendable, Equatable {
    let subject:String
    let email:String?

    private struct Header: Decodable {
        let kid,alg:String
        let crit:[String]?
        let jku,x5u:String?
    }
    private struct Claims: Decodable {
        let iss,sub:String
        let exp,iat:Double
        let nbf:Double?
        let nonce,azp,email:String?
        let email_verified:Bool?
        let aud:Audience
    }
    private struct Audience: Decodable {
        let ids:[String]
        init(from decoder:Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let id = try? value.decode(String.self) { ids = [id] }
            else { ids = try value.decode([String].self) }
        }
    }
    private struct JWKS: Decodable {
        struct Key: Decodable {
            let kid,kty:String
            let use,alg,n,e:String?
        }
        let keys:[Key]
    }

    static func verified(token:String, keys:Data, client:String, nonce:String?,
                         expectedSubject:String? = nil, now:Date = Date()) throws -> Self {
        guard token.utf8.count <= 64_000, keys.count <= 262_144, Authorization.issued(client) else { throw LoginProblem.identity }
        let segments = token.split(separator:".",omittingEmptySubsequences:false).map(String.init)
        let decoder = JSONDecoder()
        guard segments.count == 3, let head = Data(web64:segments[0]), let body = Data(web64:segments[1]),
              let sig = Data(web64:segments[2]), let header = try? decoder.decode(Header.self,from:head),
              !header.kid.isEmpty, header.alg == "RS256", header.crit == nil, header.jku == nil, header.x5u == nil,
              let list = try? decoder.decode(JWKS.self,from:keys), list.keys.count <= 128
        else { throw LoginProblem.identity }
        let matching = list.keys.filter { $0.kid == header.kid }
        guard matching.count == 1, let jwk = matching.first, jwk.kty == "RSA",
              (jwk.alg ?? "RS256") == "RS256", (jwk.use ?? "sig") == "sig",
              let n = jwk.n.flatMap(Data.init(web64:)), let e = jwk.e.flatMap(Data.init(web64:)),
              (256...512).contains(n.count), n.first! >= 128, sig.count == n.count, e == Data([1,0,1])
        else { throw LoginProblem.identity }

        // SecKey takes a PKCS#1 RSAPublicKey. The platform performs the signature check.
        func der(_ tag:UInt8, _ value:Data) -> Data {
            let length = value.count
            let size:[UInt8] = length < 128 ? [UInt8(length)] :
                (length < 256 ? [0x81,UInt8(length)] : [0x82,UInt8(length >> 8),UInt8(length & 255)])
            return Data([tag] + size) + value
        }
        let publicBytes = der(0x30,der(0x02,Data([0])+n) + der(0x02,e))
        let attributes = [kSecAttrKeyType:kSecAttrKeyTypeRSA, kSecAttrKeyClass:kSecAttrKeyClassPublic] as CFDictionary
        let signed = Data((segments[0]+"."+segments[1]).utf8)
        guard let key = SecKeyCreateWithData(publicBytes as CFData,attributes,nil),
              SecKeyVerifySignature(key,.rsaSignatureMessagePKCS1v15SHA256,signed as CFData,sig as CFData,nil),
              let claims = try? decoder.decode(Claims.self,from:body) else { throw LoginProblem.identity }
        let clock = now.timeIntervalSince1970
        guard claims.iss == OpenAIEndpoints.issuer, claims.aud.ids.contains(client),
              claims.aud.ids.count == 1 || claims.azp == client, (claims.azp ?? client) == client,
              claims.exp > clock, claims.exp > claims.iat, claims.iat <= clock + 60, (claims.nbf ?? 0) <= clock + 60,
              (1...512).contains(claims.sub.utf8.count), claims.sub.utf8.allSatisfy({(33...126).contains($0)}),
              nonce == nil || nonce == claims.nonce, nonce != nil || expectedSubject != nil,
              expectedSubject == nil || expectedSubject == claims.sub else { throw LoginProblem.identity }
        let email = claims.email.flatMap { candidate in
            claims.email_verified == true && candidate.utf8.count <= 254 && candidate.contains("@") &&
            candidate.utf8.allSatisfy({(33...126).contains($0)}) ? candidate : nil
        }
        return Identity(subject:claims.sub,email:email)
    }
}
