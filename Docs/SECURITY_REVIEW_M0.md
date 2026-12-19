# Security review · M0

**18 December 2026 · Research and design only**

| Review question | Finding |
| --- | --- |
| What file access changed? | The supplied brief was read and preserved outside the repository. A new local Git repository contains Markdown, schema, catalogue and data examples. No user MCP file, token file, login database or agent history was inspected to populate the catalogue. No existing command, project or cloud folder was modified by an app. |
| What network access changed? | Research opened public documentation and source repositories, and an isolated validation environment fetched a pinned checker. No AgentHub network code, telemetry, entitlement, cloud account, remote, release or permanent container was created. |
| What new input was parsed? | Public references, the supplied text, the authored registry JSON, schema and synthetic data cases. No product parser or execution path exists. |
| What could a hostile input do? | A catalogue could hide a command, point outside a grant, shadow a protected entry or reverse a switch. A project can conceal dangerous commands in an ordinary config. A question can conceal an approval. A backup can duplicate a credential. |
| What was proved? | [25 invalid variants](../Registry/invalid-cases.json) failed the expected validation layer. [25 path examples](../Registry/scenarios.json) matched the proposed scope rules. Review files were checked for hidden controls. The hostile text-direction example is stored as a JSON escape. |
| What is still open? | Only the data checks ran. The proposed controls for access, parser safety, credential protection, atomic replacement, CLI identity, phone authentication, replay, accessibility and recovery still need the [milestone tests](../TESTING.md). |
| What would stop release? | Any promoted permission, secret leak, silent mutation, unsupported parser edit, unsafe backup, unacknowledged remote action treated as success, unauthorised execution or unverified signature. |

**Review disposition** · Ready for the owner's M0 review. No permission to install a tool, add capabilities, change a real configuration, sign a release or publish a repository follows from this document.

[Threat model](../THREAT_MODEL.md) · [Architecture](../ARCHITECTURE.md) · [Decision record](DECISIONS.md)
