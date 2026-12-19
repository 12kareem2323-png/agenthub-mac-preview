# Verification and milestone gates

## Projects and portable drafts 0.5.1 · 19 December 2026

These results cover build 6 on a 16 GB Apple M4 Mac. Sample projects kept the tests separate from personal data. For previous results on the model transfer and inference engine, see 0.5.0 below.

| Area | Result and scope |
| --- | --- |
| Swift | 126 offline passes. The runner discovered 129 tests, including three opt-in checks it skipped. The four targets cover requests and team state, local compute, the workspace and login. |
| Mac interface | 246 checks in the separate QA app, with 157 captures. The cases include a focus change at unlock, folder conflicts and undo, switching projects and labels, restoring a draft, oversized pastes and using a stale download decision. |
| Sign-in checks | OpenAI discovery and public keys, the local callback address and an isolated Keychain add, read and update passed. A personal login was outside the test. |
| Mac packaging | The installed app and optional CLI and their extracted ZIP copies passed the resource, signing and offline checks. The harness exercised arm64 natively and x86_64 under Rosetta, plus ten CLI checks. A clean build without the optional engine also passed these checks. Gatekeeper rejected public distribution of the locally signed app. |
| iPhone and iPad | Ten interface tests passed on each of the iPhone 17e and iPad mini (A20 Pro) simulators on 27.3. Tests covered large text, the keyboard, account search and masking, task review, showing drafts, queue filtering, undo and a team handoff. The unsigned generic iOS device build compiled. The ordinary simulator build opened locked on both sizes. On the simulated iPhone, the Face ID check covered rejection, a successful match and locking again on return. |
| Local model | Both manual inference tests stopped when macOS reported memory pressure and only 2,162 MiB of estimated headroom. The resource limits stayed in place. The 0.6B transfer was not repeated for this build. |
| Browser | Chrome and WebKit each passed nine showcase viewports from 320 to 1,440 pixels and four player layouts. The tests checked keyboard navigation, motion settings, focus, accessibility rules, captions, backwards seeking and the no-video fallback. Both browsers played the full folder from a local file, found all 13 cues and returned to the demo. |
| Media and research | The 52-second film decoded in full. All six guide pages were rendered and reviewed. Rebuilding the website from source reproduced the checked-in file. The review matched all 220 recorded source files and cited symbol positions across nine themes, 15 decisions and 98 backlog references. |

The QA host emitted a sandbox warning about its own temporary bundle. Those tests continued to completion. Xcode skipped App Intents metadata because the app has no App Intents dependency. Automated accessibility checks cover a subset of VoiceOver behaviour. See [the security review](Docs/SECURITY_REVIEW_051.md) for the boundaries on project shortcuts, pasted text, account sessions and model consent.

## Team preview 0.5.0 · 19 December 2026

Test host: Apple M4, 16 GB memory, macOS 27.3, Xcode 27.3 and Swift 6.4.4. Test data used example projects and accounts. The production app and the instrumented test apps are separate builds. The figures below count different kinds of evidence and should not be added together.

| Area | What ran and what passed |
| --- | --- |
| Swift package | 109 distinct test cases across four targets. The offline run passed 106 and skipped three opt-in cases. The model run passed 108 and skipped the download. The single approved transfer ran separately and passed. The suite contains 18 MobileUI, 29 LocalCompute, 44 DemoModel and 18 ChatLogin cases. |
| Mac interface | 192 checks in the compiled QA app. The lock had 22 checks, account setup 31, launcher 35, workspace exercise 43, window host 4, companion 28 and local tools 29. Checked filtered drafts, changed answers, locking, keyboard actions, lost focus, account changes, cancelled work and stale results. |
| Authentication | Public OpenAI discovery and key retrieval, binding the return address on this Mac and adding, reading and updating an isolated Keychain item passed. The installed app showed its locked screen with Touch ID available. No real login or owner biometric was submitted. |
| Local model | A temporary, verified copy of a Qwen3 1.7B file ran all five short writing tasks in the embedded CPU engine. The test checked the quota route, account boundaries, removal and preservation of the original. Memory and pressure checks can refuse work. See [local AI](Docs/LOCAL_AI.md) for setup and limits. |
| Opt-in delivery | The transfer test requested Qwen3 0.6B through the approved registry and storage path. It received 522,640,096 bytes with 249 progress events, rechecked SHA-256 and removed the temporary copy. This exercised the app service from a test harness. No model is distributed. |
| Mac packaging | Universal app and optional CLI passed resource and offline checks on arm64 and under Rosetta on x86_64. Ten CLI tests passed. Both ZIPs extracted successfully. Reviewed ad-hoc signatures, hardened runtime, macOS 14 deployment target, sandbox entitlements and bundled notices. Gatekeeper rejected general distribution of the ad-hoc build as expected. |
| iOS Simulator | Six UI tests passed on each of iPhone 17e and iPad mini (A20 Pro) with iOS 27.3. These covered keyboard clearance, large text, landscape, dark appearance, filters, quick replies, draft switching, Undo and practice handoffs. The iPad flow includes split and focused views. |
| Apple device lock | The normal simulator app showed the lock on both sizes. On simulated iPhone, tested the Face ID request, rejected matches, staying locked, a successful simulated match and return to the locked state after backgrounding. The normal simulator target and an unsigned generic iOS build compiled. Bundled artwork matched the source pixels. |
| Showcase | Chrome and WebKit passed nine viewport sizes from 320 × 568 to 1440 × 950 with no off-page requests from the main demo. Checked keyboard controls, normal and reduced motion, account separation, replies, consent, low resources, research filters, overflow and automated accessibility checks. |
| Video and guide | The 52-second 1080p MP4 decoded in full. Checked the caption timings, six chapters, backwards seek, unsupported video fallback and the transcript in both browser engines. Inspected the six guide pages and verified the end-card QR destination. |
| Research and fixtures | 220 unique repositories in nine groups. The private working cache allowed all 220 source line and Git blob checks. A checkout can recheck the matrix, links, 15 decisions, backlog and reproducible site. The registry check validates eight tool records and exercises invalid-input and path fixtures. |

### Reproduce the offline checks

Start in a fresh checkout. The Mac commands use Apple’s developer tools. The registry check needs Python 3.14 and the documented packages in the uv cache. For a first install with network access, omit `--offline`. The showcase check needs Node. See [Mac build steps](README.md#build-and-verify), [phone and iPad checks](Prototypes/PhonePreview/README.md) and the [browser suite](Showcase/README.md).

```bash
python3 Checks/check-preview.py
uv run --offline --python 3.14 Registry/check.py
cd Prototypes/MacPreview
bash Scripts/test.sh
```

The two model tests and the transfer are separate, opt-in [integration checks](Docs/LOCAL_AI.md). Keep those variables unset for offline tests. There is no need to share account credentials, user projects or a keychain export.

### Still requires separate evidence

Physical iPhone and iPad use, first-generation M1 and Intel hardware, other memory tiers, a complete VoiceOver pass, an eligible live OpenAI login and notarised distribution remain unverified. Team actions use local examples. Remote execution, waking a sleeping Mac and cloud sync are outside this release. Earlier milestones below describe older builds or plans.

## Local preview 0.4.0

The following checks ran on an Apple M4 Mac. Release code and UI test code are separate. Set no test flags on the normal app build. No test entered a real password or asserted that a biometric was accepted.

| Check | Result for 0.4 |
| --- | --- |
| Swift tests | 55 passed. 38 covered the model, local writes and tools, 11 covered browser and identity handling, 6 covered the lock and companion. |
| Native app checks | 142 passed in a separate QA executable with a temporary container and an isolated pasteboard. 22 covered locking and restoration, 21 account interactions, 33 project launcher actions, 43 sample workflows, 4 signed app and timer checks and 19 companion checks. 130 views captured, including narrow and dark layouts. |
| Optional connected probe | OpenAI metadata and public signing keys loaded. The local-only listener bound successfully. A non-secret QA item passed Keychain add, read and update with cleanup. Real OAuth approval remains untested. |
| Application and command line | The local ZIP passed extraction and signature checks. Both arm64 and x86_64 passed app resource smoke checks and CLI diagnostics. The Intel binary ran under Rosetta. The CLI also passed ten argument and output checks. |
| Release gate | Ad-hoc signatures with Hardened Runtime. macOS 14 deployment target. No QA switches in the production app. Gatekeeper rejected the preview for distribution. There is no Developer ID or notarisation. |
| iPhone and iPad | Shared SwiftUI at 320×568, 393×818, 844×390, 820×1030 and 1194×800 on macOS. Phone project references, scheme, Info.plist, icon and Swift parsing were checked. Missing iOS SDK prevented an iOS build here. |

### Repeat the checks

Use `bash Scripts/test.sh`, `bash Scripts/check-ui.sh`, `bash Scripts/build.sh` and `bash Scripts/cli.sh` in `Prototypes/MacPreview`. Use a new output directory on every build. To repeat only with approved network access, `CHECK_LOGIN_ACCESS=1 bash Scripts/check-ui.sh` adds the public discovery and signing-key probe and its Keychain test. Never send credentials through the QA executable.

The app was launched from the installed bundle. The window and accessibility tree showed the lock screen and a Touch ID option. Test manual rejection, owner authentication and return from Finder on a device with the owner present. Exercise iPhone and iPad with [the device checklist](Prototypes/PhonePreview/README.md). Use full Xcode before claiming mobile compatibility. Real pairing, an authenticated account switch, physical Intel and first-generation M1 hardware, notarisation and a complete accessibility audit are outstanding.

## Original verification plan

**18 December 2026 · M0 only**  
This record distinguishes document checks from application tests. No AgentHub executable, parser, file watcher, user interface, cloud container or device integration has been built.

## Checks performed

| Check | Result | Limit |
| --- | --- | --- |
| Source prompt | Byte-for-byte comparison and SHA-256 match for the archived original. | The private brief is outside this repository and the shareable archive. |
| Registry structure | Four UTF-8 JSON documents decoded with duplicate object member detection. The [2020-12 schema](https://json-schema.org/draft/2020-12/json-schema-validation) passed its meta-schema check. The registry passed schema and format checks. | A development check on data, independent of the planned Swift loader. |
| Catalogue | 8 unique IDs, 40 instruction patterns or directory hints, 15 MCP file locations, 1 native state file, 33 distinct source URLs. 10 MCP locations are candidates, 4 inspection only and 1 presence only. | Counts are definitions. Many physical files may match and some may be absent. |
| [Invalid cases](Registry/invalid-cases.json) | **25 of 25 rejected.** 19 violated the schema and 6 failed explicit semantic checks. | Rejection requires both layers. The JSON Schema cannot decide every safety rule. |
| [Location cases](Registry/scenarios.json) | **25 of 25 matched the expected lists.** 18 matched one or more tools and 7 correctly matched none. | Pure strings, case-sensitive, relative to one base. No disk scan, host configuration or effective rule order tested. |
| Registry evidence | Every evidence label resolved inside its own tool. The public references were opened through vendor documentation or maintainer files. A GitHub rate limit on one web page was resolved by checking the tagged source directly. | Installed-client behaviour needs a separate test. |
| Environment | Apple silicon Mac. Swift 6.4.2 and macOS SDK 27.2 available. Active developer directory is Command Line Tools. The iPhone SDK lookup failed. No full Xcode app found in the checked Applications locations. | Later iPhone, iPad, UI, signing and physical tests need a suitable toolchain and devices. Intel execution untested. |
| Accessibility | Reviewed heading order, descriptive link text, checklist labels and colour-independent status wording. | No running app to inspect with VoiceOver or navigate by keyboard. Those checks remain mandatory on each working surface. |

Registry SHA-256 for this review is `6f2e3e4bcee971788c33af8aaea4a576fe0025149da0427f9f90cbe711d6bd08`.

### Review artefacts

Apple Foundation and jq separately accepted all four JSON files. All 11 Markdown documents rendered as GitHub-flavoured Markdown. Their 41 internal links resolve to the 14 supporting files. The companion five-page review PDF was rendered and inspected. Its 21 clickable source references correspond to links in the Markdown. Keep the Markdown versions for reflow and screen-reader access.

## How to reproduce the data review

1. Read the four files under `Registry/` as UTF-8. Reject duplicate JSON keys before creating a map. Validate `tools.schema.json` with Draft 2020-12 and the draft against that schema, including calendar dates. A temporary isolated [Python jsonschema 4.26.0](https://pypi.org/project/jsonschema/4.26.0/) environment was used for M0. This MIT-licensed checker is outside the app dependency graph.
2. Apply one `invalid-cases.json` replacement at a time to a fresh in-memory copy. `location` is an array of literal keys and zero-based indices. Assign `value` at that location, including previously absent keys. Validate the schema first. Each violation should match `layer`.
3. For schema-valid cases, check unique IDs, date no later than the review, references to local evidence labels, no readable claim against a presence-only MCP path, known boolean polarity and an approved config-root variable. M1 must also reject protected paths, broad matchers, suspicious URLs and capability changes before use. Bind all of these to the reviewed bundle. Never trust an override to declare its own permissions.
4. Compare each `scenarios.json` path with the matching scope's exact MCP paths and instruction patterns. The M0 reference used Python 3.14 `PurePosixPath.full_match` on strings with case sensitivity. Collect matching IDs once per tool, in registry order. Compare to `expected`. This intentionally excludes imports, trust and dynamic filename overrides.
5. Repeat the vectors through the Swift implementation in M1. Keep unit tests with each package and require the same fixture set across Mac and CLI. Never use private account files as test data.

## Milestone acceptance plan

Every milestone ends with the change log, test evidence, access and input review, threat-model and architecture updates, accessibility status and an owner review. Do not start the next milestone on a failed critical safety test. Use only invented fixtures in a disposable sandbox. Ask before testing real writes, connecting a service, adding entitlements or using actual credentials.

| Stage | Work and acceptance checks |
| --- | --- |
| **M1 · Core** | Write failing round-trip tests first. Cover the registry and overrides, unknown fields, JSON, JSONC, TOML, Markdown, duplicate names after unescaping, comments, UTF-8, CRLF, empty, truncated, huge and deep inputs. Preserve all untouched bytes. Include both boolean polarities, absent-key restoration, quoted dotted names, edited arrays and a malformed enablement file. Check exact error lines, hidden Unicode and no raw values in errors. Test diff reconstruction and immutable plans. Use deterministic random seeds and record failures. Validate CLI-facing input and output contracts. |
| **M2 · Files** | Use temporary files for authorised scope, bookmark expiry, failed refresh, links, aliases, ownership, `0600`, ACLs, external edits, simultaneous writers, dropped FSEvents, low disk and backup errors. Simulate termination between staged write and rename, and after rename before journal completion. Complete a 51-save and 50-undo cycle with byte checks. Test protected history before enabling any real writes. |
| **M3 · Discovery** | Five distinct local fixture files must appear once each, with all expected labels, in under two seconds on a stated Mac. Include an empty root, inaccessible config, custom file, nested ignore and a large directory with cancellation. Time first launch to useful results under 60 seconds. Demonstrate that a cloud placeholder receives no content read. All browsing remains read-only. |
| **M4 · Editing and CLI** | Benchmark NSTextView and TextEditor. UI tests cover choosing a folder, editing a rule, live preview, Save, preview cancellation, a three-way conflict, switching a supported server off and on and Undo. Verify drafts, first-week dry run, no-op writes, protected fields and lossless unknown keys. CLI tests check supplied input, exit codes, stdout, stderr and no files touched. Keep user writes gated until M5 security passes. |
| **M5 · Security** | Exercise real and denied Keychain access using temporary test items with approval. Confirm masking, deliberate reveal and automatic hiding. Search every projection for synthetic canaries. Check shell invocation, download pipes, unpinned packages, insecure URLs, unsafe paths, non-executable files, injected Markdown, new projects, Unicode confusables and benign controls. A flag alone cannot silently approve or run anything. |
| **M6 · Master rules** | Snapshot every export, header order and newline style. Test malformed, unknown, nested, fenced and unterminated blocks. Check link boundaries, unmanaged targets, partial export recovery, drift and each resolution path. CLI preview must agree with the app. |
| **M7 · Profiles** | Validate two isolated accounts with identical display names, global effects, unsupported roots, locked projects, collisions, failed switch rollback, menu state and command shortcuts. No copy or read of login tokens. |
| **M8 · Diagnostics** | Check parsing, permitted executable facts and required environment names in sequence. Track inaccessible as unknown. Test protocol versions with inert mock transports. No real launch or external network. Inspect filtered logs, copying, registry dates and every ZIP entry for private content. |
| **M9 · Companion** | Run phone and tablet UI, pairing, lock/resume, tampered signatures, stale choices, cancellation, duplicate delivery, two devices, revocation and outages. Verify a Mac-confirmed setting change and one pre-authorised, harmless choice end to end. Prove a generic approval never takes that route. Verify acknowledgements, never infer success from a cloud write. Test live CloudKit only after approval. |
| **M10 · Release** | Inspect arm64 and x86_64 app, CLI and libraries. Test on Apple silicon and an Intel Mac separately. Test iOS and iPadOS 17+ layouts and the oldest supported operating systems. Inspect the signed bundle, entitlements, firewall observations, notarisation, stapling and fresh Gatekeeper launch. Publish accurate README and user guide only after approval. |

### Accessibility walkthrough

At each applicable stage, complete the same journey using only the keyboard and again using VoiceOver. Select a root, locate the active profile, open a file, interpret a warning, cancel a change and restore a previous version. Check focus restoration, sheet escape, keyboard shortcuts, spoken progress, native contrast and labels, [WCAG AA](https://www.w3.org/TR/WCAG22/) contrast, light and dark appearance, Reduce Motion and large text on both mobile layouts. Never read a hidden value aloud. Record the hardware, OS, date, pass, failure or unavailable result for each step.
