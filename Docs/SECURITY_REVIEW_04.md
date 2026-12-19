# Security and privacy in preview 0.4

Karim Eldamaty · 18 December 2026 · Local engineering review

## What the lock covers

The release Mac app starts with a device-owner check. It installs the workspace and loads personal project and account lists after the first successful unlock. The lock removes the workspace and private sheets, stops editing, clears the window undo stack and hides a revealed email. A failed or cancelled challenge stays locked. A late response from an invalidated challenge cannot unlock the next session. An authenticated return can restore an incomplete shortcut form or account entry, never automatic approval.

Use **Control–Command–L** or the lock button. Leaving the app, hiding or minimising the window, sleep, display sleep, changing the active login and five minutes of inactivity also lock it. Only input activity inside this app is counted. The timer does not inspect keystrokes. A separate timed keep-awake request can continue while locked. It expires on schedule or when the app quits. It cannot wake a sleeping Mac.

The phone source covers inactive scenes, closes review sheets and locks on background or protected data loss. The implementation uses [Apple’s device-owner policy](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication), which permits an Apple-managed password or passcode fallback. The enrolled hardware decides whether a biometric check is available. The app receives a result. It never collects a face image, fingerprint or system password.

An interface lock reduces accidental viewing. It is not disk encryption or protection against an administrator, a modified binary, another app signed into the same service or someone who knows the Mac password. Earlier AgentHub previews lack this lock and may share the shortcut container. Keep personal data out of earlier versions. Lock macOS when leaving the computer. The app cannot erase screenshots or data already copied to the clipboard. The app does not change FileVault or macOS login settings.

## Where information goes

| Information | Storage and lifetime |
| --- | --- |
| Project names, folder paths and local chat IDs | The Mac app’s local shortcut history, including up to 50 reversible changes. Actual file contents are not copied. Treat paths as private. |
| ChatGPT account and workspace nicknames | A separate local account list, routing hashes and up to 25 previous states. Removing a label does not remove the old label from undo history. Masking names changes the display. |
| Requests and example replies | Process memory only. The device lock hides these drafts. Quitting clears them. A changed project destination or removal can clear a draft. |
| Credentials and signed identity | Non-synchronising Mac Keychain items. A separate registration for each account. No credentials in undo, preferences, project JSON or diagnostics. The local ad-hoc build uses the login keychain. Signing changes may cause a Keychain prompt. |
| Clipboard and handoff | Explicit copy uses a local Mac pasteboard. Other Mac apps may read it. Check the destination and sign-in yourself. A project handoff uses the verified OpenAI app. The person operating Codex decides whether to send the request. |
| Phone and web examples | Synthetic labels, projects and replies. No transfer of Mac project data, pairing codes or credentials. No remote shell or command approval. |

## Optional sign-in

The Mac app uses [OpenAI’s local client flow](https://developers.openai.com/siwc/token-sharing-open-source/sign-in) and [separate registrations](https://developers.openai.com/siwc/token-sharing-open-source/profiles-and-sessions). An account nickname alone is an offline label. The OpenAI page controls eligibility, identity and permission. It may request ChatGPT plan access. No prompt is submitted by this build and signing in does not bring in conversations or set the receiving desktop account.

- Verify discovery against fixed HTTPS endpoints. Disable HTTP redirects on the token transport, cookies, cache and automatic credentials.
- Bind a single short-lived sign-in listener to numerical IPv4 loopback with an operating-system-selected port. Require the expected Host, path, state and response parameters. Reject duplicate or tampered values. Stop on completion, cancellation or timeout.
- Use fresh random state, nonce and PKCE S256. Validate the returned signed identity with OpenAI public keys and check the account binding. Store a registration and token update as one Keychain item. Serialise rotating credentials and fail closed if a Keychain operation fails.
- Initiate a browser sign-in from a user action only. Reuse the issued registration. On sign-out, ask OpenAI to revoke the refresh token and report any local-only sign-out. Keep the registration separate from personal drafts and never restore credentials through undo.
- The GUI has App Sandbox, outgoing networking and incoming networking for the local sign-in return. Apple’s network entitlements themselves are broader than the narrow use in the source. No project file access entitlement, iCloud container, shell integration or accessibility permission was added. The optional CLI has App Sandbox only.

## Verification and outstanding work

The [test guide](../TESTING.md) covers the isolated authentication test build, native input and sheet checks, sample data, signing checks and network probe. The simulated authentication results are compiled only into a separate test build. A production smoke check loads bundled examples only, exits without a user workspace and never signs in. Do not ship the diagnostic executable.

Before distribution, use a trusted Apple signing identity, complete notarisation and recheck the Keychain upgrade path. Verify a real Mac authentication and account round trip, iPhone and iPad owner prompts and task-switcher protection, VoiceOver, a physical Intel Mac and a first-generation M1. Audit app support files, memory and logs with controlled data. Never use wallet secrets or account credentials as test content. This review is not an external security audit.
