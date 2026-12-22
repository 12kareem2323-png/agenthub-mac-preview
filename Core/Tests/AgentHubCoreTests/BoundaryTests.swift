import Foundation
import Testing
@testable import AgentHubCore

struct BoundaryTests {
    @Test func inputAndNestingBudgets() throws {
        for format in ConfigFormat.allCases {
            #expect(throws: ConfigIssue(.limit)) {
                try ConfigDocument(Data(repeating: 32, count: 1_048_577), format: format)
            }
        }
        for format in [ConfigFormat.json, .jsonc, .toml] {
            let isToml = format == .toml
            let start = isToml ? "x = " : "{\"x\":"
            let end = isToml ? "" : "}"
            for (value, n) in [("[", 1024), (isToml ? "{x=" : "{\"x\":", 128)] {
                let input = start + String(repeating: value, count: n) + "1"
                    + String(repeating: value == "[" ? "]" : "}", count: n) + end
                #expect(throws: ConfigIssue(.limit)) {
                    try ConfigDocument(Data(input.utf8), format: format)
                }
            }
            let huge = start + "[" + String(repeating: "0,", count: 17_000) + "0]" + end
            #expect(throws: ConfigIssue(.limit)) { try ConfigDocument(Data(huge.utf8), format: format) }
        }
        let dotted = String(repeating: "a.", count: 500) + "x = 1"
        #expect(throws: ConfigIssue(.limit)) { try ConfigDocument(Data(dotted.utf8), format: .toml) }
        let literal = Data(repeating: 65, count: ConfigDocument.byteLimit)
        #expect(try ConfigDocument(literal, format: .markdown).serialized() == literal)
    }

    @Test func hiddenAndNormalisedKeys() throws {
        #expect(throws: ConfigIssue(.hiddenKey, line: 2)) {
            try ConfigDocument(Data("{\n\"en\\u202eabled\": false}".utf8), format: .json)
        }
        #expect(throws: ConfigIssue(.hiddenKey, line: 2)) {
            try ConfigDocument(Data("[demo]\n\"en\\u200Babled\"=false".utf8), format: .toml)
        }
        #expect(throws: ConfigIssue(.duplicate, line: 2)) {
            try ConfigDocument(Data("{\"é\":1,\n\"e\\u0301\":2}".utf8), format: .json)
        }
        #expect(throws: ConfigIssue(.duplicate, line: 2)) {
            try ConfigDocument(Data("'é'=1\n'e\u{301}'=2".utf8), format: .toml)
        }
        let good = Data(#"{"emoji":"👩🏾‍💻","text":"\u2122"}"#.utf8)
        #expect(try ConfigDocument(good, format: .json).serialized() == good)
    }

    @Test func rejectsUnsupportedRootsAndSyntax() {
        for input in ["[]", "null", "false", "7", #""text""#] {
            #expect(throws: ConfigIssue(.unsupported)) {
                try ConfigDocument(Data(input.utf8), format: .json)
            }
        }
        for input in [#"{"x":"\uDEAD"}"#, #"{"x":"\uD83D"}"#, #"{"x": 0}{}"#, #"{"x": +01}"#, #"{"x":'text'}"#] {
            #expect(throws: ConfigIssue(.syntax)) { try ConfigDocument(Data(input.utf8), format: .jsonc) }
        }
    }

    @Test func deterministicFormattingCases() throws {
        // Exercise a range of whitespace, ordering, comments, line endings and unknown data.
        var seed: UInt64 = 0xA63_067
        func next() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed
        }
        for i in 0..<256 {
            let ws = String(repeating: " ", count: Int(next() % 6))
            let nl = next() & 8 == 0 ? "\n" : "\r\n"
            let items = (0..<(1 + next() % 11)).map { _ in String(next() % 89) }.joined(separator: "," + ws)
            let json = "{\(nl)\(ws)\"key\(i)\": \(ws)[\(items)],\(nl)\"e\":\"é\"\(nl)}"
            let toml = "# item \(i)\(nl)[tools.'a.\(i)']\(nl)\(ws)args\(ws)=[\(items)] # end\(nl)"
            for (f, content) in [(ConfigFormat.json, json), (.jsonc, "/* sample */" + json), (.toml, toml)] {
                let bytes = Data(content.utf8)
                let document = try ConfigDocument(bytes, format: f)
                #expect(document.serialized() == bytes, "seed A63067, iteration \(i)")
            }
        }
    }
}
