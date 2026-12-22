# Code credits

AgentHub by Karim Eldamaty · Preview 0.6.0 · 19 December 2026

Copyright 2026 Karim Eldamaty. His original AgentHub code uses [Apache 2.0](KarimEldamaty/LICENSE) with this [notice](KarimEldamaty/NOTICE).

This independent app includes modified Swift sources. Upstream projects have not endorsed it. The source paths and revisions below identify the original work. Retain these files when redistributing the adapted code.

## [CodMate](https://github.com/loocor/codmate/tree/2091c39609db97f6779030d014d0c60b5e4ee571) · [Apache-2.0](CodMate/LICENSE)

- [SessionNavigationView.swift](https://github.com/loocor/codmate/blob/2091c39609db97f6779030d014d0c60b5e4ee571/views/SessionNavigationView.swift)
- [ContentView.swift](https://github.com/loocor/codmate/blob/2091c39609db97f6779030d014d0c60b5e4ee571/views/Content/ContentView.swift)
- [ToolbarSearchField.swift](https://github.com/loocor/codmate/blob/2091c39609db97f6779030d014d0c60b5e4ee571/views/Search/ToolbarSearchField.swift)
- [ContentView+Detail.swift](https://github.com/loocor/codmate/blob/2091c39609db97f6779030d014d0c60b5e4ee571/views/Content/ContentView+Detail.swift)

## [CodexBar](https://github.com/steipete/CodexBar/tree/1a9a8cba8b445d351b10a263bbe7317e8b0cd486) · [MIT](CodexBar/LICENSE)

- [CodexAccountSwitcherLabeling.swift](https://github.com/steipete/CodexBar/blob/1a9a8cba8b445d351b10a263bbe7317e8b0cd486/Sources/CodexBar/Providers/Codex/CodexAccountSwitcherLabeling.swift)
- [AccountMenuLayoutPlanner.swift](https://github.com/steipete/CodexBar/blob/1a9a8cba8b445d351b10a263bbe7317e8b0cd486/Sources/CodexBarCore/AccountMenuLayoutPlanner.swift)

## [Turnrail](https://github.com/kosukesaigusa/codex-turnrail/tree/1f1af842249b335d218c9b6121d39790adc18d06) · [Apache-2.0](Turnrail/LICENSE)

- [AccountRouting.swift](https://github.com/kosukesaigusa/codex-turnrail/blob/1f1af842249b335d218c9b6121d39790adc18d06/app/Sources/CodexTurnrailCore/AccountRouting.swift)

## [AgentHub](https://github.com/jamesrochabrun/AgentHub/tree/d552dcf70237f5c95fc412c0248c9658372183e5) · [MIT](AgentHub/LICENSE)

- [SessionHoverPreviewCard.swift](https://github.com/jamesrochabrun/AgentHub/blob/d552dcf70237f5c95fc412c0248c9658372183e5/app/modules/AgentHubCore/Sources/AgentHub/UI/SessionHoverPreviewCard.swift)

## [Remodex](https://github.com/Emanuele-web04/remodex/tree/c06dcb16a7059603a41e26a2cb4a81b6d4b5514d) · [Apache-2.0](Remodex/LICENSE)

- [SidebarSearchField.swift](https://github.com/Emanuele-web04/remodex/blob/c06dcb16a7059603a41e26a2cb4a81b6d4b5514d/CodexMobile/CodexMobile/Views/Sidebar/SidebarSearchField.swift)
- [SidebarActivityRowContent.swift](https://github.com/Emanuele-web04/remodex/blob/c06dcb16a7059603a41e26a2cb4a81b6d4b5514d/CodexMobile/CodexMobile/Views/Sidebar/SidebarActivityRowContent.swift)
- [QueuedDraftsPanel.swift](https://github.com/Emanuele-web04/remodex/blob/c06dcb16a7059603a41e26a2cb4a81b6d4b5514d/CodexMobile/CodexMobile/Views/Turn/Composer/QueuedDraftsPanel.swift)

## Changes

- CodMate provides the starting point for the project navigation, native search, detail focus and search highlights. AgentHub uses its local shortcut model. The embedded terminal, project scanner, network engine and external dependencies are excluded. The complete CodMate notices are preserved for reference.
- CodexBar provides account numbering, masking and a compact list. Usage estimation and login-file reading are excluded.
- Turnrail provides per-project account rules. Project destinations are hashed. All account choices are explicit and never fall back to another account.
- James Rochabrun’s AgentHub provides a compact session preview. It shows only local project context. There is no repository or pull request lookup.
- Remodex provides native search, activity rows and a draft tray. These views use local project models, accessible controls and system fonts. No bridge, terminal or execution code is bundled.

The Remodex adaptations are used in the phone and tablet source target. The Mac app includes the other four adaptations. Each app includes this notice and the corresponding licence texts.

## [llama.cpp](https://github.com/ggml-org/llama.cpp/tree/5dc06f60e3f02e04ff3a571343f91a11529229d3) · [MIT](llama.cpp/LICENSE)

The optional Mac engine uses the pinned core, ggml CPU backend and Apple Accelerate from the selected Apple SDK. No upstream server, app, installer, model manager or prebuilt UI is bundled. The build links a local archive. Original AgentHub code supplies the adapter. This upstream project was active at the 18 December 2026 checkout. Review any future revision before changing the pin.

[Qwen3](https://huggingface.co/Qwen/Qwen3-1.7B-GGUF) weights are separate opt-in downloads under [Apache 2.0](KarimEldamaty/LICENSE). Copyright belongs to the respective model authors. The model catalogue uses digest-pinned artefacts from the [Ollama library](https://ollama.com/library/qwen3).
