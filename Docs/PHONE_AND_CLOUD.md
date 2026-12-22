# Leaving the Mac at home

**Preview 0.6.0** · A Mac can show a list of selected names as a QR code. On iOS the user can scan or type names, check them, keep a draft for each project and optionally remember the list. This is a one-time import. It cannot authenticate a computer, move a draft, wake the Mac or edit files. [How to try it](../Prototypes/PhonePreview/README.md) · [What is stored](../PRIVACY.md)

**M0 proposal · 18 December 2026**  
Target iPhone and iPad from the first release. The Mac owns the live project. The phone helps the user respond while away. A server switch, a question and a request to run a command get different controls.

## What could work today

The following are existing provider features, checked in their documentation. No account was connected and no remote session was started for this review.

| Client | Supported route | Boundary for AgentHub |
| --- | --- | --- |
| OpenAI Codex | The [desktop and mobile connection guide](https://learn.chatgpt.com/docs/remote-connections) covers pairing ChatGPT on iOS with an awake, signed-in Mac in the same workspace. It supports follow-ups and questions. The host enables remote control in Connections and shows a QR code. | Make the provider route easy to find. The [App Server](https://learn.chatgpt.com/docs/app-server) has experimental user-input requests, but the same mechanism can also approve side effects. A request being resolved can mean it was cleared. It does not prove an answer was accepted. |
| Claude Code | [Remote Control](https://code.claude.com/docs/en/remote-control) can forward questions to mobile or a browser while the local process stays alive. Plan and organisation settings matter. | Use the vendor session for ordinary chat. [Hooks](https://code.claude.com/docs/en/hooks) can answer some structured questions within an explicitly configured workflow. Adding a hook changes execution and needs separate approval. |
| Claude Desktop | [Desktop extensions](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop) and [account connectors](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp) use different paths. | A local JSON file gives no demonstrated right to intercept or answer an existing conversation. No generic attach support claimed. |
| Gemini CLI | Its [question tool](https://geminicli.com/docs/tools/ask-user/) and [ACP integration](https://geminicli.com/docs/cli/acp-mode/) describe structured interaction with a client. | An existing unrelated terminal session remains outside the app. [Consumer login changed in June 2026](https://developers.google.com/gemini-code-assist/docs/deprecations/code-assist-individuals). Verify local version and account. |
| Google Antigravity | [Remote Control](https://antigravity.google/docs/remote-control/) offers a browser route for an existing desktop or CLI session and optional mobile notifications. | Direct the user to the official dashboard. Never collect the provider's session URL, account token or pairing code. |
| Cursor / Grok Build | [Mobile features](https://docs.grok.com/build/agents-window/cloud-agent/mobile) depend on the surface and provider. | Explain when context may be processed in the provider's cloud. Keep this separate from the private AgentHub queue. |
| Windsurf / Devin | [Import settings](https://docs.devin.ai/cli/reference/configuration/read-config-from) establish local compatibility. | No mobile session API inferred from those settings. Route users to the owning client. |

For free-form instructions, use a provider's own conversation where supported. AgentHub can show how to reach it without opening a hidden connection. An exact session deep link needs a documented, tested route. An untrusted repository can never supply a link to open automatically.

### Try a harmless question in the original app

These are optional provider features. They give the provider's own client more access than the proposed fixed-choice inbox. Check the account, workspace, plan and organisation rules before deciding whether to enable one. This review did not turn any of them on.

1. **OpenAI first.** In the ChatGPT desktop app, open **Settings → Connections → Control this Mac or PC**. Choose **Set up** or **Add**. Review the access and pair using the QR code in the official ChatGPT mobile app on the same account and workspace. Look for **Codex** on iOS, or **Remote** on older interfaces. The host must stay awake, online and signed in. [OpenAI setup and disconnection guide](https://learn.chatgpt.com/docs/remote-connections).
2. **Claude Code.** In an eligible existing session, use `/remote-control` or `/rc`, review the confirmation and find that same session on mobile or the web. The local process must remain open. This is scoped to Claude Code, including a supported Code session in the Desktop app. [Claude Code instructions](https://code.claude.com/docs/en/remote-control).
3. **Antigravity.** In the desktop app, check **Settings → Application → Enable Remote Control**. If appropriate, use the official dashboard linked from [Google's setup guide](https://antigravity.google/docs/remote-control/) in a browser on the phone or iPad. Sign in to the same account and verify the machine name.

For a first test while still at home, use an empty project with no confidential data. Ask the agent to ask which of two fictional headings to use and wait without writing files or invoking tools. Confirm the same session and the same question appear on both devices. Answer once, check that the Mac received it, then review paired devices and remove access if the test was temporary. Keep pairing codes private.

## A proposed question inside AgentHub

**Example** · A user leaves the Mac exporting a report. The workflow needs a paper size. The phone shows **Report export** and **Choose page size** with **A4** and **Letter**. It returns a choice ID. The local workflow maps that ID to the chosen paper size. The phone never receives the report.

| Step | Mac | iPhone or iPad |
| --- | --- | --- |
| 1 · Pair in person | Unlock and confirm a one-time pairing code and matching device fingerprints. Approve one device for a chosen profile. | Authenticate locally and compare the same code. Each device owns independent keys. |
| 2 · Allow one job | Choose a trusted integration, job and question template before leaving. By default, require confirmation on the Mac. An optional session grant can allow just these one-time choices until a specified time. | Show which Mac, profile and job the permission covers. A grant for questions cannot authorise a configuration change. |
| 3 · Wait | A participating local workflow requests a registered question through an approved adapter. The Mac checks the template, sender and pending request before publishing a redacted record. | A generic notification says a decision is needed. Unlock to see the safe labels and expiry. |
| 4 · Answer | Keep the original request open. If the job changes, cancel the pending question. | Re-authenticate for a remote-only answer, select one offered choice and sign the reply. Show **Queued** until the Mac acknowledges it. |
| 5 · Deliver once | Validate pairing, grant, freshness, question digest and live job identity. Ask locally unless the exact question class was pre-approved. Atomically consume the ID before delivery. | Show **Received by Mac** and then **Accepted by workflow** only with the corresponding evidence. On uncertainty, show **Check on Mac**. |
| 6 · Close | Expire outstanding choices, invalidate cancelled requests and record the redacted outcome. | Remove the action and show the outcome. A second device cannot answer the same question again. |

**Practical integration path.** A future CLI subcommand could let an already running, user-approved workflow wait for a predefined choice and receive a small typed result. It would have no command argument, arbitrary prompt string, path, environment expansion, callback URL or tool invocation. This gives a controlled test case even without access to closed desktop sessions. The Mac app would authenticate the local channel and validate a per-job grant. A signed CLI by itself does not identify who called it. Bind the grant to a local job capability held off the command line, reject unknown callers and deny requests on doubt. This channel needs a separate security review before implementation.

Start with fixed, localised templates. Never try to decide from arbitrary prose whether a prompt is safe. A label like “Continue” could mean granting permission to deploy. Security, purchases, access, execution, account changes, deletion, free text and any unknown question stay with the original client. No terminal input emulation, clipboard injection, process inspection, port forwarding or Accessibility control.

### The queue contract

- Use the user's [private CloudKit database](https://developer.apple.com/documentation/cloudkit/ckcontainer/privateclouddatabase). Pair devices out of band. Pin public keys locally and keep private keys in [Keychain](https://developer.apple.com/documentation/security/keychain-services). Use reviewed [CryptoKit](https://developer.apple.com/documentation/cryptokit) signing and encryption APIs with independent keys for each purpose. Never treat an iCloud record as proof of pairing.
- Use opaque record names and an authenticated, encrypted payload per recipient. Include a format version, message type, pairing generation, device and host IDs, opaque job and profile IDs, request ID, nonce, issuance, expiry and digest of the exact pending action. Bind the selected ID and original digest into the signed response. Reject unrecognised fields, invalid encodings and oversized records before use. Choose one canonical encoding with cross-device test vectors before M9.
- Propose a five-minute maximum per reply with bounded clock skew. The Mac enforces an independent monotonic deadline while running. Expire on restart or uncertain time. Keep a local durable record of consumed IDs through the replay window. Two replies race for one claim. If delivery is interrupted, reconcile with the workflow or require a fresh question. Never retry an ambiguous side effect automatically.
- Devices authenticate with [biometrics or passcode](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication) on return from background. Hide the app switcher preview. Require a fresh biometric check for unattended answers or fall back to Mac confirmation. Revocation rotates the pairing generation and affected keys, cancels pending work and requires new enrolment. A lost device may retain information already decrypted.
- [CloudKit sync timing](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5) depends on system conditions. Treat push as a hint, fetch signed state and show the last successful sync. A sleeping Mac, disconnected network, quota failure or closed job can leave the phone waiting. Expiry never becomes approval.
- Server and profile requests always lead to the Mac's normal preview and confirmation in this design. A reply grant cannot bypass a ChangeSet. A phone never opens a shell or receives file bytes.
- [Enabling CloudKit](https://developer.apple.com/documentation/cloudkit/enabling-cloudkit-in-your-app) involves developer membership and permissions, adds Push Notifications and can create a container that cannot be renamed or deleted. Obtain approval for the final identity, capabilities and network scope first. Nothing was provisioned at M0.

## Link files from more than one cloud

Use **Add folder** for an existing Finder location. Put a provider, account nickname, profile and project on each grant. For example, **Personal / iCloud Drive / Sketches** and **Work / OneDrive / Reports** can appear in the same library while keeping separate permissions. The default view contains only the active profile. A combined view requires an explicit choice of roots and remains read-only.

| Location | What the provider establishes | Proposed behaviour |
| --- | --- | --- |
| [iCloud Drive](https://support.apple.com/en-gb/guide/mac-help/mchl1a02d711/mac) | Finder can present items before local download. | Show **Online only** and point to Download Now or Keep Downloaded. |
| [Google Drive for desktop](https://support.google.com/drive/answer/12178485?hl=en-GB) | Streaming on modern macOS can use File Provider. | Accept only folders already available to the user in Finder. Preserve the provider and account label. |
| [OneDrive](https://support.microsoft.com/en-us/onedrive/save-disk-space-with-onedrive-files-on-demand-for-mac) | Opening an online-only file can cause a download. | Do not read for a preview, thumbnail or hash until requested. |
| [Dropbox](https://help.dropbox.com/installs/dropbox-for-macos-support) | File Provider support and location depend on the installation. | Use the selected bookmark and availability state. Never guess a Dropbox path. |

### What happens to files an agent creates

1. Choose a **Project** root for recognised rules and MCP files, or an **Outputs** folder for reports, images, code and other agent deliverables. In an output folder show metadata only, with optional user labels. A filename or modification time cannot identify which agent made it. Mark unconfirmed origins as **Unknown**.
2. Watch for changes and reconcile them with a bounded scan. Use [coordinated metadata-only reads](https://developer.apple.com/documentation/foundation/nsfilecoordinator/readingoptions/immediatelyavailablemetadataonly) where available. Even [enumerating a folder](https://developer.apple.com/documentation/fileprovider/synchronizing-the-file-provider-extension) can contact the provider. Explain this before linking. Do not descend into unavailable directories or open unknown files in the background.
3. Show **Local**, **Online only**, **Unavailable**, **Changed elsewhere** or **Availability unknown**. Start with provider-managed folders read-only. Reveal in Finder for user-initiated download. Recheck identity and availability before opening. A missing placeholder never means the file has been deleted.
4. Keep outputs distinct from live settings. A deliberate **Add custom file** can opt a safe text file into a separate reviewed workflow. No cross-provider copy, moving, automatic mirroring, implicit publishing or sync of credentials. Future export to a shared folder must name its provider and warn who else might see it. Provider-specific write tests come first.
5. **Unlink** revokes the bookmark and removes local indexing through a reviewed change. It never deletes the provider's files. Revoking a grant cannot recall files the provider already shared.

This design covers multiple accounts that expose folders to Finder. Web-only storage, arbitrary provider APIs and automatic access to every account would need new credentials, network permissions and a separate decision. CloudKit carries only the companion's restricted messages. It is separate from cloud file storage.
