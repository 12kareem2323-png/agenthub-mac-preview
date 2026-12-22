import Foundation

/// A portable list of short titles. No folder, URL, account or request is a
/// supported field. The Mac uses the same checks as the iPhone and iPad.
public enum ProjectNames {
    public static let limit = 32
    public static let maxBytes = 12_288
    public static let quick = "Quick draft"

    private static let marker = "[AgentHub projects 1]"
    public static let maxCodeBytes = 512

    /// This is text, never a link or an account pairing token. A scanner can
    /// return the exact same string a user can enter in the names field.
    public static func code(for names:[String]) -> String? {
        guard !names.isEmpty, names.count <= limit else { return nil }
        let body = names.joined(separator:"\n")
        let text = marker + "\n" + body
        guard text.utf8.count <= maxCodeBytes,
              let checked = try? propose(body,existing:[]), checked == names else { return nil }
        return text
    }

    public static func readCode(_ text:String,existing:[String]) throws(Issue) -> [String] {
        guard text.utf8.count <= maxCodeBytes, text.hasPrefix(marker + "\n"),
              let names = try? propose(text,existing:[]),
              code(for:names)?.utf8.elementsEqual(text.utf8) == true else { throw .invalidCode }
        return try propose(names.joined(separator:"\n"),existing:existing)
    }

    public enum Issue:Error,Equatable,Sendable {
        case empty, one, large, invalidCode, limit(Int), invalid(Int), duplicate(Int), privateText, masked, stale

        public var message:String {
            switch self {
            case .empty: "Type a project name or paste a list."
            case .invalidCode: "Use a project list code from AgentHub on your Mac. Sign-in codes and links won’t work here."
            case .one: "Use one name for this project."
            case .large: "Try a shorter list. Use up to 32 project names."
            case .limit(let n):
                n == 0 ? "This account already has 32 projects. You can rename a project or remove an empty one." :
                    "Room for \(n) more. Add fewer project names."
            case .invalid(let line):
                "Line \(line) needs a project name. Use up to 100 characters and leave out paths, addresses and links."
            case .duplicate(let line):
                "Line \(line) repeats an existing name. Use a different name on that line."
            case .privateText: "Leave out keys, codes, hidden characters and recovery words."
            case .masked: "Show names in Accounts to add or rename a project."
            case .stale: "The draft changed. Reopen Projects and check your selection."
            }
        }
    }

    private static func key(_ name:String) -> String {
        name.folding(options:[.caseInsensitive,.widthInsensitive,.diacriticInsensitive],
                     locale:Locale(identifier:"en_US_POSIX"))
    }

    public static func propose(_ text:String,existing:[String]) throws(Issue) -> [String] {
        guard text.utf8.count <= maxBytes else { throw .large }
        var lines = text.split(omittingEmptySubsequences:false,whereSeparator:\.isNewline)
        if lines.first == Substring(marker) { lines.removeFirst() }
        guard lines.count <= 128 else { throw .large }
        guard (try? RequestSafety.check(text)) != nil else { throw .privateText }
        var known = Set(existing.map(key))
        known.insert(key(quick))
        var names = [String]()
        for (index,line) in lines.enumerated() {
            let raw = line.trimmingCharacters(in:.whitespaces)
            if raw.isEmpty { continue }
            let name = raw.precomposedStringWithCompatibilityMapping.split(separator:" ").joined(separator:" ")
            guard (1...100).contains(name.count), name.utf8.count <= 320,
                  name.first?.isLetter == true || name.first?.isNumber == true,
                  name.unicodeScalars.allSatisfy({ scalar in
                      CharacterSet.alphanumerics.contains(scalar) ||
                      CharacterSet.nonBaseCharacters.contains(scalar) ||
                      " -._+()&".unicodeScalars.contains(scalar)
                  }) else { throw .invalid(index+1) }
            // A filename is never opened. Reject credentials even when Unicode
            // compatibility conversion made them recognisable only after entry.
            guard name.range(of:#"(?i)^(?:sk-|eyJ)|\b(?:password|secret|token|api[ -]?key|bearer)\b|^\p{Nd}{4,12}$"#,
                             options:.regularExpression) == nil,
                  (try? RequestSafety.check(name)) != nil else { throw .privateText }
            guard known.insert(key(name)).inserted else { throw .duplicate(index+1) }
            names.append(name)
        }
        guard !names.isEmpty else { throw .empty }
        guard names.count + existing.count <= limit else { throw .limit(max(0,limit-existing.count)) }
        // Check words pasted one per line too. Never echo rejected input.
        guard (try? RequestSafety.check(names.joined(separator:" "))) != nil else { throw .privateText }
        return names
    }
}
