# Konfig reader sources

[Konfig, commit a10c5f76](https://github.com/Kogumelo/konfig/tree/a10c5f76b6853a7700e0b930a2c50335828f3c3b/Sources/ConfCore), copyright 2026 Kogumelo Informática Ltda, [MIT](LICENSE). Redistribute the permission notice.

AgentHub uses the existing Swift JSON and TOML readers, their ordered model, and a narrow part of the format helpers. The upstream app, writers, scripts, plug-ins and other format readers are outside this target. The library needs Foundation only. The first vendor commit keeps the reader files intact and extracts the small formatter from Writer.swift. Follow-up changes to the readers are visible separately in Git.

| Original path under Sources/ConfCore | Upstream SHA-256 |
| --- | --- |
| JSONReader.swift | b18f045ba3eee31e80a623d12d48581d64a33eea9ecf91bb824c459b05dfdc00 |
| TOMLReader.swift | 96ee056b484c3f9c74cc6d5b7604bca052e6d4935e2f6c7f5ff5e625ccfb0c84 |
| Model.swift | 3d55805698b7baefad4c9e4f410a51dec5217c299c6cc16fbc538766688622b7 |
| Format.swift | 2b199b87884969134b6e7ab8441a30252cd8be9a24457d50c5b84274e50c966f |
| Writer.swift | d6344bb7abb4c3e4203935f272016ad10d87f1cb4450e0fcea439cb45134593c |

## Local changes

- Limit input length in AgentHubCore before the readers run. Cap key count, nesting and value count as each reader advances. TOML also bounds dotted keys inside inline tables.
- Reject repeated JSON keys before conversion into ordered pairs, including names that match after decoding escapes. Keep comments as source bytes. Treat trailing commas as unsupported in the JSONC mode offered here.
- Carry a small failure category out of both parsers. Send only its category and line number through the public API. Detect hidden control characters in key names.
- JSON5 code remains inside the upstream reader file. AgentHubCore provides no JSON5 mode. The application cannot load plug-ins or run commands through these readers.
