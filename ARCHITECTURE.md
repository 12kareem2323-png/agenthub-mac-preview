# AgentHub architecture

## Preview 0.6.0 · 19 December 2026

A project in this preview is a shortcut. AgentHub knows a name, a folder path or chat reference and a choice of account. The user drafts a request, checks the destination and opens it in the desktop client. The Mac app has no general filesystem writer, command executor or model server.

### Executables and packages

The [Swift package](Prototypes/MacPreview/Package.swift) builds two executables. The iPhone and iPad target compiles MobileUI and RequestCore directly. It includes neither the Mac credentials nor the inference engine.

```text
AgentHubPreview (AppKit + SwiftUI)
  ├─ DemoModel            project rules, account choices, local saves and sample data
  ├─ ChatLogin            browser login, local return address, identity and Keychain
  ├─ MobileUI             unlock, mobile projects, name files, scanner and sample inbox
  │    └─ RequestCore     portable name format, request checks and templates
  └─ LocalCompute         input, consent, model catalogue, storage and job policy
       ├─ DemoModel       text checks
       └─ CInference      hardware checks and optional static llama.cpp runtime

agenthub-preview (optional CLI) ── DemoModel
AgentHubPhone (iOS and iPadOS) ── MobileUI + RequestCore + iOS privacy cover

Showcase/build.mjs ── request templates + model catalogue + research index + local media ── index.html
```

A plain build resolves no external Swift packages. An optional, revision-pinned static engine enables on-device text jobs. CPU kernels are built separately for arm64 and x86_64. The browser demo reads no local hardware or model data. It embeds the catalogue when the site builds, then runs a simulation.

### Review findings and changes

| Workflow | Problem found | Owner and invariant after the change | Compatibility and evidence |
| --- | --- | --- | --- |
| Type, switch task, return | A text comparison could revalidate an old suggestion when the same text reappeared. Clearing a filtered draft could also select the next project. | [Launchpad](Prototypes/MacPreview/Sources/AgentHubPreview/Host.swift) owns the selected project and draft revision. Edits, account changes, task choices and locking invalidate reviews. Clearing a draft preserves the editing destination. | The revision is in memory only. [Mac local checks](Prototypes/MacPreview/Sources/AgentHubPreview/LocalChecks.swift) change and restore text and the task type. |
| Check the account and open Codex | A Boolean confirmation did not identify the reviewed draft, and destination checks can outlive a window. | A DesktopRequest identifies the item, action, profile, revision and copy choice. Studio consumes the exact sheet, checks again after app verification and cancels the pending task on lock. | No change to supported URLs. [Account checks](Prototypes/MacPreview/Sources/AgentHubPreview/AccountChecks.swift) invalidate and dismiss old requests without launching a real chat. |
| Renew an account | Old inspection results and an expired badge could remain visible. | [LoginService](Prototypes/MacPreview/Sources/ChatLogin/LoginService.swift) owns credentials. Only a status and expiry reach the badge timer. Confirmed refresh rejection retires only the original grant. | Existing labels and registered clients remain. [Login tests](Prototypes/MacPreview/Tests/ChatLoginTests) use synthetic identities. |
| Change a local list | Equivalent Unicode paths could route differently. Interrupted saves could leave a staged file. | [ProfileBook](Prototypes/MacPreview/Sources/DemoModel/Profiles.swift) resolves current and legacy keys and leaves conflicts unassigned. [LocalLedger](Prototypes/MacPreview/Sources/DemoModel/LocalLedger.swift) checks staged content and identity before replacement. | Existing ledger format and undo history are preserved. [Model tests](Prototypes/MacPreview/Tests/DemoModelTests) cover conflicts and interrupted writes. |
| Reply on the phone | A preset could overwrite typed text. The keyboard hid part of a growing field. A filter could leave an unrelated detail visible. | [CompanionModel](Prototypes/MacPreview/Sources/MobileUI/CompanionModel.swift) binds decisions to account, request and revision. The editor scrolls independently above the action bar. Only a user filter edit removes a mismatching detail, preserving Undo after saving. | In-memory sample state only. [Mobile tests](Prototypes/MacPreview/Tests/MobileTests) cover stale decisions. [Simulator tests](Prototypes/PhonePreview/LayoutTests/LayoutChecks.swift) exercise keyboard and layout. |
| Model delivery | A registry may send a file request to a separate server. | [ModelDelivery](Prototypes/MacPreview/Sources/LocalCompute/ModelDelivery.swift) accepts a direct response or one redirect from the registry to the predefined storage host and exact blob. The delegate starts a fresh GET and verifies the final address. [ModelVault](Prototypes/MacPreview/Sources/LocalCompute/ModelVault.swift) checks the length and SHA-256 before publishing the file. | [Redirect tests](Prototypes/MacPreview/Tests/LocalComputeTests/DeliveryTests.swift) and an opt-in file transfer through the application service. |
| Work after a cloud limit | Consent, memory and disk space can change while a model is being copied or run. | [LocalService](Prototypes/MacPreview/Sources/LocalCompute/NativeModel.swift) admits one job. The vault verifies bytes and checks disk reserve. The CPU worker checks cancellation and growth. Only a matching review can change the draft. | No model file or dependency is needed for the default build. [Compute tests](Prototypes/MacPreview/Tests/LocalComputeTests) cover refusal, transfer and memory limits. |
| Try the web demo | Updating the page could send keyboard focus to an invisible target. Finishing a queue could loop back to saved work. | The demo restores focus to the relevant visible control, stops at the last answer and keeps Undo available. | [Browser checks](Showcase/check.cjs) include small screens, keyboard use, both motion settings and no external requests. |

### A list of names between devices

The Mac creates a [transfer](Prototypes/MacPreview/Sources/DemoModel/ProjectTransfer.swift) from display names and a workspace revision. Its selection holds row numbers. A review belongs to one visit and is invalid after a selection, workspace or lock change. A person can show a plain-text QR or copy a list. The code format is [versioned and bounded](Prototypes/MacPreview/Sources/RequestCore/ProjectNames.swift). It cannot represent a remote action. The 90-second timer hides the Mac view. It does not revoke a photo.

On iOS, [ProjectScanner](Prototypes/MacPreview/Sources/MobileUI/ProjectScanner.swift) checks device availability, permission and the active app before starting the camera. A scan ticket binds one callback to its editor and revision. The decoded result enters the same manual review as typing. A scan cannot commit the list. The simulator sample input is compiled only into the separate UI test app.

Each account has a [RequestBook](Prototypes/MacPreview/Sources/MobileUI/RequestProjects.swift). Slot zero holds an unnamed draft. Up to 32 other slots each have a title and independent text. An editor switch saves the draft into the book and retires the previous review. The account, slot, scan and review identifiers are temporary. Hidden-name search matches the display names only.

### Remembering names

[NameMemory](Prototypes/MacPreview/Sources/MobileUI/NameMemory.swift) runs on the main actor. Its state drives the switch and the save status. Opening starts after authentication. The user must confirm the first save. The controller coalesces pending edits and prevents save and removal from racing. A failure remains visible until retry or removal. A failed read blocks replacement.

[NameFile](Prototypes/MacPreview/Sources/MobileUI/NameFile.swift) runs on its own actor. Instead of encoding the editor, it accepts a version and ordered account records containing just a name and project titles. It validates the shape and canonical bytes before writing and after opening. The encrypted file has a 512 KiB cap. A protected staging file is verified, compared with the previous state and renamed in place. An interrupted update leaves the last committed list authoritative. An interrupted first save can be removed explicitly. The app supports one iOS scene. This is not a multi-process synchronisation protocol.

[DeviceNameKey](Prototypes/MacPreview/Sources/MobileUI/DeviceNameKey.swift) owns a separate, device-only secret. A successful read generates fresh IDs and empty drafts. Only a confirmed removal can forget an existing saved list. No user project, draft, selected label, token or keyboard state is backed up by this feature.

### Account and project boundaries

- [FolderBatch](Prototypes/MacPreview/Sources/DemoModel/FolderBatch.swift) parses a bounded string away from the UI thread. It produces suggestions and line numbers. The user’s final selection goes through the existing shortcut change set and history. The persistence format is unchanged.
- [RequestCore](Prototypes/MacPreview/Sources/RequestCore/RequestCore.swift) imports Foundation. Its only inputs are strings and an intent. The Mac maps its typed errors to the existing preview errors. The website reads the templates at build time and checks the number and order of intents. The mobile target has no dependency on the Mac’s vault, network code or inference runtime.
- [RequestPad](Prototypes/MacPreview/Sources/MobileUI/RequestPad.swift) holds a single editing session. The matching book receives the draft when the editor changes or closes. The review carries a unique ID. A lock or account switch invalidates both the visible session and any queued reopening from the tray. The normal app injects a writer gated by device state. The UI fixture injects a temporary pasteboard.
- [LocalWorkspace](Prototypes/MacPreview/Sources/AgentHubPreview/LocalWorkspace.swift) gives each model choice a fresh decision ID and session ID. It rechecks inventory and eligibility on confirmation. Cancellation and old UI events cannot act on the next choice. The service remains responsible for final storage, digest and runtime checks.

### Remaining boundaries

- The Mac window composes several panels. The shared mobile and compute modules do not import the window, account controller or command-line product. A later split of the Mac shell should follow a tested change in ownership.
- The local engine is an optional native library within the Mac process. It unloads after each job. An OS-enforced memory ceiling and separate worker process would require different packaging and additional review.
- Remote control, team identity, synchronisation and writes to project files are outside the current implementation. The companion cannot wake a sleeping Mac. The local timer can reduce idle sleep while the Mac is already awake.

See [security review](Docs/SECURITY_REVIEW_06.md), [local AI](Docs/LOCAL_AI.md), [tests](TESTING.md) and [earlier decisions](Docs/DECISIONS.md).

## Earlier build 0.4

[Prototypes/MacPreview](Prototypes/MacPreview/Package.swift) is a Swift 6 package with two products. The native UI uses SwiftUI and AppKit. Its `DemoModel` target validates shortcuts, local profile changes, draft and example operations. `ChatLogin` contains the optional browser sign-in, verified callback and local Keychain access. `MobileUI` contains the shared lock, inbox, draft isolation, review and undo. The Swift command-line target imports only `DemoModel`. The app bundles the eight-entry tool registry and sample content.

The Mac app installs a locked window before reading private metadata. LocalAuthentication grants a single session. The shell clears private windows and invalidates outstanding challenges when required. Form inputs survive only in process memory. Account and project records use independent histories and the same directory-scoped local writer. Account credentials never participate in undo. [Security review](Docs/SECURITY_REVIEW_04.md)

[Prototypes/PhonePreview](Prototypes/PhonePreview/README.md) references the same MobileUI files. The phone target adds UIKit scene shielding. Its sample data stays in process memory and never reaches the Mac. Existing desktop handoff and pairing use OpenAI’s own app. All file discovery, real settings changes, cloud syncing and phone-to-Mac messaging in the following design are future work.

## M0 proposal, retained for reference

**18 December 2026**  
A native SwiftUI Mac utility owns the files. A command-line tool uses the same rules for checking supplied data. An iPhone and iPad app sees a redacted snapshot and narrowly scoped requests. All three are first-release targets. No binary or capability exists at this milestone.

## Proposed repository

At M0, the repository contained only the root documents, `Docs/` and `Registry/`. Add the following directories when their milestones begin. A package owns its own tests. The apps contain only platform entry points, signing configuration and wiring.

```text
AgentHub/
  Apps/
    AgentHubMac/            macOS 14+, arm64 and x86_64
    AgentHubCompanion/      iOS and iPadOS 17+
  CLI/
    AgentHubCLI/            universal Mac command, public name pending
  Packages/
    AgentHubCore/           value types, registry, parsing, diffs, plans
    AgentHubFiles/          macOS bookmarks, reads, commits, recovery
    AgentHubSecurity/       masking, risk checks, Keychain and signatures
    AgentHubSync/           redacted messages, CloudKit and expiry
    AgentHubUI/             shared SwiftUI, Mac-specific AppKit adapters
  Fixtures/                 invented clean and broken examples by client
  UITests/                  Mac and companion journeys
  Registry/                 one versioned tool catalogue and data contract
  Docs/                     research, decisions and milestone reviews
  README.md  ARCHITECTURE.md  THREAT_MODEL.md  REGISTRY.md
  TESTING.md  PRIVACY.md  CHANGELOG.md
```

Always generate the bundled resource from the reviewed registry. Release checks compare hashes. Do not maintain a second hand-edited set of paths inside Swift. An app or package target cannot read the repository at runtime.

## Boundaries

| Layer | Depends on | Responsibility and limit |
| --- | --- | --- |
| AgentHubCore | Swift, Foundation and vetted parser libraries | Convert untrusted bytes into bounded internal documents, typed references and pure change plans. No UI, file access, logging, Keychain or network. |
| AgentHubSecurity | Core and system security APIs | Redact and classify data, expose typed warnings, manage reference keys and verify signatures. Accept a pre-authorised file fact for binary risk checks. Never look up arbitrary paths. |
| AgentHubFiles | Core and Security, Mac only | One actor owns grants, reads, watchers and writes. Provide redacted observations and one commit path to the Mac application. |
| AgentHubSync | Core, Security and an injected transport | Use a closed wire schema and private CloudKit only after approval. Never import Files. Use an in-memory transport for tests. No payload can represent a command. |
| AgentHubUI | Core and safe presentation interfaces | Views observe main-actor state. Send intents and opaque IDs. Editors receive only authorised text with protected spans. No direct persistence or shell access. |
| Mac app | All five packages | Compose services, menu bar, approval, project and profile selection. Act as the sole owner of configuration writes. |
| CLI | Core and noninteractive redaction | Accept supplied standard input for validation, diffs and export previews. Return redacted output without reading the Mac's approvals. No global install or live apply by default. |
| Companion | UI, Sync, Security and Core | Use a phone tab bar and iPad split view for pending questions, servers, profiles and activity. Keep local device keys and restricted snapshots only. No Files dependency or agent SDK. |

Use structured concurrency. A cancellable scan streams bounded batches to Observation models on the main actor. A Swift actor can re-enter during `await`. Reserve a serial commit slot, bind it to a reviewed plan and recheck identity and hashes after every suspension that can invalidate the plan. Do not hold a graphical confirmation dialog inside an active file transaction.

## Data model and lifetimes

All public models are `Codable` and `Sendable`. Give them explicit encoders for approved fields. A Codable type is never automatically a sync or log format. Keep lossless buffers and secret values separate from the public model.

| Type | Contents and rule |
| --- | --- |
| `ToolDefinition` | Registry ID, surfaces, relative patterns, scopes, formats, evidence, switching policy and verification date. Load the bundle first. Validate overrides independently and show any change of meaning. |
| `DiscoveredFile` | Stable file identity, grant reference, relative path, kind, modification time, optional content hash and all matching tools. Keep paths on the Mac. No hash for placeholders or presence-only items. |
| `MCPServer` | Scope, file ID, server key, transport, command and argument tokens with protected references, environment names and references, sanitised URL and configured state. Record effective state, trust, health and freshness separately. |
| `RuleDocument` | Title, protected text, source, export targets and baseline fingerprint. Preserve original encoding, line endings and final newline. Reject unsupported encodings for writes. |
| `MasterRules` | One canonical document, per-tool overrides and reviewed output modes. Keep a protected last-export reference per target for drift comparisons. |
| `Profile` | Name, grants, approved config roots, server identities and active exports. No login token. A selection does not establish runtime isolation or change an already running process. |
| `ChangeSet` | Immutable ID, version, reason, ordered create, modify or delete operations, before and after content through private buffer references, expected identity, hashes, permissions, warnings and affected consumers. A review projection shows the exact non-secret diff. |
| `BackupEntry` | Timestamp, ID, original local path reference, protected backup location, reason, hash, permissions and transaction ID. A creation has a recorded absence as its prior state. |
| `PendingQuestion` and `DeviceRequest` | Opaque job and device IDs, approved template, allowed choice IDs, signed request digest, expiry and consumed state. Separate wire structures have no free-form file, command or URL field. |

Use file identity to deduplicate a physical file, while retaining distinct logical definitions by profile, grant, client, scope and exact key. Matching names across clients invite comparison only. Matching names across private profiles stay hidden. A global change that may cross a profile boundary must disclose a wider effect or refuse the switch if isolation is required.

## Read path

1. A single welcome action opens an NSOpenPanel for one or more specific roots. Offer a separate, explained grant for each personal config. Capture a scoped bookmark with the user's approval. Refuse automatic home or disk-wide discovery. Resolve stale grants only with an appropriate refresh or a fresh selection. Balance every start and stop.
2. Enumerate inside approved roots with cancellation, bounded depth and work budgets. Skip `.git`, `node_modules`, build products and user ignores. Avoid packages, links, aliases and special objects by default. Distinguish cloud metadata from local bytes. [Cloud folder design](Docs/PHONE_AND_CLOUD.md).
3. Match relative registry patterns first. Inspect file identity and access class before reading. Never read tokens, logs, account databases or credential files to discover an agent. Detect ambiguous and unapproved content and retain just a safe status. Treat a user-selected custom file as plain text by default.
4. Parse and redact off the main actor. Keep raw parser errors out of persistent state. Display tool, scope, project, kind, modified date, description and confidence. Show only evidenced facts about activation.
5. Watch approved roots with [FSEvents](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html). Coalesced or dropped events trigger a scoped rescan. Treat events as hints. Hash and revalidate at commit even when no event arrived.

## Write path

**Intent → plan → review → approval → recheck → backup → replace → verify → activity.**

1. Every proposed persistent mutation goes through a ChangeSet, including create, delete, recovery, restore, side files, exports and private state. Private maintenance such as bookmark storage, draft checkpoints, activity retention and queue state needs a separately disclosed, bounded approval policy. Without that policy keep it in memory. Never let a view or a CLI write around the owner. A dry run creates no persistent draft, log, journal, queue record or backup.
2. Compare original bytes, current bytes and proposed bytes. Reject malformed files, duplicates and unsupported dialects with a location and next step. Show lines, changed protected spans, all consumers, cloud visibility and risk. A protected value change needs deliberate secure review. Never implicitly accept a hidden change. Require separate consent for each unmanaged destination or deletion.
3. Bind confirmation to a digest of plan, profile, grants, registry generation, hashes and metadata. Any change invalidates it. Re-resolve the approved parent and regular file without following links. Check ownership, permissions, hard links, aliases, case and normalisation collisions. Coordinate with cooperating clients, reserve the transaction and inspect the path again under the lock.
4. Preflight all operations before replacing any file. Keep protected timestamped history for at least 50 changes per file. Back up before changing a live path. Never persist a raw secret to history. Abort if a protected undo cannot be guaranteed. See [privacy](PRIVACY.md).
5. Create an exclusive temporary file beside the target inside the same grant, initially owner-only. Write complete content, preserve authorised mode including `0600`, ownership, ACLs and relevant attributes, flush, re-open and verify. Reject an unsupported volume or metadata loss. Never widen a file's permissions.
6. Recheck the destination and version immediately before a same-directory atomic replacement. For creation require absence. Reparse the installed bytes and verify intended edits, untouched ranges and permissions. Record the outcome. A native rename cannot provide an unconditional compare-and-swap against a malicious external writer. Keep uncoordinated locations read-only where preservation cannot be guaranteed.
7. A multi-file export can be atomic only per file. Journal each completed replacement and verify it. On failure, restore only still-matching results under the approved recovery plan. If another writer intervened, stop with a recovery comparison. Never report partial success as complete.
8. Undo proposes a new inverse plan and checks the current hash. A conflict shows the base, disk state and draft or backup. Restoring a creation may remove a file, so use explicit confirmation. A crash between staging and replacement must leave a complete old or new file. Reconcile the journal before resuming any new write.

## User-facing behaviour

- **Mac** · Sidebar for profiles, projects and tools. File or server list in the centre. Detail, editor, history or diff on the right. Show active profile and pending count in the menu bar. Command-K opens search and previews. Save and Undo remain familiar. No action depends on colour. Support system appearance, keyboard navigation, VoiceOver and Reduce Motion.
- **Editing** · Benchmark NSTextView and TextEditor on the same fixtures before choosing. Local Markdown preview has no remote images or executable content. Add word count, labelled token estimate and a warning for equal headings with different contents. A draft never silently updates a live file. Reopen the conflict view when the base changes.
- **MCP** · Show transport, source, arguments, protected fields, configured state and observed health separately. A switch proposes a plan. Explain native flags, global side effects, unresolved permissions and manual controls. Newly found projects start untrusted. A risk warning is advisory. A missing grant or impossible safe write blocks the operation.
- **Master rules** · Copy by default. Include a managed marker after any required front matter. Proposed standalone directives are `<!-- only: cursor -->` and `<!-- endonly -->`. Support one tool ID per block, ignore fenced examples, and reject unknown names, nesting or unclosed blocks with lines. Cover client-specific metadata with snapshots. Symlinks require both approved endpoints, a preview and identical output for every consumer. Reject cross-account links and transformed output. Compare source, last export and disk for drift. Offer a reviewed import, overwrite or leave unchanged.
- **Profiles** · Preview the complete server and export difference. Never equate an account with a profile. If a global setting cannot isolate clients, label the shared effect. Never export a work-only block to another client's shared rule file.
- **Diagnostics** · First week defaults to dry run. One explicit control can disable it. Provide a redacted in-app activity list and category filters. Check configuration, known executable facts within grants and required variable names without executing. A live handshake requires a distinct decision. Diagnostics export is a previewed, allowlisted archive.
- **Companion** · [Detailed queue, provider routes and linked folders](Docs/PHONE_AND_CLOUD.md). Signed, short-lived choices and approval requests only. No agent process, shell, raw configuration or arbitrary transport.

## Review gates

This is a plan. [Engineering decisions](Docs/DECISIONS.md) list the alternatives, dependency evidence and approvals. [Testing](TESTING.md) maps M1 through M10 to measurable exit conditions. Update this file and the [threat model](THREAT_MODEL.md) at every boundary.
