# AgentHub privacy

## Preview 0.6.0

The Mac stores shortcut names, destinations and saved account choices inside its sandbox. These lists include undo history. Removing a shortcut from the current list can leave it in history. Your drafts, example replies and local writing suggestions stay in the running app. Quitting clears them. Switching accounts keeps each draft with its original project and label.

The optional browser sign-in stores a separate registration and credentials per account in the Mac Keychain. The Mac hands an unsent draft to the desktop app only after you choose to proceed. A local clipboard copy may be visible to other Mac applications. Check which account is active in the receiving app.

You can run **Tidy spacing** without a model. When you confirm a download, AgentHub requests the selected model from the Ollama registry. The registry can direct that request to its fixed Cloudflare storage address. Both services can see the model request and network information such as your IP address. AgentHub forwards no account details, cookies or project text. A file you choose instead is read for a verified copy, with no persistent file bookmark. The model stays in the sandbox until you remove it. A local task uses only the text shown to you and a short instruction. No project folder, account credentials or conversation history is uploaded by the local engine.

**Moving names.** On the Mac, select project names and check the list before showing a QR code or copying text. The code contains a format label and the selected names as readable text. The QR preview closes after 90 seconds or when you leave the app. A photo or copy of the code still works. Keep sensitive names out of it. Neither folders nor account data are part of the format. Clipboard copies on the Mac may be available to other apps and devices.

**Browser samples.** The showcase has seven fixed QR images for the three example projects. Only the selected example titles and the format label are in the code. Showing one gives the browser no camera access. Choosing **Add to demo** changes the browser example only. A separate review in the installed companion adds names on that device.

**Camera.** The iOS app only asks for camera access after **Scan from Mac**. It uses Apple's [live scanner](https://developer.apple.com/documentation/visionkit/scanning-data-with-the-camera) for QR codes. AgentHub does not record or upload images. A scan fills an editable field. Check the account and names before adding them. You can always type a list instead. Scanning grants no access to a computer.

**Remember names on this device.** This choice starts off. Turning it on and confirming covers all current and future local account nicknames and project names on that device. The file sits in private Application Support. It uses [complete file protection](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/completefileprotection) and encryption with a separate [passcode-dependent key](https://support.apple.com/guide/security/keychain-data-protection-secb0694df1a/web) in the device Keychain. AgentHub marks its folder, staging file and saved list for [backup exclusion](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup). Apple's exclusion flag is advisory. The key is restricted to that device. Removing its passcode may make the list unreadable. There is no recovery service.

Unlock to reopen saved names. The file leaves out request text, replies, account credentials, pictures, folder locations, selected account, app state and device identifiers. **Hide names** is a temporary display option. To remove the saved list and its key, turn off saving in **Accounts** and confirm. The open session keeps its names and drafts until you quit. If saving or removal fails, AgentHub shows a warning. An unreadable file is never automatically replaced.

On iPhone and iPad, **Compose** keeps a temporary request for each project under its label. Each label also has a quick draft. The review shows the full text, including a standard instruction. Only the copy button uses the device clipboard. The app asks iOS to [keep this copy local](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/localonly) and [expire it after two minutes](https://developer.apple.com/documentation/uikit/uipasteboard/optionskey/expirationdate). Copying replaces the previous item. Other apps may receive the text. Expiry cannot remove a copy that another app has already saved. The keyboard and any dictation service follow the device settings. Never enter a password, login code, private key or wallet recovery phrase.

The phone and tablet inbox, Mac team preview and website use examples. They do not exchange data with one another. The website has no analytics or background requests. A hosting service can log visits to the page. The browser example clears on reset or reload.

[Read the security and storage review](Docs/SECURITY_REVIEW_06.md) or [check local model limits](Docs/LOCAL_AI.md).

## Historical behaviour in preview 0.4

The Mac app opens locked. The shortcut and account lists live in the local sandbox with previous states for undo. This metadata can contain paths and names. The interface lock does not encrypt it. No account is required for drafts. Optional OpenAI browser sign-in uses Mac Keychain. A Mac password, fingerprint, face image or device passcode never enters an AgentHub form. The account and shortcut histories contain no login tokens. Quitting clears temporary drafts. Copying text and opening a desktop conversation are explicit handoffs.

[Read the 0.4 security and data guide](Docs/SECURITY_REVIEW_04.md) for storage, clipboard, protected windows, device behaviour and limitations.

## Earlier design for later milestones

**M0 privacy design · 18 December 2026**  
There is no running AgentHub service at this milestone. This document defines requirements for a future release. The Mac utility should work locally without an AgentHub account, analytics or a connection to an AI model.

## Choose what the app can see

Use the Mac folder picker for each project or output collection. Select personal settings separately. An approved project is still untrusted until reviewed. A profile is a group of choices about files. Your agent keeps its own sign-in. AgentHub will never request a provider password, look through login databases or try to retrieve authentication tokens from another application.

| Data | Intended location | Handling |
| --- | --- | --- |
| Original instructions and server settings | In their existing user-selected locations | Read only recognised, approved files. Change only after a preview, explicit approval and protected backup. Some other programs store plaintext secrets in those files. The app cannot undo earlier exposure. |
| Folder access | Mac sandbox container, scoped bookmark per grant | Keep local. Re-authorise stale or moved locations. Unlinking stops access and removes local references under a reviewed change. |
| Index, profiles, history and rules | Protected local application storage outside shared roots | Use opaque IDs and local relative references. Separate profiles. Store protected drafts, no automatic saves to the real file. No login material. |
| New secret values and private keys | [System Keychain](https://developer.apple.com/documentation/security/keychain-services) for the relevant device | Use opaque references elsewhere. No preferences, shared folders, cloud snapshots, logging, exports or automatic copying. Stop if Keychain is unavailable. |
| Undo | Protected local history with original identity, time and reason | Keep at least the last 50 changes per file. Separate confidential fragments into Keychain-backed references. Confirm restoration and retention changes. |
| Activity and diagnostics | Redacted local events and an explicitly saved ZIP | Use structured categories, safe IDs and fixed messages. Allow the user to inspect a report first. No file bodies, parameters, URLs, environment values, usernames, client names or raw errors. No upload button. |
| Output folders | Existing Finder locations | List approved metadata. Do not infer which model created a file. A filename can be private. Never mirror whole folders or transfer them to a different account. |
| Companion | Private CloudKit records plus a device-protected local cache after opt-in | Only approved labels or aliases, opaque IDs, status, times and fixed choices. No file contents, absolute paths, command lines, unrestricted prompts, secrets or grants. |

## Why a backup needs special care

A copy of a configuration can contain the same API key as the original. File permissions alone would leave a second copy. The proposed writer uses a protected in-memory document and creates a recoverable local record in which secret fragments are replaced with opaque references. Store each protected fragment only in Keychain, including its original byte representation if required for exact restoration. Verify reconstruction against the original digest in memory before saving. Keep confidential non-secret text encrypted locally using a device-bound key.

If a file may hold credentials that cannot be classified safely, a secret fragment is too large or the backup cannot be reconstructed, refuse the write. Never save a less protected fallback. Exclude mixed account files altogether. If an agent cannot resolve a reference, explain that limitation and leave its original value untouched. A Keychain reference cannot be pasted into another tool and assumed to work.

Only an explicit local reveal can show a protected value. Hide it again after a short interval, on focus loss or when the window closes. Never expose hidden text through accessibility labels, recent items, thumbnails, error messages or a copy action. No app can guarantee control of screenshots or external tools after a deliberate reveal. Avoid crash reporting by default and test synthetic secrets against failure output.

## What can leave the Mac

**AgentHub's optional companion** would use the user's [private iCloud database](https://developer.apple.com/documentation/cloudkit/ckcontainer/privateclouddatabase) after consent. Server, profile, job and project names default to safe aliases. Show the exact outgoing preview first. Pair devices locally and send a minimum encrypted, signed message. Delivery can be delayed. A server or profile request needs a new review on the Mac.

**Existing cloud folder providers** may transfer data when Finder enumerates folders or materialises files. Their sharing settings and retention apply. Link only specific folders and warn before any action that could sync. Initial provider support is read-only. No direct Google Drive, Microsoft, Dropbox or AI-provider API calls are planned.

**Other apps** have their own privacy terms. If you choose to reply through ChatGPT, Claude or Antigravity, that interaction belongs to the provider. AgentHub cannot grant or revoke its access. A copied diagnostic report also leaves the app's control when you send it yourself.

## Removal and retention

Pairing revocation takes effect on the Mac first, cancels outstanding questions and rotates the relevant keys. Previously displayed information may remain on another device. Closing a grant must stop watches and clear authorised access. Removing indexed data, journal history or keys needs its own reviewed action because it can destroy the ability to undo. Never delete a provider's original file as a side effect of unlinking. No automatic purge schedule has been approved.

[Threat model](THREAT_MODEL.md) · [Detailed companion design](Docs/PHONE_AND_CLOUD.md)
