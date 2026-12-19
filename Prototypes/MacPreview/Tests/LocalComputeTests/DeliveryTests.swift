import Foundation
import Testing
@testable import LocalCompute

/// Synthetic request parameters. No recorded signed URLs or credentials.
@Suite("Pinned model delivery")
struct DeliveryTests {
    let model = ModelProfile.catalogue[0]
    let host = "dd20bb891979d25aebc8bec07b2b3bbc.r2.cloudflarestorage.com"
    let query = "X-Amz-Algorithm=example&X-Amz-Credential=fixture%2Fscope&X-Amz-Date=test&X-Amz-Expires=120&X-Amz-Signature=example&X-Amz-SignedHeaders=host"
    var file:String { "/ollama/docker/registry/v2/blobs/sha256/7f/\(model.sha256)/data" }
    var target:String { "https://\(host)\(file)?\(query)" }

    func reply(_ url:URL,_ code:Int,location:String? = nil) -> HTTPURLResponse {
        var headers = ["Content-Length":String(model.size)]
        headers["Location"] = location
        return HTTPURLResponse(url:url,statusCode:code,httpVersion:"HTTP/1.1",headerFields:headers)!
    }

    @Test func followsOnlyTheSelectedBlobOnce() throws {
        var delivery = ModelDelivery(model)
        let url = try #require(URL(string:target))
        let redirect = reply(model.url,307,location:target)
        #expect(delivery.expectedHost == ModelProfile.host)
        #expect(!delivery.accepts(reply(url,200)))
        #expect(!delivery.accepts(redirect))
        var proposed = URLRequest(url:url)
        proposed.setValue("synthetic",forHTTPHeaderField:"Authorization")
        proposed.setValue("synthetic",forHTTPHeaderField:"Cookie")
        proposed.setValue("synthetic",forHTTPHeaderField:"Referer")
        let followed = delivery.follow(redirect,proposal:proposed)
        let clean = try #require(followed)
        #expect(clean.url == url && clean.httpMethod == "GET")
        #expect(clean.allHTTPHeaderFields == delivery.request.allHTTPHeaderFields)
        for key in ["Cookie","Authorization","Referer","Proxy-Authorization"] {
            #expect(clean.value(forHTTPHeaderField:key) == nil)
        }
        #expect(delivery.expectedHost == host)
        #expect(delivery.accepts(reply(url,200)))
        #expect(!delivery.accepts(reply(model.url,200)))
        #expect(!delivery.accepts(reply(url,206)))
        #expect(delivery.follow(redirect,proposal:proposed) == nil)
        #expect(delivery.follow(reply(url,307,location:target),proposal:proposed) == nil)
    }

    @Test func rejectsUnexpectedOriginPathAndParameters() throws {
        for address in [
            target.replacingOccurrences(of:"https:",with:"http:"),
            target.replacingOccurrences(of:host,with:"\(host).example.invalid"),
            target.replacingOccurrences(of:host,with:"sample@\(host)"),
            target.replacingOccurrences(of:host,with:"\(host):8443"),
            target.replacingOccurrences(of:"/7f/",with:"/7e/"),
            target.replacingOccurrences(of:model.sha256,with:ModelProfile.catalogue[1].sha256),
            target.replacingOccurrences(of:"/data?",with:"/another?"),
            target.replacingOccurrences(of:"/data?",with:"/data%2f?"),
            target+"#fragment",target+"&other=value",target+"&X-Amz-Date=extra",
            target.replacingOccurrences(of:"&X-Amz-Date=test",with:""),
            target.replacingOccurrences(of:"X-Amz-Signature=example",with:"X-Amz-Signature="),
            "https://\(host)\(file)",target+String(repeating:"a",count:8192)
        ] {
            var delivery = ModelDelivery(model)
            let url = try #require(URL(string:address))
            let next = delivery.follow(reply(model.url,307,location:address),proposal:URLRequest(url:url))
            #expect(next == nil)
            #expect(delivery.expectedHost == ModelProfile.host)
        }
    }

    @Test func rejectsNonRegistryOriginOrChangedProposal() throws {
        let url = try #require(URL(string:target))
        var delivery = ModelDelivery(model)
        let proposal = URLRequest(url:url)
        for status in [200,301,302,303,308] {
            #expect(delivery.follow(reply(model.url,status,location:target),proposal:proposal) == nil)
        }
        #expect(delivery.follow(reply(url,307,location:target),proposal:proposal) == nil)
        #expect(delivery.follow(reply(model.url,307,location:target+"x"),proposal:proposal) == nil)
        #expect(delivery.follow(reply(model.url,307),proposal:proposal) == nil)
        var changed = proposal
        changed.httpMethod = "POST"
        changed.httpBody = Data([42])
        #expect(delivery.follow(reply(model.url,307,location:target),proposal:changed) == nil)
        #expect(delivery.expectedHost == ModelProfile.host)
    }
}
