# Engineering decisions

**M0 · 18 December 2026 · Initial proposals**

The first six decisions describe the original plan. [Decision 07](#07--taking-names-to-another-screen) records the narrower workflow in preview 0.6.0. The [current architecture](../ARCHITECTURE.md) shows what the app ships.

The owner chose a free open-source project, Mac support for M1 and Intel, a first-release CLI and both iPhone and iPad. The owner also requested phone replies and links to agent-created files across cloud providers. The recommendations below translate those goals into a design.

## 01 · Native Mac and companion

Choose SwiftUI and AppKit on macOS 14+, shared Swift packages, and SwiftUI on iOS and iPadOS 17+. A website is useful for documentation. A web-only product would still need a trusted local component to watch selected folders, keep bookmarks, use the Mac Keychain and prepare recoverable file changes. An embedded browser would add another rendering and security boundary.

Build both `arm64` and `x86_64` for the app, CLI and compiled dependencies. [Apple's universal binary guidance](https://developer.apple.com/documentation/apple-silicon/building-a-universal-macos-binary) includes command-line tools. [Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes) warn that a minimum macOS 27 target drops Intel from the default architecture list. Keep macOS 14 as the deployment target and inspect both slices of the final product. A successful cross-build cannot demonstrate a real Intel launch.

Choose a native editor only after measuring NSTextView and TextEditor with the same small, large and long-line samples. Record opening time, typing latency, memory, selection stability, input methods, undo and VoiceOver. Prefer TextEditor if it meets those requirements with the smaller implementation. Use an NSTextView wrapper for precise range highlighting and large-document behaviour if the evidence favours it.

## 02 · One file owner with a small CLI

A second writer could ignore an unsaved draft or race the app's undo history. Use one serial file owner. Start the CLI with validation, preview and export-to-standard-output for user-supplied safe data. It can operate as a pipeline component without opening file paths or exposing the Mac app's grants. Do not echo secrets or protected content to terminal scrollback.

[Apple's inherited sandbox example](https://developer.apple.com/documentation/xcode/embedding-a-helper-tool-in-a-sandboxed-app) describes a child launched by its parent. A command independently launched from Terminal needs its own boundary. If the eventual workflow needs app-owned data, evaluate local IPC with [client](https://developer.apple.com/documentation/foundation/nsxpcconnection/setcodesigningrequirement%28_%3A%29) and [listener](https://developer.apple.com/documentation/foundation/nsxpclistener/setconnectioncodesigningrequirement%28_%3A%29) signature checks, exact identities and one-job grants. Review any [app group](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) first. A valid executable signature cannot prove that an untrusted caller has a right to a particular job.

## 03 · Data-driven discovery and lossless editing

Use a closed JSON registry. It is readable, reviewable in a diff and supports validation before use. A Swift switch per vendor would couple product updates to path changes. Arbitrary scripts or executable plug-ins would turn a data file into code execution. Limit the registry to known formats and bounded transformations. Include source URLs and dates in the data itself.

Keep the original byte buffer even when a library presents an ordered tree. Use source ranges to change only the approved value or a carefully delimited insertion. Compare bytes outside the approved range and reparse the output independently. Foundation decoding is useful for closed application models after validation. It is insufficient as the round-trip writer for a hand-edited configuration.

The application has **zero third-party dependencies at M0**. These are candidates for isolated M1 tests. Never resolve a floating branch. Review the entire package, build plug-ins, manifest, transitive graph and exact licence files before adoption. Recent changes show maintenance activity. Correctness still needs local tests.

| Candidate | Maintenance and licence evidence | Trial and rejection conditions |
| --- | --- | --- |
| [swift-toml-edit v3.0.1](https://github.com/akira-toriyama/swift-toml-edit/tree/v3.0.1) | [MIT](https://github.com/akira-toriyama/swift-toml-edit/blob/v3.0.1/LICENSE), [Swift 6, macOS 13, no package dependencies](https://github.com/akira-toriyama/swift-toml-edit/blob/v3.0.1/Package.swift). Tagged release in 2026. Candidate revision `70a467178aa80981362b215df043ffa5f3236488`. | First TOML choice. Try `Toml.Annotated` and typed validation. [Duplicate diagnostics](https://github.com/akira-toriyama/swift-toml-edit/blob/v3.0.1/Sources/Toml/TypedTree.swift) can have line zero. [Certain edits](https://github.com/akira-toriyama/swift-toml-edit/blob/v3.0.1/Sources/Toml/AnnotatedEdit.swift) can return unchanged data. Require precise locations, exact requested effects and byte preservation. |
| [Konfig ConfCore, revision a10c5f7](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/Package.swift) | [MIT](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/LICENSE), no external package dependencies. Swift 6, macOS 14. Untagged 2026 snapshot of a small app library. | First JSON and JSONC trial with [ordered ranges](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/Sources/ConfCore/Model.swift) and [reparsed edits](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/Sources/ConfCore/Writer.swift). Also test TOML to see if a single package suffices. [Duplicates can collapse and resized arrays can lose comments](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/README.md#L223-L265). Reject duplicates before collapse and reject any loss. |
| [bare-swift/swift-json v0.1.0](https://github.com/bare-swift/swift-json/blob/v0.1.0/README.md) | [Apache-2.0 with LLVM exception](https://github.com/bare-swift/swift-json/blob/v0.1.0/LICENSE). Early 2026 release, [Swift 6, macOS 14, DocC dependency](https://github.com/bare-swift/swift-json/blob/v0.1.0/Package.swift). Candidate revision `f4db0d167deb758f0ce295394a3529a1c5b9aa5e`. | Alternative ordered JSON parser. Do not regenerate arbitrary numbers through Double or write the whole tree. Evaluate only if the first candidate fails or a separate validator is necessary. |

The selected revisions were checked against their upstream commits on 18 December 2026. The TOML release points to a 27 October commit, the ConfCore snapshot to 1 December and the ordered JSON release to 10 May. Verify these exact pins again before building.

Start with the [JSON standard](https://www.rfc-editor.org/rfc/rfc8259), each host's [JSONC dialect](https://jsonc.org/) and [TOML 1.0](https://toml.io/en/v1.0.0). Reject unsupported features explicitly. No candidate has passed an AgentHub runtime, iOS or Intel test. If existing TOML packages fail, retain read-only behaviour and request approval before any custom TOML parser. No lossy fallback.

## 04 · Protect a copy without duplicating credentials

Use typed references and private byte ranges. Backing up the original as plain text would be simple but a config can contain credentials. Keep sensitive fragments only in Keychain, protect surrounding text locally and require the reconstructed bytes to match before a change is allowed. If accurate classification, preservation or security is uncertain, keep the file read-only. See [Privacy](../PRIVACY.md).

## 05 · Two different kinds of cloud use

Selected Finder locations let a person link several services without granting AgentHub an OAuth token for each account. A provider can still transfer data during enumeration. Keep metadata and contents separate, avoid silent downloads and specifically test each provider before enabling edits. Direct vendor APIs would expand authentication and network scope.

Choose private CloudKit records for companion state, signed per device with a separate pairing ceremony. A public relay would centralise user data and introduce an additional operator. A browser-based remote shell would give a stolen device far more authority. [Phone design](PHONE_AND_CLOUD.md) covers current provider handoff, an optional signed answer for a specific workflow and the separate confirmation rule for settings.

## 06 · Release and permission decisions

| Decision | Recommendation and gate |
| --- | --- |
| Project licence | Karim Eldamaty chose [Apache 2.0](../LICENSE) for his original code on 18 December 2026. Retain the [notices](../NOTICE) and all [upstream credits](../Prototypes/MacPreview/Support/Licenses/CREDITS.md). |
| Product and CLI name | Keep AgentHub provisional. Resolve the [documented name conflicts](RESEARCH.md) before bundle IDs, a public repository or installation. Never replace an existing command. |
| M1 | No app entitlement, local account scan or app network call. Review pinned dependency manifests before resolving them. |
| M2 and M3 | Obtain approval for App Sandbox, the minimum user-selected file access and any required app-scoped bookmark capability before adding them. A signed sandbox test host is needed to prove grant persistence. No Full Disk Access. |
| M4 to M8 | Review any write access increase, Keychain sharing, local IPC or proposed probe separately. Ordinary Keychain operations do not justify shared access groups. No shell-based health check and no remote endpoint test under the existing network limit. |
| M9 | Approve stable team, identifiers, iCloud, CloudKit, notifications and network scope. [CloudKit setup](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app) creates a permanent container. Review the extra [APNs capability](https://developer.apple.com/documentation/cloudkit/cksubscription). Keep push payloads generic. |
| M10 | Verify [Developer ID distribution](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/), [hardened runtime](https://developer.apple.com/documentation/security/hardened-runtime) and [notarisation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). Review signing, external submission and publishing separately. An open-source licence does not supply Apple programme membership. |

Revisit a decision if a client changes its format, a library fails a round-trip test, either architecture cannot build, an account boundary is impossible to preserve, a provider cannot support safe file access or a proposed integration requires broader authority.

## 07 · Taking names to another screen

**Preview 0.6.0 · 19 December 2026**

A person with ten projects on one Mac needs to find the right project on a phone. Copying a Mac path would reveal private directory names and still give the phone no access to the folder. Use a small, versioned text list of selected titles instead. The Mac shows a QR code in private on request. People without a camera can type or paste the same titles. The website embeds seven fixed combinations of fictional names and has no camera code.

Open the review for the account currently displayed. Selecting a different account, locking, revising the editor or dismissing the scan cancels the previous scan. Names have no authentication or authority. A code in a screenshot can always be read again, so a time limit on the Mac protects the display only. A copied request is a separate decision.

For a returning user, make storage optional and limit the record to account nicknames and their project names. A single writer owns a protected file under Application Support. A passcode-bound Keychain item protects the local key. The main app grants access after device unlock. A short list with a fixed shape avoids a database migration and keeps editor text, permission state and logins outside the record. If the device cannot protect the list, keep the session open and show the problem. Removal requires a confirmation.

This decision leaves the proposed CloudKit workflow in section 05 open. It provides no network transport, remote wake, team membership or account authority. New permissions require their own review. See the [privacy review](SECURITY_REVIEW_06.md), [mobile checks](../Prototypes/PhonePreview/README.md) and [website QR checks](../Showcase/README.md#scan-a-sample-from-another-screen).
