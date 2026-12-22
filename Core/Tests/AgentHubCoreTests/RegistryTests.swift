import Foundation
import Testing
import AgentHubCatalog
@testable import AgentHubCore

struct RegistryTests {
    private func data(_ file: String) throws -> Data {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: folder.appendingPathComponent("Registry").appendingPathComponent(file))
    }

    @Test func bundleMatchesTheReviewedSourceAndAllLocationVectors() throws {
        struct Cases: Decodable {
            struct Location: Decodable {
                let scope: Scope
                let path: String
                let expected: [String]
            }
            let cases: [Location]
        }
        let catalogue = try AgentHubCatalog.bundled()
        #expect(try AgentHubCatalog.defaultBytes() == data("tools.v1.json"))
        #expect(catalogue.tools.count == 8)
        let samples = try JSONDecoder().decode(Cases.self, from: data("scenarios.json")).cases
        #expect(samples.count == 25)
        for sample in samples {
            #expect(catalogue.matches(sample.path, in: sample.scope).map(\.id) == sample.expected)
        }
        for unsafe in ["/AGENTS.md", "./AGENTS.md", "x/../AGENTS.md", ".claude/rules//test.md",
                       ".claude/rules/../test.md", ".cursor/rules/\\a.mdc", "agents.md"] {
            #expect(catalogue.matches(unsafe, in: .project).isEmpty)
        }
        #expect(catalogue.matches(".claude/rules/base.md", in: .project).map(\.id) == ["claude-code"])
        #expect(catalogue.matches(".claude.json", in: .home).first?.access == .presence)
    }

    private func replacing(_ input: Any, path: ArraySlice<Any>, value: Any) throws -> Any {
        guard let first = path.first else { return value }
        if let name = first as? String {
            var dictionary = try #require(input as? [String: Any])
            dictionary[name] = try replacing(dictionary[name] ?? NSNull(), path: path.dropFirst(), value: value)
            return dictionary
        }
        var list = try #require(input as? [Any])
        let index = try #require(first as? Int)
        list[index] = try replacing(list[index], path: path.dropFirst(), value: value)
        return list
    }

    @Test func allInvalidRegistryVectors() throws {
        let original = try JSONSerialization.jsonObject(with: data("tools.v1.json"))
        let vectors = try #require(try JSONSerialization.jsonObject(with: data("invalid-cases.json")) as? [[String: Any]])
        #expect(vectors.count == 25)
        for vector in vectors {
            let id = try #require(vector["id"] as? String)
            let path = try #require(vector["location"] as? [Any])
            let value = try #require(vector["value"])
            let invalid = try replacing(original, path: path[...], value: value)
            let bytes = try JSONSerialization.data(withJSONObject: invalid, options: [.sortedKeys])
            do {
                _ = try ToolRegistry(reviewed: bytes)
                Issue.record("Accepted invalid case \(id)")
            } catch {
                #expect(error.layer.rawValue == (vector["layer"] as? String), "Wrong validation stage for \(id)")
                #expect(error.line > 0)
                #expect(!error.localizedDescription.contains("example.org"))
            }
        }
    }

    private func example(id: String = "studio", name: String = "STUDIO.md") -> Data {
        Data("""
        {"schemaVersion":1,"version":"0.1.0","mode":"review-only","tools":[
          {"id":"\(id)","displayName":"Workshop","surfaces":["Sample"],
           "sources":{"readme":"https://example.org/sample"},"lastVerified":"2026-01-01",
           "instructions":[{"scope":"project","patterns":["\(name)"],"access":"candidate",
             "detail":"Example","evidence":["readme"]}],"servers":[],
           "switching":{"method":"unknown","evidence":["readme"],"detail":"Unconfirmed"},
           "configLocation":{"kind":"unconfirmed","evidence":["readme"],"detail":"Unconfirmed"},
           "qualifier":"Example only"}
        ]}
        """.utf8)
    }

    @Test func overrideNeedsApprovalAndCannotAcquirePrivileges() throws {
        let original = try AgentHubCatalog.bundled()
        let review = try original.review(override: example())
        #expect(review.added == ["studio"])
        #expect(review.replaced.isEmpty)
        #expect(original.matches("STUDIO.md", in: .project).isEmpty)
        let updated = try original.approving(review)
        #expect(updated.matches("STUDIO.md", in: .project).first?.access == .inspect)
        #expect(throws: RegistryProblem.self) { try updated.approving(review) }
        let second = try updated.review(override: example(name: "NEW.md"))
        #expect(second.replaced == ["studio"])
        #expect(try updated.approving(second).matches("STUDIO.md", in: .project).isEmpty)
        #expect(throws: RegistryProblem.self) { try original.review(override: example(name: ".env")) }
        #expect(throws: RegistryProblem.self) { try original.review(override: example(name: ".codex/auth.json")) }
        #expect(throws: RegistryProblem.self) { try original.review(override: example(name: ".git/config")) }
        #expect(throws: RegistryProblem.self) { try original.review(override: example(id: "codex")) }
        #expect(throws: RegistryProblem.self) { try original.review(override: Data("{}".utf8)) }
        #expect(original.tools.count == 8)
    }
    @Test func overridesDoNotOpenProtectedLocationsOrHomeGlobs() throws {
        let original = try AgentHubCatalog.bundled()
        for name in [".SSH/id_dsa", ".AWS/settings", ".env.production", ".git/config",
                     "credentials.json", "Library/Keychains/items", ".cursor/rules/**/*.md",
                     ".wallet/seed.txt", ".codex/auth.json", "example.key", "anything.pem",
                     "rules/**/sub/*.md", "./test", "a\\b", ".claude.json", "work/../test"] {
            let sample = String(decoding: example(name: name), as: UTF8.self)
                .replacingOccurrences(of: "\"project\"", with: "\"home\"")
            #expect(throws: RegistryProblem.self) { try original.review(override: Data(sample.utf8)) }
        }
        let broad = String(decoding: example(name: "Library/**/*.md"), as: UTF8.self)
            .replacingOccurrences(of: "\"project\"", with: "\"home\"")
        #expect(throws: RegistryProblem.self) { try original.review(override: Data(broad.utf8)) }
        let slots = String(decoding: example(), as: UTF8.self)
            .replacingOccurrences(of: "\"method\":\"unknown\"", with: "\"method\":\"unknown\",\"off\":null")
        #expect(throws: RegistryProblem.self) { try original.review(override: Data(slots.utf8)) }
        #expect(original.tools.count == 8)
    }
}
