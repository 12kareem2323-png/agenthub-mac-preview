import Foundation
import Testing
@testable import AgentHubCore

struct DomainTests {
    @Test func noInlineMaterialInModelPayloads() throws {
        let file = DiscoveredFile(id: UUID(), grant: UUID(), relativeName: .init(), kind: .serverConfig,
                                  scope: .project, consumers: [.init()], observedAt: Date(), fingerprint: .init())
        let bytes = Data(#"{"servers":{"test":{"command":"SampleOnly","args":["privateArgument"],"env":{"NAME":"sampleValue"},"enabled":true},"url":{"url":"https://example.org/path?q=sampleValue","enabled":false}}}"#.utf8)
        let doc = try ConfigDocument(bytes, format: .json)
        let servers = try doc.serverSummaries(in: ["servers"], file: file.id, switchField: .enabled)
        #expect(servers.count == 2)
        #expect(servers[0].transport == .stdio)
        #expect(servers[0].command != nil)
        #expect(servers[0].arguments.count == 1)
        #expect(servers[0].environment.count == 1)
        #expect(servers[0].configured == .enabled)
        #expect(servers[1].transport == .remote)
        #expect(servers[1].endpoint != nil)
        #expect(servers[1].configured == .disabled)
        let encoded = try JSONEncoder().encode(servers)
        #expect(try JSONDecoder().decode([MCPServer].self, from: encoded) == servers)
        let text = String(decoding: encoded, as: UTF8.self)
        for privateInput in ["SampleOnly","privateArgument","sampleValue","NAME","example.org"] {
            #expect(!text.contains(privateInput))
        }
        let again = try doc.serverSummaries(in: ["servers"], file: file.id, switchField: .enabled)
        #expect(again == servers)
        let other = try doc.serverSummaries(in: ["servers"], file: UUID(), switchField: .enabled)
        #expect(servers[0].id != other[0].id)
        let rule = RuleDocument(id: UUID(), title: .init(), body: .init(), source: file.id, targets: [.init()], baseline: .init())
        let master = MasterRules(canonical: rule, overrides: [:], lastExports: [:])
        let profile = Profile(id: UUID(), name: .init(), enabledServers: [servers[0].id],
                              activeExports: [rule.id], authorisedGrants: [file.grant])
        try roundTrip(file)
        try roundTrip(profile)
        try roundTrip(master)
    }

    @Test func unknownShapesStayUnknown() throws {
        let bytes = Data(#"{"servers":{"a":{"command":"a","url":"b"},"b":{"args":["one"]},"c":{"url":"https://example.org","disabled":true}}}"#.utf8)
        let doc = try ConfigDocument(bytes, format: .json)
        let servers = try doc.serverSummaries(in: ["servers"], file: UUID(), switchField: .disabled)
        #expect(servers.map(\.transport) == [.unknown, .unknown, .remote])
        #expect(servers.map(\.configured) == [.unspecified, .unspecified, .disabled])
        #expect(throws: ConfigIssue.self) { try doc.serverSummaries(in: [], file: UUID(), switchField: nil) }
        for bad in [#"{"servers":{"a":{"args":[1]}}}"#, #"{"servers":{"a":{"env":{"x":1}}}}"#,
                    #"{"servers":{"a":{"enabled":1}}}"#, #"{"servers":{"a":false}}"#] {
            let d = try ConfigDocument(Data(bad.utf8), format: .json)
            #expect(throws: ConfigIssue.self) { try d.serverSummaries(in: ["servers"], file: UUID(), switchField: .enabled) }
        }
    }

    @Test func changesAreImmutableDescriptions() throws {
        let bytes = Data("{\"m\":{\"a\":{\"enabled\":true}}}".utf8)
        let doc = try ConfigDocument(bytes, format: .json)
        let change = try doc.planSwitch(in: ["m"], server: "a", field: .enabled, enabled: false)
        let id = UUID()
        let operation = ChangeSet.Operation.modify(file: id, before: .init(), after: .init(), diff: change.diff)
        let batch = try ChangeSet(reason: .switchState, operations: [operation])
        #expect(batch.version == 1)
        try roundTrip(batch)
        #expect(throws: ConfigIssue.self) { try ChangeSet(reason: .switchState, operations: []) }
        #expect(throws: ConfigIssue.self) { try ChangeSet(reason: .switchState, operations: [operation, operation]) }
        let bad = Data("{\"id\":\"\(UUID())\",\"version\":1,\"reason\":\"switchState\",\"operations\":[]}".utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(ChangeSet.self, from: bad) }
        let backup = BackupEntry(id: UUID(), changeSetID: batch.id, timestamp: Date(), file: id,
                                 originalPath: .init(), disposition: .preserved(location: .init(), fingerprint: .init()),
                                 reason: batch.reason)
        try roundTrip(backup)
    }

    private func roundTrip<T: Codable & Sendable & Equatable>(_ value: T) throws {
        let wire = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(T.self, from: wire) == value)
    }
}
