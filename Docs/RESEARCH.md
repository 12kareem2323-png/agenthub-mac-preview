# What existing tools already do

**18 December 2026 · Milestone 0 · Product and source review**

Build a native Mac utility around one question. **If I make this change, which tools, projects and people could it affect?** A list of MCP switches by itself gives little reason to install another app. Existing products already offer previews, mobile replies and server management. A useful difference is to explain changes across shared rules, settings and linked folders, then make each one reversible.

I checked first-party documentation, public project descriptions and selected source files. The links below establish the advertised behaviour or the particular code path described. The last column is a design judgement. Evidence is strongest for documented formats, weaker for interactions between clients and untested for real-device behaviour. No third-party agent or server was run.

## Direct alternatives

| Product | What works well | Limitation and decision for AgentHub |
| --- | --- | --- |
| [AgentHub for Xcode](https://apps.apple.com/sg/app/agenthub-for-xcode/id6802938470?mt=12) | Already brings Codex, Claude Code and Antigravity settings together with backups, file grants and linked skills. | The listing targets Xcode's agents. Make ordinary projects, differences between profiles and linked storage clearly visible. Choose a different public identity. |
| [AgentHub for Mac](https://www.agenthubmac.com/) and its [source](https://github.com/jamesrochabrun/AgentHub) | A native workspace for live sessions, worktrees, terminals and diffs. | It launches sessions. Borrow its visible pending-work state and keep execution with the original client. A [separate CLI](https://wiki.theagenthub.app/CLI-Reference) also uses the proposed command name. |
| [KyttoMCP](https://github.com/heyitsjakub/KyttoMCP) | Close match for server management, with a client matrix, conflict checks, profiles, restart notices and undo. | Its [Mac design](https://github.com/heyitsjakub/KyttoMCP/blob/main/macos/README.md#6-critical-safety-rules) describes backups that can contain secrets and an optional gateway that launches servers. Borrow the matrix. Keep credentials out of history and omit the proxy. |
| [Conductor](https://github.com/aryabyte21/conductor) | Resolves secrets from a vault and attempts rollback after a failed sync. | The reviewed [sync path](https://github.com/aryabyte21/conductor/blob/main/apps/desktop/src-tauri/src/commands/sync.rs#L226-L244) can put values in the environment map, which its [serializer](https://github.com/aryabyte21/conductor/blob/main/apps/desktop/src-tauri/src/config/serializer.rs#L563-L576) can then write. Test the actual output, including backups. |
| [Docker MCP Toolkit](https://docs.docker.com/ai/mcp-catalog-and-toolkit/toolkit/) | Groups tools by profile and uses a [gateway](https://docs.docker.com/ai/mcp-catalog-and-toolkit/mcp-gateway) to manage container execution. | [Stored credentials](https://docs.docker.com/ai/mcp-catalog-and-toolkit/faqs/) can outlive removal. Show switching off, deleting and revoking as separate actions. Leave container management to Docker. |
| [Arca](https://github.com/Scoheart/arca) | A launcher that associates resources with each agent and supports several [credential stores](https://github.com/Scoheart/arca/blob/main/apps/website/en/guide/models.md#credential-stores). | Its model and launcher features need broader access. Explain unsupported combinations without collecting provider logins. |
| [HAPI](https://github.com/tiann/hapi) | [Mobile UI](https://github.com/tiann/hapi/blob/main/docs/guide/native-apps.md) and [question handling](https://github.com/tiann/hapi/blob/main/docs/api/native-companion-contract.md) distinguish a user question from a permission request. | Its runner and terminal reach beyond the proposed scope. Borrow pairing, pending IDs and stale-answer handling. Keep private question text off the lock screen. |

## Rules, diagnostics and file management

| Product | What works well | Limitation and decision for AgentHub |
| --- | --- | --- |
| [Ruler](https://github.com/intellectronica/ruler) | Maps shared rules to many clients and offers previews, backups and revert. | Some translations cannot express every source feature. Show unsupported fields before generating anything. |
| [Rulesync](https://github.com/dyoshikawa/rulesync) | Separates generation from [dry runs and CI checks](https://rulesync.dyoshikawa.com/guide/dry-run). | A symlink outside the output root can warn while the check passes. Distinguish skipped files from up-to-date files in the app and CLI. |
| [agent-sync](https://github.com/LittlePeter52012/agent-sync) and [Installory](https://github.com/william-ricchiuti/Installory) | The former centralises rule and MCP ownership. The latter demonstrates a read-only Mac inventory. | Central copies can obscure the source. Broad discovery can reveal unrelated projects. Show file ownership and keep each folder grant narrow. |
| [MCP Inspector](https://modelcontextprotocol.io/docs/2026-07-28/tools/inspector) | Makes protocol discovery, tool lists and live tests observable. | It can start a process, call tools and, without a system keychain, fall back to a local secrets file. Learn its diagnostic sequence without bundling or invoking it. |
| [chezmoi](https://www.chezmoi.io/what-does-chezmoi-do/) | Combines templates and secret providers with a deliberate [diff step](https://www.chezmoi.io/reference/commands/diff/). | [Scripts](https://www.chezmoi.io/user-guide/use-scripts-to-perform-actions/) are useful for machine setup but dangerous in a cloned rule library. Support declarative inclusion only. |
| [Mackup](https://github.com/lra/mackup#copy-mode) | Links selected app settings to storage and documents copy mode. | Symlinks can behave poorly with Mac preferences. Default to reviewed copies, with no automatic cloud backup of live settings. |
| [Konfig](https://github.com/Kogumelo/konfig/tree/a10c5f76b6853a7700e0b930a2c50335828f3c3b) | A native inspector with source ranges for small edits. | Its [limitations](https://github.com/Kogumelo/konfig/blob/a10c5f76b6853a7700e0b930a2c50335828f3c3b/README.md#L223-L265) include duplicate JSON names and some comment loss. Require strict parsing, drafts and explicit Save. |

**One important protocol change.** A diagnostic that only sends `initialize` may reject a working modern server. The [July 2026 specification](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning) uses per-request metadata and specifies `server/discover` for modern servers. The [November 2025 lifecycle](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle) required initialisation. M8 should separate static checks from any future approved live probe. Never call a tool just to test availability.

## What should feel familiar on Mac

| Reference | Keep | Draw a limit |
| --- | --- | --- |
| [Alfred](https://www.alfredapp.com/help/getting-started/cheatsheet/) | Type to filter, Return to select, Escape to step back. | In a settings manager, Return should open the preview before a write. |
| [Dato](https://sindresorhus.com/dato) | A glanceable menu item with a shortcut to detail. | A busy menu bar has limited space. Show the active profile and pending count, with no question text. |
| [TinkerTool](https://www.bresink.com/osx/TinkerTool.html) | Separate restoring previous preferences from returning to system defaults. | A setting may depend on OS or host version. Mark unsupported options explicitly. |
| [System Settings](https://support.apple.com/en-gb/guide/mac-help/mchl8d10839d/mac) | Search across categories and return to the exact item. | Search history and recent files must stay within the active profile. |

## What the agents already provide

| Client | Existing control | Work left for AgentHub |
| --- | --- | --- |
| [OpenAI Codex](https://learn.chatgpt.com/docs/extend/mcp) | Local clients share MCP configuration, with per-server settings and authentication controls. | Explain trusted project layers and which other clients might see an edit. Leave OAuth to the client. |
| [Claude Code](https://code.claude.com/docs/en/mcp) | The `/mcp` panel can disable a server per project. [Memory controls](https://code.claude.com/docs/en/memory) help identify instruction files. | Distinguish disabled, awaiting trust and shadowed. Never change the account file to simulate a project preference. |
| [Claude Desktop](https://support.claude.com/en/articles/10949351-getting-started-with-local-mcp-servers-on-claude-desktop) | Manages local extensions and separate [remote connectors](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp). | Clearly label the smaller set of manually configured local servers. |
| [Gemini CLI](https://geminicli.com/docs/tools/mcp-server/) | Has session and persistent switches. Google describes a [move to Antigravity](https://geminicli.com/). | Preserve existing projects and show the effect of a global switch on repeated names. No automatic migration. |
| [Antigravity](https://antigravity.google/docs/mcp/) | Offers an MCP manager, status and a native flag. | Explain shared instruction files, rule triggers and workspace trust. |
| [Cursor / Grok Build](https://docs.grok.com/build/agents-window/mcp) | Provides toggles in Customize. The [Agents Window and Terminal UI](https://docs.grok.com/build/agents-window/rules) interpret rules differently. | Explain the surface and show the vendor control when its stored state is undocumented. |
| [Windsurf imports](https://docs.devin.ai/cli/reference/configuration/read-config-from) and [Devin Local](https://docs.devin.ai/cli/extensibility/mcp/configuration) | Current clients import older files and have separate user, project and local scopes. | Identify legacy input and current configuration separately to avoid editing two potential sources. |

---

## Positioning · One page

### Know who will see a change before you save it

A developer has a work project on OneDrive and a personal project on the Mac. Both have a server called **notes**. The work project has one `AGENTS.md` that more than one tool may read. Turning off the wrong server or copying a private rule to the wrong folder could affect somebody else.

AgentHub should start with the project. Select **Work** and see the files you have allowed it to inspect. Open a rule and see the clients that may read it, the parts that depend on trust or local settings and any other file that could override it. If the answer is uncertain, the app says why.

Select **Turn off notes** and see how the client stores that choice. A project switch and a global switch have different consequences. The preview names the file, lists other affected projects and identifies any destination that may sync. A separate confirmation protects files you manage by hand. After saving, the activity list offers the route back.

On the train, a generic alert can tell you which project needs attention after you unlock the phone. For a supported question you choose one of the answers offered by the Mac. For a request to run a command, use the original client and its approval screens. If the Mac falls asleep or the question expires, the phone must make that obvious.

**The gap worth testing** is whether people can understand one edit across rules, server state, profiles and cloud folders without trusting a second full agent runner. None of the reviewed sources established that entire workflow with the same limits. Several products already solve important parts of it. That makes this a design hypothesis to test.

Leave sessions and credentials to the agent, service testing to dedicated debuggers, file synchronisation to the user's provider and source control to Git. A useful first test is to ask someone to predict the affected clients before saving, then restore the original bytes without opening a terminal.
