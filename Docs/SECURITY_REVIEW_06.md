# AgentHub 0.6.0 privacy and reliability review

This release adds a way to move short names between screens. A person chooses the list and confirms each import. The project contents, account access and request history stay where they were. See the [previous review](SECURITY_REVIEW_051.md) for the existing Mac account, local model and review boundaries.

## What can cross from the Mac

| Step | Check | Remaining limit |
| --- | --- | --- |
| Select | The [transfer model](../Prototypes/MacPreview/Sources/DemoModel/ProjectTransfer.swift) holds display titles, a revision and short-lived positions. No destinations or tokens go in the code. The review belongs to one window and one selection. | A title itself can be private. Check every line. |
| Show | Show QR code is a separate action after review. Core Image produces a local, readable code. The Mac hides the preview on departure and after 90 seconds. Copy names is a separate clipboard action. | Anyone who sees the code can read it. A photo remains usable. A clipboard can be shared. |
| Scan | Only tapping Scan from Mac can reach the camera permission request. AgentHub asks [VisionKit](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera) for QR codes and stops on cancellation, departure, unavailability or receipt. The code path does not record photos, post images or open a link. | Unsupported devices and declined access need manual entry. An OS prompt may require unlocking and tapping Scan again. |
| Read | [ProjectNames](../Prototypes/MacPreview/Sources/RequestCore/ProjectNames.swift) requires the exact versioned text and canonical bytes. QR text has a 512-byte limit. Manual input has a 12 KiB limit. There are up to 32 names per account. The same review handles both sources. | A code has no verified author. Sensitive-text checks are heuristics. Inspect unfamiliar titles and exclude private details. |
| Add | A scanner result can populate an editable form only. A stale ticket, switched account, locked view or changed editor cannot add a project. The visible action commits the checked list under the displayed label. | Similar names on different accounts are separate. Renaming on one device does not rename anything elsewhere. |

## What survives a restart

The default session holds account labels, project drafts and practice replies in memory. Turning on **Remember names on this device** requires explicit confirmation. It covers all current and future nicknames and project titles on the device. There is no auto-enrolment after a successful scan. A separate confirmation removes the saved list. There is no Mac entitlement change. iOS adds only a camera purpose string alongside the existing Face ID purpose.

1. The device owner unlocks the app before the model can try to read the list. The iOS target supports one scene. A privacy cover hides the UI when inactive. Project IDs, account IDs and approvals are regenerated.
2. [The file actor](../Prototypes/MacPreview/Sources/MobileUI/NameFile.swift) accepts only a versioned list of nicknames and project titles. It never serialises the editor, last request, active label, paths, scan images, session identifiers, answers or credentials. Canonical encoding is checked and the file size is bounded. A failed read cannot authorise a replacement.
3. CryptoKit seals the record with AES-GCM. The device-only [Keychain policy](https://support.apple.com/guide/security/keychain-data-protection-secb0694df1a/web) requires a passcode. The item is separate from sign-in data and cannot sync. A missing or unusable key produces a visible error. There is no plaintext fallback. Removing a passcode can make a saved list unreadable.
4. Writes use a private folder and [complete file protection](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/completefileprotection). Code marks the directory and file for [backup exclusion](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup) and rechecks the flag after replacement. Apple treats the flag as guidance. Backup exclusion alone is insufficient for confidentiality.
5. A single writer coalesces edits. It verifies the sealed staging file, checks the previous encrypted bytes, then renames the staging file. If a first write stops before the rename, the app does not restore or overwrite the unfinished file. The user can explicitly remove it. If an older committed list exists it wins. If storage fails the active session continues and a warning offers retry or removal.
6. Confirming removal addresses only the app's private list, its staging file and the dedicated key. The open session is unchanged. A failed removal stays visible. Default account labels remain available when the next session starts. The app does not erase clipboard history, photos, device backups or data already pasted elsewhere.

## Evidence and boundaries

[Automated tests](../Prototypes/MacPreview/Tests/MobileTests/NameMemoryTests.swift) check the contents of a synthetic round trip, rapid edits, interrupted saves, unrelated files, a missing key and relaunch after removal. The Mac UI suite decodes the rendered code with Apple Vision and compares the names. The separate iOS fixture exercises the actual SwiftUI form and iOS store. Its test-only barcode input is never included in the ordinary build. [Release checks](../TESTING.md) distinguish simulator tests from hardware.

Before wider distribution, verify camera permission transitions and focus on supported hardware, device lock and cold boot, actual Keychain protection and backup behaviour, VoiceOver and Apple signing. A person who can unlock the device may open the list. This is a development review, with no independent audit or guarantee against a compromised device.

For live remote control, follow [OpenAI’s connection guide](https://learn.chatgpt.com/docs/remote-connections). The host must be awake and online. ChatGPT pairing codes are separate from the project list. No AgentHub server, remote command execution, device pairing, iCloud sync or live team authorisation is included.
