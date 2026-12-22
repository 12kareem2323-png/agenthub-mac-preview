import Foundation
import Testing
@testable import AgentHubCore

struct DocumentTests {
    struct Fixture: Sendable, CustomTestStringConvertible {
        let format: ConfigFormat
        let source: String
        var testDescription: String { format.rawValue + " • " + String(source.utf8.count) + " bytes" }
        init(_ format: ConfigFormat, _ source: String) {
            self.format = format
            self.source = source
        }
    }

    static let roundTrips: [Fixture] = [
        .init(.json, #"{ "unknown" : 1.200e+4, "b" : [null, "\u2122"], "a":{} }"#),
        .init(.json, "\u{feff}{\"猫\":true,\r\n\"name\":\"مكتب\"}\r\n"),
        .init(.jsonc, "// workshop\r\n{\r\n  /* board */ \"mcpServers\": {},\r\n  \"keep\": \"# //\"\r\n}\r\n"),
        .init(.jsonc, "{ /* no servers */ }"),
        .init(.toml, ""),
        .init(.toml, "# retain me\r\n[mcp_servers.'demo.test']\r\nenabled = true # intent\r\nargs = [\r\n  'a', # first\r\n  'β',\r\n]\r\n"),
        .init(.toml, "day = 2026-05-12\nmap = { active = true }\nbody = '''one\ntwo'''\n"),
        .init(.toml, "[[tasks]]\nname = 'one'\n[[tasks]]\nname = 'two'"),
        .init(.markdown, ""),
        .init(.markdown, "\u{feff}# خطة\r\n\r\n- e\u{301}  \r\n- 👩🏽‍💻\n")
    ]

    @Test(arguments: roundTrips)
    func exactRoundTrip(_ fixture: Fixture) throws {
        let bytes = Data(fixture.source.utf8)
        let document = try ConfigDocument(bytes, format: fixture.format)
        #expect(document.serialized() == bytes)
        #expect(document.format == fixture.format)
    }

    @Test func commentsRequireConsent() {
        let bytes = Data("{\n// scratch\n\"x\": true\n}".utf8)
        #expect(throws: ConfigIssue(.syntax, line: 2)) { try ConfigDocument(bytes, format: .json) }
        #expect(throws: ConfigIssue(.syntax, line: 1)) {
            try ConfigDocument(Data(#"{"x":true,}"#.utf8), format: .jsonc)
        }
    }

    @Test func duplicateNamesAreNotCollapsed() {
        for (format, input, line) in [
            (ConfigFormat.json, "{\n \"key\": true,\n \"k\\u0065y\": false}", 3),
            (.jsonc, "// x\r\n{\"list\":[{\r\n \"k\":0,\r\n \"k\":1}]}", 4),
            (.toml, "[tools.'demo.test']\nactive=true\n\"active\"=false\n", 3),
            (.toml, "a = { x=1, x=2 }", 1),
            (.toml, "[x]\n# c\n[x]\n", 3)
        ] {
            #expect(throws: ConfigIssue(.duplicate, line: line)) {
                try ConfigDocument(Data(input.utf8), format: format)
            }
        }
    }

    @Test func rejectTruncationAndBadEncoding() {
        for (format, input, line) in [
            (ConfigFormat.json, "", 1), (.json, "{\n\"x\":", 2),
            (.json, "{\n\"x\": NaN\n}", 2), (.toml, "# demo\nkey = 'bad\n", 2),
            (.toml, "items = [1, 2", 1), (.jsonc, "{\n/*open", 2)
        ] {
            #expect(throws: ConfigIssue(.syntax, line: line)) {
                try ConfigDocument(Data(input.utf8), format: format)
            }
        }
        for format in ConfigFormat.allCases {
            #expect(throws: ConfigIssue(.invalidUTF8, line: 2)) {
                try ConfigDocument(Data([10, 0xc0, 0x80]), format: format)
            }
        }
    }

    @Test func diagnosticsContainNoSource() throws {
        let input = "{\n \"ExamplePrivateLabel\": 1,\n \"ExamplePrivateLabel\": 2}"
        do {
            _ = try ConfigDocument(Data(input.utf8), format: .json)
            Issue.record("The duplicate was accepted")
        } catch {
            #expect(!String(reflecting: error).contains("ExamplePrivateLabel"))
            #expect(!error.localizedDescription.contains("ExamplePrivateLabel"))
            #expect(error.localizedDescription.contains("3"))
        }
        let doc = try ConfigDocument(Data(#"{"key":"ExamplePrivateLabel"}"#.utf8), format: .json)
        #expect(!String(reflecting: doc).contains("ExamplePrivateLabel"))
        #expect(Mirror(reflecting: doc).children.isEmpty)
    }
}
