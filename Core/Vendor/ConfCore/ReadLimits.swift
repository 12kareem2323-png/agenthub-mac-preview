// AgentHub limits for the embedded reader target. Keep raw values out of diagnostics.
enum ReadLimits {
    static let nesting = 24
    static let nodes = 16_384
    static let keys = 4_096
    static let keyBytes = 512

    static func hasHiddenCharacters(_ key: String) -> Bool {
        key.unicodeScalars.contains {
            switch $0.value {
            case 0...31, 127...159, 0x061c, 0x200b, 0x200e, 0x200f, 0x2028...0x202e, 0x2060,
                 0x2066...0x2069, 0xfeff: true
            default: false
            }
        }
    }
}
