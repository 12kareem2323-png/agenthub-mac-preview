# AgentHub 0.5.1 security review

19 December 2026 · Local code review and regression checks · [Verification record](../TESTING.md)

This review covers changes since [0.5.0](SECURITY_REVIEW_05.md). It uses synthetic project paths, example accounts and disposable text. No user files, live credentials or production team messages are needed.

| Action | What can go wrong | What the app checks |
| --- | --- | --- |
| Add folders | A paste can include duplicates, misleading names, invalid paths or too many entries. | A bounded text parser validates one line at a time. Existing or repeated paths are skipped with a reason. The selected names are checked again before one atomic save. An overlong edit cannot silently select an older value. |
| Find a project | A search could expose the contents of a draft or a hidden identity. | Search uses project names, detected provider names and the label that is actually displayed. The phone account search uses the same display rule. A hidden label cannot be found via its original name. |
| Leave a Mac window | A queued copy, open or save could run after a lock. | The action handlers check the gate. Desktop handoffs also recheck the selected project, account and revision before opening. Already committed list changes remain available in history. |
| Write on a phone | An old review or a sheet closing after an account switch could copy the wrong text. | One session per opening. Only a matching, current review can copy once. Closing, locking and changing labels retire the session. The app checks active state again before writing. A failed copy requires fresh review. |
| Use the clipboard | Copied text might be read by another app. | The iOS writer requests [device-only use](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/localonly) and [two-minute expiry](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/expirationdate). The production app does not read back any clipboard contents. The test app checks disposable text in a separate named pasteboard. |
| Review a reply | Resigning keyboard focus can deliver the same value again. A preset could replace typed text. | The review is preserved on an identical input event and revoked on genuine changes. A custom draft requires an explicit replacement choice. |
| Choose a local model | A delayed click after cancellation might apply to a new request for the same model. | A model action must match the current decision ID, session, eligible model and inventory. Removal still affects only the app’s copy. Declining or locking invalidates consent. |
| Use local writing tools | An oversized paste could be silently dropped while the app still uses the earlier note. | Out-of-bounds text cannot run. A paste above the editor limit clears any prior suggestion and blocks use until the note is explicitly restored or edited. |

## Limits to keep in mind

A label organises work. It does not sign in to a provider or select an identity in a different app. Check the project and account before you send. Text checks are heuristics. User instructions in a prompt cannot enforce a receiving agent’s permissions. Never enter secrets or real wallet details. Locking covers the interface. It does not purge a previously copied item, remove copies another app has saved or encrypt an existing history.

No new app entitlement, callback, network destination, telemetry, personal project access or background service was introduced in this version. No remote command or device bridge was added. See [privacy](../PRIVACY.md), [architecture](../ARCHITECTURE.md) and [the threat model](../THREAT_MODEL.md) for the remaining boundaries.
