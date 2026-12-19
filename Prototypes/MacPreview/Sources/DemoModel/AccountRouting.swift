// Adapted from kosukesaigusa/codex-turnrail, app/Sources/CodexTurnrailCore/AccountRouting.swift at 1f1af842249b335d218c9b6121d39790adc18d06.
// Apache-2.0. Modified for AgentHub by Karim Eldamaty, 2026-12-18. See Support/Licenses.
// Project keys are digests. No path resolution, tool logins or transparent fallback.
import Foundation

package enum AccountRoutingScope: Hashable, Sendable {
  case defaultRule
  case directory(UUID)
}

package struct DirectoryAccountRule: Codable, Equatable, Identifiable, Sendable {
  package let id: UUID
  package var directory: String
  package var accountIDs: [UUID]

  package init(id: UUID, directory: String, accountIDs: [UUID]) {
    self.id = id
    self.directory = directory
    self.accountIDs = accountIDs
  }
}

/// The first item is a deliberate selection, the others are recent choices only.
package struct AccountRoutingConfiguration: Codable, Equatable, Sendable {
  package var defaultAccountIDs: [UUID]
  package var directoryRules: [DirectoryAccountRule]

  package init(defaultAccountIDs: [UUID], directoryRules: [DirectoryAccountRule]) {
    self.defaultAccountIDs = defaultAccountIDs
    self.directoryRules = directoryRules
  }

  package static let empty = AccountRoutingConfiguration(
    defaultAccountIDs: [], directoryRules: []
  )

  package var allAllowedAccountIDs: Set<UUID> {
    Set(defaultAccountIDs + directoryRules.flatMap(\.accountIDs))
  }

  package func accountIDs(in scope: AccountRoutingScope) throws -> [UUID] {
    switch scope {
    case .defaultRule:
      return defaultAccountIDs
    case .directory(let id):
      guard let rule = directoryRules.first(where: { $0.id == id }) else {
        throw ProfileIssue.invalid
      }
      return rule.accountIDs
    }
  }

  package func settingAllowed(
    _ allowed: Bool, accountID: UUID, in scope: AccountRoutingScope
  ) throws -> Self {
    var ids = try accountIDs(in: scope).filter { $0 != accountID }
    if allowed {
      let existing = try accountIDs(in: scope)
      ids = existing.contains(accountID) ? existing : existing + [accountID]
    }
    return try replacingAccountIDs(ids, in: scope)
  }

  package func prioritizing(accountID: UUID, in scope: AccountRoutingScope) throws -> Self {
    let ids = try accountIDs(in: scope)
    guard ids.contains(accountID) else {
      throw ProfileIssue.invalid
    }
    return try replacingAccountIDs([accountID] + ids.filter { $0 != accountID }, in: scope)
  }

  package func choosing(_ account: UUID?, project: String?) throws -> Self {
    var result = self
    let scope: AccountRoutingScope
    if let key = project {
      if let rule = directoryRules.first(where: { $0.directory == key }) {
        scope = .directory(rule.id)
      } else {
        let id = UUID()
        result.directoryRules.append(.init(id: id, directory: key, accountIDs: []))
        scope = .directory(id)
      }
    } else { scope = .defaultRule }
    guard let account else { return try result.replacingAccountIDs([], in:scope) }
    return try result.settingAllowed(true, accountID:account, in:scope).prioritizing(accountID:account, in:scope)
  }

  package func selected(for project: String?) -> UUID? {
    if let project, let rule = directoryRules.first(where: { $0.directory == project }) {
      return rule.accountIDs.first
    }
    return defaultAccountIDs.first
  }

  package func removingAccount(id: UUID) -> Self {
    Self(
      defaultAccountIDs: defaultAccountIDs.first == id ? [] : defaultAccountIDs.filter { $0 != id },
      directoryRules: directoryRules.map { rule in
        DirectoryAccountRule(
          id: rule.id, directory: rule.directory, accountIDs: rule.accountIDs.first == id ? [] : rule.accountIDs.filter { $0 != id }
        )
      }
    )
  }

  package func validate(knownAccountIDs: Set<UUID>) throws {
    var ruleIDs = Set<UUID>()
    var directories = Set<String>()
    for rule in directoryRules {
      guard ruleIDs.insert(rule.id).inserted else {
        throw ProfileIssue.invalid
      }
      guard rule.directory.utf8.count == 64,
        rule.directory.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
      else {
        throw ProfileIssue.invalid
      }
      guard directories.insert(rule.directory).inserted else {
        throw ProfileIssue.invalid
      }
    }
    for ids in [defaultAccountIDs] + directoryRules.map(\.accountIDs) {
      var seen = Set<UUID>()
      for id in ids {
        guard knownAccountIDs.contains(id) else {
          throw ProfileIssue.invalid
        }
        guard seen.insert(id).inserted else {
          throw ProfileIssue.invalid
        }
      }
    }
  }

  private func replacingAccountIDs(_ ids: [UUID], in scope: AccountRoutingScope) throws -> Self {
    var updated = self
    switch scope {
    case .defaultRule:
      updated.defaultAccountIDs = ids
    case .directory(let id):
      guard let index = directoryRules.firstIndex(where: { $0.id == id }) else {
        throw ProfileIssue.invalid
      }
      updated.directoryRules[index].accountIDs = ids
    }
    return updated
  }

}
