# AgentHub for Mac

**Karim Eldamaty · Preview 0.4**  
Built with Codex

I work on several projects on the same Mac. The folders are easy enough to find. The part I keep losing is which chat goes with which project and which account I was using. I built AgentHub to keep those choices together.

[![AgentHub on the Mac with a sample phone inbox](Cover.jpg)](https://github.com/12kareem2323-png/agenthub-mac-preview/raw/refs/heads/main/AgentHub.mp4)

[Watch or download the 52-second video](https://github.com/12kareem2323-png/agenthub-mac-preview/raw/refs/heads/main/AgentHub.mp4) · [English captions](AgentHub.vtt) · [Illustrated guide](Walkthrough.pdf)

## One project, two accounts

Wallet Studio is an example project. I want to ask which balance should go first on the home screen. I can pick the project, choose the right account label and write the question. If I switch accounts, I get a separate draft. When I come back, the first question is still there until I quit the app.

![The Wallet Studio project and its own draft under a sample account](Project.png)

I can search the project list, give the editor more room or hide account names while sharing the screen. Before I use Codex, AgentHub asks me to check the account in the desktop app. I still decide when to send the request. Choosing a label in AgentHub doesn’t switch the receiving app’s login.

## When I step away

The Mac app opens locked and uses Apple’s Touch ID or Mac password prompt. Switching apps locks the workspace, as does five minutes without input. I can switch to Finder, copy a folder path and unlock again without losing the form. The lock protects AgentHub’s windows. It doesn’t encrypt shortcut files or clear the clipboard.

[See the Mac lock screen](Lock.png)

## What works on a phone

The [iPhone](Reply.png) and [iPad](iPad.png) previews let me try answering a sample question, review it and undo the answer. The video shows the shared interface running on the Mac. No agent received the example reply.

Live access is separate. On supported devices, [ChatGPT’s remote connections](https://learn.chatgpt.com/docs/remote-connections) let you pair with an awake Mac. The timer in AgentHub can delay idle sleep. It can’t wake a sleeping Mac from another country.

## What I tested

I checked the Mac build on Apple silicon and ran its Intel version through Rosetta. The Mac target is macOS 14 or later. The new account flow has controlled tests for the OpenAI sign-in return and Mac Keychain. A real account sign-in and physical phone tests still need checking.

This repository is a demo with fictional data. It contains the video, captions, guide and screenshots. It doesn’t include an installer. [These open-source projects helped me build the preview.](INSPIRATION.md)
