# How I put AgentHub together

I wanted one place to see the project I was working on, the account I was using and what still needed an answer. I built this preview with Codex. I used published Swift source for the following parts and kept the original licences and notices with the app.

| Project and licence | What I adapted |
| --- | --- |
| [CodMate](https://github.com/loocor/codmate/tree/2091c39609db97f6779030d014d0c60b5e4ee571) · Apache 2.0 | Mac search, project navigation, text highlighting and focus controls |
| [CodexBar](https://github.com/steipete/CodexBar/tree/1a9a8cba8b445d351b10a263bbe7317e8b0cd486) · MIT | Account names and a compact account menu |
| [Turnrail](https://github.com/kosukesaigusa/codex-turnrail/tree/1f1af842249b335d218c9b6121d39790adc18d06) · Apache 2.0 | Choosing a project account before falling back to a default |
| [Remodex](https://github.com/Emanuele-web04/remodex/tree/c06dcb16a7059603a41e26a2cb4a81b6d4b5514d) · Apache 2.0 | Phone search, the inbox and the draft tray |
| [James Rochabrun’s AgentHub](https://github.com/jamesrochabrun/AgentHub/tree/d552dcf70237f5c95fc412c0248c9658372183e5) · MIT | A small project preview before changing context |

## Other ideas that helped

[CodexMonitor](https://github.com/Dimillian/CodexMonitor) helped me think about moving between projects. [Happy](https://github.com/slopus/happy) and [HAPI](https://github.com/tiann/hapi) informed the phone inbox. [KeepingYouAwake](https://github.com/newmarcel/KeepingYouAwake) inspired the visible timer and stop control. [Rulesync](https://github.com/dyoshikawa/rulesync) helped with the idea of reusing instructions.

The Mac app uses [Apple’s owner authentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication). I followed OpenAI’s [account separation guide](https://developers.openai.com/siwc/token-sharing-open-source/profiles-and-sessions) and [desktop commands](https://learn.chatgpt.com/docs/app/commands). Live pairing happens in [ChatGPT](https://learn.chatgpt.com/docs/remote-connections).

AgentHub is an independent preview by Karim Eldamaty. These credits describe the work that informed it.
