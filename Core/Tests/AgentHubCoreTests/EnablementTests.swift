import Foundation
import Testing
@testable import AgentHubCore

struct EnablementTests {
    @Test func strictEnablementMapping() throws {
        let input = Data(#"{"lab.example":{"enabled":false},"review":{"enabled":true}}"#.utf8)
        let sheet = try EnablementMap(input)
        #expect(try sheet.storedState(for: " Lab.Example ") == .disabled)
        #expect(try sheet.storedState(for: "REVIEW") == .enabled)
        #expect(try sheet.storedState(for: "anything else") == .unspecified)
        #expect(try sheet.uniqueIDs(["ONE", "Two"]))
        #expect(try !sheet.uniqueIDs(["Lab.Example", "lab.example "]))
        #expect(throws: ConfigIssue.self) { try sheet.storedState(for: " ") }
        #expect(!String(reflecting: sheet).contains("lab.example"))
    }

    @Test func refuseAmbiguousEnablementFiles() {
        for bad in [
            "", "[]", "null", #"{"sample":{"enabled":1}}"#, #"{"sample":{"enabled":"false"}}"#,
            #"{"sample":{"enabled":true,"future":1}}"#, #"{"sample":{"disabled":true}}"#,
            #"{"Sample":{"enabled":true}}"#, #"{" sample":{"enabled":false}}"#,
            #"{"sample":{"enabled":true},"sample":{"enabled":false}}"#,
            #"{"sample":{"enabled":true,"enabled":false}}"#, #"{"sample":true}"#,
            #"{"": {"enabled":true}}"#, #"{"\u200B": {"enabled":false}}"#, #"{"x":null}"#
        ] {
            #expect(throws: ConfigIssue.self) { try EnablementMap(Data(bad.utf8)) }
        }
    }
}
