// Only the definitions used by the two readers are included here.
// The basic string formatter comes from Konfig's Writer.swift. See LICENSE.
import Foundation

public enum Format: String, Sendable, Hashable {
    case json, json5, toml
    public var name: String { rawValue.uppercased() }
}

public enum TOMLFormat {
    public static func basicString(_ s: String) -> String {
        var r = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\\": r += "\\\\"
            case "\"": r += "\\\""
            case "\u{08}": r += "\\b"
            case "\t": r += "\\t"
            case "\n": r += "\\n"
            case "\u{0C}": r += "\\f"
            case "\r": r += "\\r"
            default:
                if u.value < 0x20 || u.value == 0x7F { r += String(format: "\\u%04X", u.value) }
                else { r.unicodeScalars.append(u) }
            }
        }
        return r + "\""
    }
}
