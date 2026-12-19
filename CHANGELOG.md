# Changes

## 0.5.0 · 19 December 2026 · Team preview

- Added a project start screen, a searchable sample workspace and a focused editor. Status messages use the window header. Clearing a draft keeps the same project selected.
- Made the iPhone reply bar work with the keyboard. Added compact and comfortable layouts, filtered iPad details and focus mode. Quick replies protect typed text. Team handoffs, answers and Undo operate on examples.
- Kept account drafts separate when switching between list and single entry. Added checks for stale sign-in results, expired credentials, Unicode folder variants, conflicting account choices and interrupted saves.
- Bound desktop handoffs and local suggestions to the current draft revision. A lock cancels a pending handoff and the active local session.
- Added a seven-profile memory planner, opt-in model transfer, read-only Finder import, checked local inference and a model-free spacing tool. The user reports a Codex limit manually.
- Separated example notes from editable drafts on the Mac and web. Added custom practice replies, preserved edits on a switch to quick replies, and added a review and Undo path on the web.
- Fixed delivery through Ollama’s approved storage host, added progress from the first connection and blocked stale progress updates. Added offline checks for registry fixtures and the release source package.
- Added a [52-second video tour](Showcase/tour/index.html) with a transcript, keyboard chapter controls and English captions, plus a [six-page illustrated guide](Showcase/tour/GettingStarted.pdf).
- Added the searchable [220-project review](Docs/Research/README.md), [interactive showcase](Showcase/README.md), [security review](Docs/SECURITY_REVIEW_05.md) and [verification notes](TESTING.md).
- Released the original code under Apache 2.0 in Karim Eldamaty's name. Retained upstream licences and credits. Model weights are separate.

## 0.4.0 · 18 December 2026 · Local build

- Added Apple device-owner checks on the Mac and in the iPhone and iPad source. Locked windows hide projects and close nested sheets. Cancelled or late authentication results stay locked.
- Kept incomplete account and shortcut forms available in memory across an authenticated return. No pending approval is submitted on unlock.
- Added an account picker, optional ChatGPT sign-in, separate Keychain records, an account-specific draft filter and account review at handoff.
- Adapted five credited Swift sources for navigation, search, labels, routing and the companion. Included licence texts with the builds.
- Added mobile inbox, quick replies, review and undo in a local demo. Added an iOS 17 Xcode project. No real pairing has been tested.
- Built on the earlier local previews covering Mac shortcuts, copy and open, rule building, comparison, the separate CLI and remote setup guidance.

## M0 · 18 December 2026 · For review

- Recorded the free, open-source direction, both Mac architectures, first-release CLI, iPhone and iPad support, agent input and linked cloud folders.
- Compared existing managers, first-party controls and native Mac utilities. Documented the public name conflict and the difference between a vendor remote session and a signed request.
- Drafted eight registry entries, a closed JSON Schema, 25 invalid variants and 25 path examples. Marked mixed account state, legacy paths and unverified toggles conservatively.
- Proposed the Swift package boundaries, single file owner, privacy limits, threat model, parser trials and milestone acceptance tests.
- No application code, installed command, entitlements, vendor configuration changes, iCloud container, external publication or release licence in this milestone.

[Validation results](TESTING.md) · [Security review](Docs/SECURITY_REVIEW_M0.md)
