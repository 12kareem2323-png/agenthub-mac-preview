import SwiftUI
import DemoModel

/// Labels only. The project glyph does not use a path, directory contents,
/// workspace credentials or account metadata. A rename can change its initials.
struct ProjectBadge: View {
    let item: ProjectLink
    let side: CGFloat

    private static let colours = [0x006C61,0x355F9B,0x674C9F,0x9E443A,0x864166,0x496456,0x2B6471,0x6C5139]
    private var tint: Color {
        let key = item.label.precomposedStringWithCanonicalMapping.lowercased().utf8
        let index = key.reduce(0) { (31 * $0 + Int($1)) % Self.colours.count }
        return .rgb(Self.colours[index])
    }
    private var initials: String {
        let words = item.label.split(whereSeparator:{ !$0.isLetter && !$0.isNumber })
        let first = words.prefix(2).compactMap(\.first)
        let letters = first.count == 1 ? String(words[0].prefix(2)) : String(first)
        return String(letters.uppercased().prefix(2))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius:side * 0.27,style:.continuous)
        ZStack {
            shape.fill(tint.gradient)
            shape.strokeBorder(Color.primary.opacity(0.08))
            if initials.isEmpty || item.folder == nil {
                Image(systemName:item.folder == nil ? "bubble.left.and.bubble.right" : "folder")
                    .font(.system(size:side * 0.45,weight:.medium))
            } else {
                Text(verbatim:initials)
                    .font(.system(size:side * 0.41,weight:.bold,design:.rounded))
                    .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal,3)
            }
        }.foregroundStyle(.white).frame(width:side,height:side).accessibilityHidden(true)
    }
}

struct EmptyProjectResults: View {
    @Bindable var launch: Launchpad
    private var onlyDrafts: Bool { launch.draftsOnly && !launch.matching.isEmpty }
    private var title: String {
        if onlyDrafts { return launch.draftCount == 0 ? "No drafts yet" : "No drafts in this view" }
        if !launch.filter.isEmpty { return "No matching projects" }
        switch launch.scope {
        case .chat: return "No linked chats"
        case .cloud: return "No cloud shortcuts"
        case .local: return "No local shortcuts"
        case .all: return "No matching projects"
        }
    }
    private var explanation: String {
        if onlyDrafts {
            return launch.draftCount == 0
                ? "Open a project and start typing. Your draft will appear here until you quit."
                : "Try another account, clear the search or switch to all matching projects."
        }
        if !launch.filter.isEmpty {
            return launch.usingExamples ? "Try another project name." : "Search by project name, account label or cloud provider."
        }
        switch launch.scope {
        case .chat: return "Edit a shortcut to add an existing Codex chat."
        case .cloud: return "Add the path of a downloaded cloud folder in Finder."
        case .local: return "Add a project folder from this Mac or a mounted drive."
        case .all: return "Clear the filters to show the whole list."
        }
    }
    var body: some View {
        VStack(spacing:7) {
            EmptyPane(icon:onlyDrafts ? "square.and.pencil" : "magnifyingglass",title:title,detail:explanation)
                .fixedSize(horizontal:false,vertical:true)
            ActionButton(title:onlyDrafts ? "Show projects" : "Show all projects",icon:"arrow.counterclockwise") {
                if onlyDrafts { launch.draftsOnly = false }
                else { launch.resetFilters() }
            }
        }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
