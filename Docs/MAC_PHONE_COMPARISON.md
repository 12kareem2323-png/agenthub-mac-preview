# AgentHub • Choosing the Mac and phone design

**Karim Eldamaty · 18 December 2026 · Product research before preview 0.4**

Keep the existing SwiftUI Mac app. Put the project, account and next decision together. The most useful test is simple. Can someone switch from a personal project to a school project, answer one question and come back to the right draft without putting it in the wrong account?

## What changed after comparing the options

**1. Keep the Mac as the starting point.** A fork of Sozoro would give us a sophisticated phone interface quickly. Its current Mac builds leave Intel behind and its bridge can operate on files. A fork of CodexMonitor would introduce a second desktop stack and server. The existing app already has a signed-client handoff, reversible local shortcuts and builds for both Mac architectures. Keep those. Reuse design ideas and write the missing pieces in Swift.

**2. Give each project its own account choice.** Turnrail and CodexBar reduce repeated setup. The account picker should let the same project use multiple named registrations with one active choice. A draft belongs to a project and an identity. Switching should restore the matching draft and leave others alone. Never switch accounts to bypass a limit.

**3. Make the small screen useful on its own.** Start with the request that needs attention. Show the project, the intended account, what the agent asked and what the reply will do. Put the list beside the detail on iPad. A sample answer, a draft and an authorisation need different labels. Keep sensitive content off the lock screen.

## Twenty relevant open-source references

The links point to project documents and licence files checked for this review. The last column is a design recommendation. This is a selection from a wider search, not a claim to have found every app. No external executable was run. The comparison stage used source inspection. The subsequent preview incorporates the credited code listed below. The licence labels describe the files reviewed and are not a legal assessment.

| Reference | Useful interaction or pattern | Decision for this preview |
| --- | --- | --- |
| [Sozoro](https://github.com/K9i-0/sozoro/blob/main/README.md) · [MIT](https://github.com/K9i-0/sozoro/blob/main/LICENSE) | One conversation on the phone, more panes for files and changes on a large screen. | Keep the compact flow. A Flutter rewrite and a required bridge cost more than they solve here. The project lists 1.179.0 as the last Intel Mac release. |
| [Happy](https://github.com/slopus/happy/blob/main/README.md) · [MIT](https://github.com/slopus/happy/blob/main/LICENSE) | Its [native iOS target](https://github.com/slopus/happy/blob/main/packages/happy-ios/project.yml) includes phones and tablets. | Share selection and draft logic. Its OS baseline would leave older devices behind. |
| [HAPI](https://github.com/tiann/hapi/blob/main/README.md) · [AGPL 3](https://github.com/tiann/hapi/blob/main/LICENSE) | The [companion](https://github.com/tiann/hapi/blob/main/ios/README.md) distinguishes hosts and uses a hub and runner. | Separate an answer from an approval. Show exactly which Mac receives it. Avoid a second remote shell. |
| [Remodex](https://github.com/Emanuele-web04/remodex/blob/main/README.md) · [Apache 2.0](https://github.com/Emanuele-web04/remodex/blob/main/LICENSE) | Paired Mac, trusted reconnect and requests needing attention. | Keep the paired device visible. A genuine live status needs its bridge or a provider status signal. |
| [Pane](https://github.com/greenfield-inc/Pane/blob/main/README.md) · [AGPL 3](https://github.com/greenfield-inc/Pane/blob/main/LICENSE) | The same question appears on the desktop and a smaller companion screen. | Keep the question and the selected project together. Device delivery needs a real transport. |
| [OpenCodex](https://github.com/mjmkk/opencodex/blob/main/README.md) · [Apache 2.0](https://github.com/mjmkk/opencodex/blob/main/LICENSE) | Mobile worker, conversation history, file previews and command review. | Show context before a decision. Leave terminal and file operations to the Mac. |
| [Kiteline](https://github.com/hon6/kiteline/blob/main/README.md) · [AGPL 3](https://github.com/hon6/kiteline/blob/main/LICENSE) | Pairs the computer with a phone or tablet using a code. | Make pairing steps easy to revisit. Never put the pairing code in a public screenshot. |
| [Turnrail](https://github.com/kosukesaigusa/codex-turnrail/blob/main/README.md) · [Apache 2.0](https://github.com/kosukesaigusa/codex-turnrail/blob/main/LICENSE) | Account selection associated with folders and continuity between accounts. | Remember a project preference. Never rotate identities automatically or pass history between them. Its Mac targets Apple silicon. |
| [CodexBar](https://github.com/steipete/CodexBar/blob/main/README.md) · [MIT](https://github.com/steipete/CodexBar/blob/main/LICENSE) | [Named accounts and account visibility](https://github.com/steipete/CodexBar/blob/main/docs/codex.md). | Use short labels, hide identifying information by default and keep the account in view. No browser cookie access. |
| [Codex Account Switcher](https://github.com/edihasaj/codex-account-switcher/blob/main/README.md) · [MIT](https://github.com/edihasaj/codex-account-switcher/blob/main/LICENSE) | Profiles reduce the friction of changing work contexts. | Use a visible picker. Its own compatibility warning makes multiple modified desktop instances a poor basis. |
| [Chauffeur](https://github.com/cliq/chauffeur/blob/main/README.md) · [MIT](https://github.com/cliq/chauffeur/blob/main/LICENSE) | Groups projects, worktrees and CLI profiles. | Keep switching in the window. An embedded terminal and an Apple silicon requirement exclude some users. |
| [CodexMonitor](https://github.com/Dimillian/CodexMonitor/blob/main/README.md) · [MIT](https://github.com/Dimillian/CodexMonitor/blob/main/LICENSE) | Project navigation, pinning and separate conversations. | Keep drafts attached to their own project and identity. A local app server adds setup and trust decisions. |
| [CodMate](https://github.com/loocor/codmate/blob/main/README.md) · [Apache 2.0](https://github.com/loocor/codmate/blob/main/LICENSE) | Native project and session search. | Offer filtering and progressive access. Do not read unrelated local session histories. |
| [AgentHub by James Rochabrun](https://github.com/jamesrochabrun/AgentHub/blob/main/README.md) · [MIT](https://github.com/jamesrochabrun/AgentHub/blob/main/LICENSE) | Native agent sessions, changes and approvals. | Show the proposed change next to the decision. Identify Karim’s independent preview clearly because the names overlap. |
| [Vibe Kanban](https://github.com/BloopAI/vibe-kanban/blob/main/README.md) · [Apache 2.0](https://github.com/BloopAI/vibe-kanban/blob/main/LICENSE) | Separates planning an issue from starting an execution workspace. | Make a saved draft distinct from a request that has been sent. No automatic checkout or execution. |
| [Superagent Desktop](https://github.com/pungme/superagent-desktop/blob/main/README.md) · [MIT](https://github.com/pungme/superagent-desktop/blob/main/LICENSE) | Agent interface next to a browser or simulator. | Use an at-a-glance preview of the result. Avoid an embedded browser for sign-in. |
| [KeepingYouAwake](https://github.com/newmarcel/KeepingYouAwake/blob/main/README.md) · [MIT](https://github.com/newmarcel/KeepingYouAwake/blob/main/LICENSE) | Time-limited protection from idle sleep. | Give an end time and a stop action. Do not imply this wakes a powered-off Mac. |
| [Rulesync](https://github.com/dyoshikawa/rulesync/blob/main/README.md) · [MIT](https://github.com/dyoshikawa/rulesync/blob/main/LICENSE) | Maps shared instructions to different tools. | Preview each destination and skipped changes before writing. |
| [Ruler](https://github.com/intellectronica/ruler/blob/main/README.md) · [MIT](https://github.com/intellectronica/ruler/blob/main/LICENSE) | One rules source can be distributed to many clients. | Avoid claiming equivalent handling of per-tool features. Provide review and undo. |
| [OpenAI Codex](https://github.com/openai/codex/blob/main/README.md) · [Apache 2.0](https://github.com/openai/codex/blob/main/LICENSE) | Official client with [documented commands](https://learn.chatgpt.com/docs/app/commands) and [remote connections](https://learn.chatgpt.com/docs/remote-connections). | Hand off a reviewed request to the official client. AgentHub’s sign-in cannot switch the external app’s login. |

## What OpenAI actually supports

* **An account in AgentHub.** [OpenAI’s development guide](https://developers.openai.com/cookbook/articles/sign-in-with-chatgpt) describes a local and open-source route for eligible users. It requests permission to use a ChatGPT plan. This does not import conversations. [Registration](https://developers.openai.com/siwc/token-sharing-open-source/sign-in) uses a system browser, a local callback and a client ID issued by OpenAI. Never request existing login files, session cookies, passwords or API keys.
* **Several registrations.** The [session guide](https://developers.openai.com/siwc/token-sharing-open-source/profiles-and-sessions) binds a registration to the verified user and workspace. Two can have the same email. Store them separately. Show the local nickname and distinguish signed out, waiting for authorisation and connected. Follow the [usage guidance](https://developers.openai.com/siwc/ui-ux-guidelines) and offer [usage settings](https://chatgpt.com/settings/usage).
* **The other app.** [ChatGPT web and mobile](https://help.openai.com/en/articles/20001068-using-multiple-chatgpt-accounts-on-web-and-mobile) support two simultaneous logins where enabled, one active at a time. [Desktop commands](https://learn.chatgpt.com/docs/app/commands) document opening drafts and conversations. I found no documented account selector in those links. Before going there, check the account and workspace in the receiving app.
* **The real phone connection.** [OpenAI remote setup](https://learn.chatgpt.com/docs/remote-connections) needs matching accounts and workspaces, private pairing and an awake, connected Mac. [Apple’s network wake setting](https://support.apple.com/en-gb/guide/mac-help/mh27905/mac) is conditional. It cannot promise remote access from another country. [Claude’s own Remote Control](https://code.claude.com/docs/en/remote-control) also depends on a running host. Keep setup specific to each provider.
* **The Mac permission boundary.** [Apple’s sandbox guide](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox) distinguishes outgoing requests from an incoming listener. Open only the loopback address while a login is pending. Check OpenAI’s [discovery record](https://auth.openai.com/.well-known/openid-configuration) against the expected issuer and endpoints. Use [Keychain](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains) and fail closed on a storage error.
* **Delivery on the phone.** Safari can add a web app on [iPhone](https://support.apple.com/en-gb/guide/iphone/iphea86e5236/ios) or [iPad](https://support.apple.com/guide/ipad/ipad8f1f7a29/ipados). A [native device build](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) needs Xcode, signing, pairing and a device test.

## Positioning and evidence

AgentHub should help someone with 10–20 Mac projects answer “Which project is this, who am I signed in as, and what happens if I continue?” It can keep that context visible when switching from a large screen to a small one. The file stays on the Mac. A phone request must not turn into an unreviewed shell command. Project settings and ChatGPT credentials have different lifetimes, so undoing a shortcut must never restore an old credential.

Confidence is high for the documented account and platform requirements. Confidence is moderate for the UI decisions because this comparison used first-party documentation and selected source files. No physical phone, real login or independent comparison of execution speeds was part of this review. The separate [configuration review](RESEARCH.md) covers MCP managers, dotfile tools, rule formats, agents’ settings and local safety.

The accompanying [source index](COMPARISON_SOURCES.json) records the checked GitHub paths and content hashes. These are file hashes, not release IDs.

## What was used in preview 0.4

We inspected the published Swift files directly. There was no need to extract a binary or decompile an installed application. Five projects supplied modifiable code. The [credits](../Prototypes/MacPreview/Support/Licenses/CREDITS.md) identify exact snapshots, changed files, licences and notices. The other rows describe research.

| Source | Adaptation | AgentHub behaviour |
| --- | --- | --- |
| CodMate | Native search, selected rows and focus controls | Search by project or account and expand the editor without losing the selected project. |
| CodexBar | Labels and compact account layout | Keep account choices readable and replace names with numbers when sharing the screen. |
| Turnrail | Account preference order | A saved project choice takes priority over a default. A suggested route never triggers a login. |
| Remodex | Mobile search, inbox rows and draft tray | Filter questions, check the profile and review a local reply before saving it. |
| James Rochabrun’s AgentHub | Project preview card | Preview the project and draft state before switching context. |

The device-owner lock, the app-specific account storage and its OpenAI login flow are implemented here. They do not read another app’s sessions, copy authentication files or require reverse engineering.
