import Foundation

/// Delivery of a single catalogue blob. The registry may serve it directly,
/// or issue one temporary storage URL. That URL stays in this request only.
/// Never log or persist it, even on failure.
struct ModelDelivery {
    private static let storage = "dd20bb891979d25aebc8bec07b2b3bbc.r2.cloudflarestorage.com"
    private static let parameters:Set<String> = [
        "X-Amz-Algorithm","X-Amz-Credential","X-Amz-Date","X-Amz-Expires",
        "X-Amz-Signature","X-Amz-SignedHeaders"
    ]

    private let model:ModelProfile
    private var storageURL:URL?
    private var destination:URL { storageURL ?? model.url }
    var expectedHost:String { storageURL == nil ? ModelProfile.host : Self.storage }

    init(_ model:ModelProfile) { self.model = model }

    var request:URLRequest {
        var result = URLRequest(url:destination,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:60)
        result.httpMethod = "GET"
        result.httpShouldHandleCookies = false
        result.setValue("application/octet-stream",forHTTPHeaderField:"Accept")
        result.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
        return result
    }

    mutating func follow(_ response:HTTPURLResponse,proposal:URLRequest) -> URLRequest? {
        // Require the raw Location and URLSession's resolved URL to agree. Comparing
        // the complete prefix also excludes credentials, ports and path variants.
        guard storageURL == nil, response.statusCode == 307, response.url == model.url,
              proposal.httpMethod == "GET", proposal.httpBody == nil, proposal.httpBodyStream == nil,
              let raw = response.value(forHTTPHeaderField:"Location"), raw.utf8.count <= 4096,
              let url = proposal.url, url.absoluteString == raw,
              let parts = URLComponents(url:url,resolvingAgainstBaseURL:false),
              parts.scheme == "https", parts.host == Self.storage, parts.user == nil, parts.password == nil,
              parts.port == nil, parts.fragment == nil else { return nil }

        let digest = model.sha256
        let path = "/ollama/docker/registry/v2/blobs/sha256/\(digest.prefix(2))/\(digest)/data"
        guard raw.hasPrefix("https://" + Self.storage + path + "?"), parts.percentEncodedPath == path,
              let items = parts.percentEncodedQueryItems, items.count == Self.parameters.count,
              Set(items.map(\.name)) == Self.parameters,
              items.allSatisfy({ $0.value?.isEmpty == false }) else { return nil }

        // The storage service checks its signed fields. Rebuild the request so
        // headers inherited from a redirect proposal are never forwarded.
        storageURL = url
        return request
    }

    func accepts(_ response:URLResponse) -> Bool {
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.absoluteString == destination.absoluteString,
              http.expectedContentLength == Int64(model.size),
              http.value(forHTTPHeaderField:"Content-Range") == nil else { return false }
        if let encoding = http.value(forHTTPHeaderField:"Content-Encoding"), encoding.lowercased() != "identity" { return false }
        if let digest = http.value(forHTTPHeaderField:"Docker-Content-Digest"), digest != "sha256:" + model.sha256 { return false }
        return true
    }
}
