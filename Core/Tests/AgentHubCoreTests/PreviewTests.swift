import Foundation
import Testing
@testable import AgentHubCore

struct PreviewTests {
    @Test func bothPolaritiesPreserveQuotedNamesAndUnknownValues() throws {
        let json = ##"{ "mcpServers": { "demo.a": { "disabled":false,"extra":["#//",1.12e-3] } } }"##
        let toml = "[mcp_servers.'demo.a'] # test\r\nenabled   =    true # keep\r\nother = 0xff\r\n"
        for (format, original, field, map, expected) in [
            (ConfigFormat.json, json, SwitchField.disabled, "mcpServers", json.replacingOccurrences(of: "false", with: "true")),
            (.toml, toml, .enabled, "mcp_servers", toml.replacingOccurrences(of: "true", with: "false"))
        ] {
            let bytes = Data(original.utf8)
            let document = try ConfigDocument(bytes, format: format)
            let plan = try document.planSwitch(in: [map], server: "demo.a", field: field, enabled: false)
            let changed = try plan.preview(against: bytes)
            #expect(changed == Data(expected.utf8))
            #expect(try plan.revert(against: changed) == bytes)
            #expect(document.serialized() == bytes)
            #expect(plan.diff.removedBytes > 0)
            #expect(plan.diff.insertedBytes > 0)
            #expect(throws: ConfigIssue(.conflict)) { try plan.preview(against: bytes + Data([10])) }
            #expect(throws: ConfigIssue(.conflict)) { try plan.revert(against: bytes) }
            #expect(!String(reflecting: plan).contains("demo.a"))
            #expect(!String(decoding: try JSONEncoder().encode(plan.diff), as: UTF8.self).contains("demo.a"))
        }
    }

    @Test func missingSwitchCanBeRestoredToAbsence() throws {
        for (format, source, map, field) in [
            (ConfigFormat.json, #"{"servers":{"a.b":{}}}"#, "servers", SwitchField.disabled),
            (.jsonc, "{\n\"servers\":{\"a.b\":{ // note\n \"args\":[42]}}}", "servers", .disabled),
            (.toml, "[mcp_servers.'a.b'] # no newline", "mcp_servers", .enabled),
            (.toml, "[mcp_servers.'a.b'] # note\r\nargs = ['alpha']\r\n[other]\r\nkey = 1\r\n", "mcp_servers", .enabled)
        ] {
            let bytes = Data(source.utf8)
            let document = try ConfigDocument(bytes, format: format)
            #expect(throws: ConfigIssue.self) { try document.planSwitch(in: [map], server: "a.b", field: field, enabled: false) }
            let plan = try document.planSwitch(in: [map], server: "a.b", field: field, enabled: false, insertIfAbsent: true)
            #expect(plan.diff.removedBytes == 0)
            let after = try plan.preview(against: bytes)
            #expect(try plan.revert(against: after) == bytes)
            let start = plan.diff.byteOffset
            var restored = after
            restored.removeSubrange(start..<(start + plan.diff.insertedBytes))
            #expect(restored == bytes)
            let parsed = try ConfigDocument(after, format: format)
            let back = try parsed.planSwitch(in: [map], server: "a.b", field: field, enabled: true)
            #expect(back.diff.removedBytes > 0)
        }
    }

    @Test func updateOneArgumentWithoutLosingComments() throws {
        for (format, source, map) in [
            (ConfigFormat.jsonc, "{ \"mcpServers\": {\"a\": {\"args\": [\"left\", /* keep */ \"old\", \"right\"]}}}", "mcpServers"),
            (.toml, "[mcp_servers.a]\nargs = ['left', # first\n \"old\", 'right'] # retain\n", "mcp_servers")
        ] {
            let bytes = Data(source.utf8)
            let doc = try ConfigDocument(bytes, format: format)
            let plan = try doc.planArgument(in: [map], server: "a", index: 1, replacingWith: "new")
            let result = try plan.preview(against: bytes)
            #expect(result == Data(source.replacingOccurrences(of: "\"old\"", with: "\"new\"").utf8))
            #expect(try plan.revert(against: result) == bytes)
            #expect(throws: ConfigIssue.self) { try doc.planArgument(in: [map], server: "a", index: 9, replacingWith: "unsafe") }
        }
    }

    @Test func refuseLossyOrAmbiguousTargets() throws {
        let options = [
            #"{"servers":{"one":{"enabled":"true"}}}"#,
            #"{"servers":{"one":{"enabled":true}}}"#,
            #"{"servers":{"one":null}}"#,
            #"{"servers":{"one.two":{"enabled":false}}}"#
        ]
        for text in options {
            let d = try ConfigDocument(Data(text.utf8), format: .json)
            #expect(throws: ConfigIssue.self) {
                try d.planSwitch(in: ["servers"], server: "one", field: .enabled, enabled: true)
            }
        }
        let inline = try ConfigDocument(Data("servers = { one = { enabled = true } }".utf8), format: .toml)
        #expect(throws: ConfigIssue.self) {
            try inline.planSwitch(in: ["servers"], server: "one", field: .enabled, enabled: false)
        }
    }
}
