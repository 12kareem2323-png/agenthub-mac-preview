// Adapted from steipete/CodexBar, Sources/CodexBar/Providers/Codex/CodexAccountSwitcherLabeling.swift at 1a9a8cba8b445d351b10a263bbe7317e8b0cd486.
// MIT. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Adapted from steipete/CodexBar, Sources/CodexBarCore/AccountMenuLayoutPlanner.swift at 1a9a8cba8b445d351b10a263bbe7317e8b0cd486.
// MIT. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
import Foundation

package enum CodexAccountSwitcherLabeling {
    package static func ordinals(for accounts: [AccountLabel]) -> [UUID: Int] {
        // Match protected labels to UUIDs instead of user-specified sorting.
        let ordered = accounts.sorted { $0.id.uuidString < $1.id.uuidString }
        var ordinals: [UUID: Int] = [:]
        for (index, account) in ordered.enumerated() {
            ordinals[account.id] = index + 1
        }
        return ordinals
    }

    package static func labels(
        for accounts: [AccountLabel],
        ordinals: [UUID: Int]? = nil,
        hidePersonalInfo: Bool) -> [UUID: String]
    {
        let ordinals = ordinals ?? (hidePersonalInfo ? self.ordinals(for: accounts) : [:])
        return accounts.reduce(into: [:]) { labels, account in
            labels[account.id] = self.label(
                for: account, ordinal: ordinals[account.id], hidePersonalInfo: hidePersonalInfo)
        }
    }

    package static func accountLabel(ordinal: Int?) -> String {
        "Account \(ordinal ?? 1)"
    }

    package static func label(for account: AccountLabel, ordinal: Int?, hidePersonalInfo: Bool) -> String {
        guard hidePersonalInfo else { return account.caption }
        return self.accountLabel(ordinal: ordinal)
    }
}

/// Compact account menu adapted to explicit recent choices, independent of usage or plan.
package enum AccountMenuLayoutPlanner {
    package static let compactLayoutMinimumAccountCount = 4
    package enum Row: Equatable, Sendable {
        case card(UUID)
        case compact(UUID)
        case collapsed(count: Int)
        case collapse
    }

    package static func plan(accounts:[AccountLabel], selected:UUID?, expanded:Bool) -> [Row] {
        guard accounts.count >= compactLayoutMinimumAccountCount else { return accounts.map { .card($0.id) } }
        var rows = accounts.filter { $0.id == selected }.map { Row.card($0.id) }
        let inactive = accounts.filter { $0.id != selected }
        let displayed = expanded ? inactive.count : max(1, 3 - rows.count)
        rows.append(contentsOf:inactive.prefix(displayed).map { .compact($0.id) })
        if inactive.count > displayed { rows.append(.collapsed(count:inactive.count - displayed)) }
        else if expanded { rows.append(.collapse) }
        return rows
    }
}
