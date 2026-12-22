import Foundation
import RequestCore

/// A short-lived list for a human review. The only input retained from a
/// project is its display title. Locations, providers and thread IDs stay out.
package struct ProjectTransfer:Sendable {
    package struct Item:Identifiable,Sendable {
        package let id:Int
        package let title:String
        package let supported:Bool
    }
    package struct Review:Identifiable,Sendable {
        package let id = UUID()
        package let names:[String]
        package var text:String { names.joined(separator:"\n") }
        package var code:String? { ProjectNames.code(for:names) }
        fileprivate let selection:Set<Int>
        fileprivate let visit:UUID
    }
    package enum Issue:Error,Equatable {
        case empty, selection, limit, names
        package var message:String {
            switch self {
            case .empty: "Select at least one project."
            case .selection: "Your selection changed. Choose the names again."
            case .limit: "Choose up to 32 projects at a time."
            case .names: "Some titles look alike or contain private details. Try a smaller selection."
            }
        }
    }
    package let id = UUID()
    package let samples:Bool
    package let revision:UInt64
    package let rows:[Item]
    package var allowed:Set<Int> { Set(rows.filter(\.supported).map(\.id)) }

    package init(items:[ProjectLink],samples:Bool,revision:UInt64 = 0) {
        self.revision = revision
        self.samples = samples
        self.rows = items.enumerated().map { index,item in
            let name = item.label
            let checked = try? ProjectNames.propose(name,existing:[])
            return Item(id:index,title:name,supported:checked?.count == 1)
        }
    }

    package func matches(_ items:[ProjectLink],samples:Bool) -> Bool {
        self.samples == samples && items.count == rows.count &&
            zip(rows,items).allSatisfy { $0.title.utf8.elementsEqual($1.label.utf8) }
    }

    package func review(_ selection:Set<Int>) throws(Issue) -> Review {
        guard !selection.isEmpty else { throw .empty }
        guard selection.count <= ProjectNames.limit else { throw .limit }
        guard selection.isSubset(of:allowed) else { throw .selection }
        let titles = rows.filter { selection.contains($0.id) }.map(\.title)
        guard let names = try? ProjectNames.propose(titles.joined(separator:"\n"),existing:[]),
              names.count == selection.count else { throw .names }
        return Review(names:names,selection:selection,visit:id)
    }

    package func accepts(_ review:Review,selection:Set<Int>) -> Bool {
        review.visit == id && selection == review.selection
    }
}
