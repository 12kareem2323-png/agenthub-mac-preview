# AgentHub for Mac, iPhone and iPad

**Karim Eldamaty · Open-source preview 0.6.0 · 19 December 2026**

I work on several projects on one Mac. When I come back to a project, I want to know which folder to open, which account to use and where I left my question. AgentHub keeps those choices together.

[Try the interactive demo](https://12kareem2323-png.github.io/agenthub-mac-preview/) · [Build the app](#build-and-verify) · [Read the security review](Docs/SECURITY_REVIEW_06.md) · [Explore 220 project references](Docs/Research/README.md)

[Watch the one-minute tour](https://12kareem2323-png.github.io/agenthub-mac-preview/Showcase/tour/) · [Seven-page guide](Showcase/tour/GettingStarted.pdf) · [English captions](Showcase/tour/Walkthrough.vtt) · [Download the video](https://github.com/12kareem2323-png/agenthub-mac-preview/raw/refs/heads/main/Showcase/tour/Walkthrough.mp4)

![AgentHub running with sample Mac projects](Showcase/media/mac.png)

## Try it without signing in

1. Open **AgentHub Preview.app** from Finder and unlock it through Apple's prompt. Choose **Explore samples** and open **Wallet Studio**.
2. Choose **Improve** and type “How can I show the available balance and the total clearly?” Use **Preview full request** to check exactly what you would copy. Try **Shift–Command–F** for more room.
3. Open **Team inbox**. Choose a question, try a reply, review it and undo it. A handoff to Sam or Noor changes the example on this device. No message is sent.
4. In **Local AI**, select **Use an example** and **Tidy spacing**. This works without downloading a model. If you have the optional local engine, [choose an appropriate model](Docs/LOCAL_AI.md) to try summaries, tags, team suggestions, replies or wording changes.

For a browser-only walkthrough, open the repository’s [index.html](index.html) locally. The [showcase instructions](Showcase/README.md) include a one-command build and the browser checks. All four demos use examples and work offline.

## Use your Mac projects

- Press **Command–N** to save a nickname and a folder path or supported chat link. In Finder, **Option–Command–C** copies a selected folder's path. Your form can survive a trip to Finder. Check the shortcut before saving.
- For a group of folders, select them together in Finder and press **Option–Command–C**. In AgentHub, choose **Add several folders** or press **Shift–Command–N**. Paste the paths, review the names and tick the ones to keep. No folder is opened. One undo restores the list as it was.
- Press **Command–Comma** to manage account labels. Paste one name per line, optionally with a workspace such as `Study | Engineering`. Select a default or use a different account for one project. A label is a local preference. Use the separate **Continue with ChatGPT** flow for an eligible OpenAI sign-in.
- Use **Command–F** to find a project by name, provider or visible label. **Command–J** returns to the previous project. Select **Drafts** to see projects with unfinished text. Each project and account has its own draft. Personal drafts stay in memory until you quit or remove their destination. Leaving samples clears the sample drafts.
- Check the active account in the receiving desktop client. AgentHub can open Codex with a built-in prompt or copy your custom text for you to paste. You choose when to send. The Mac clipboard may be visible to other apps.
- Press **Control–Command–L** to lock. Leaving the app and five minutes of inactivity also lock the workspace. The interface lock does not encrypt shortcut metadata.

## Take project names to your phone

Try it with the [three sample projects](https://12kareem2323-png.github.io/agenthub-mac-preview/#phone-demo). Choose names in the browser, review them and select **Show QR code for the app**. To use your own names, start in the Mac app.

1. On your Mac, choose **File → Project names for iPhone or iPad**. Select names, choose **Review names** and check the list. Choose **Show QR code** in private. Anyone who sees it can read those titles.
2. On the phone or tablet, unlock AgentHub, pick an account label and tap **Add projects → Scan from Mac**. Check the list, change anything you need and confirm. Or just type one name per line. Each account has room for 32 projects.
3. Tap a project to start writing. Return to **Your projects** to pick up a draft. If you need it next time, open **Accounts → Remember names on this device**. Saving starts off. Only account nicknames and project names can return after a restart. Switching it off and confirming removes that saved copy.

| Mac selection | iPhone review | iPad projects |
| --- | --- | --- |
| ![Mac shows a code for two example names](Showcase/media/names.png) | <img src="Showcase/media/scan.png" width="155" alt="iPhone simulator reviewing Wallet Studio and Beacon API"> | <img src="Showcase/media/projects.png" width="280" alt="iPad simulator showing projects and a draft marker"> |

The code copies names once. It leaves out paths, account details and drafts. It cannot pair devices or approve a change. The screenshots use sample data and the phone uses a simulated scan. [Privacy and manual checks](Prototypes/PhonePreview/README.md).

## Write a request on iPhone or iPad

1. Unlock AgentHub and choose a label at the top. Open a project or use **Compose** to resume the current editor. Each project has its own temporary draft. You can use it without connecting to a Mac.
2. Choose **Ask**, **Improve**, **Change** or **Review** and type a question. A change request asks for a plan and approval before edits. A prompt cannot enforce the permissions of the app receiving it.
3. Tap **Review request**. Read the complete message, including the added instructions. **Copy request** replaces this device’s clipboard. Check the project and account in ChatGPT, paste within two minutes, then decide whether to send. AgentHub sends nothing automatically.
4. Use **Drafts** to return to a request. The draft survives locking and switching labels in the running app. Quitting or iOS ending the process clears it. The separate **Practice** inbox uses examples.

## What works on each device

| Surface | Available in this preview | Boundary |
| --- | --- | --- |
| Mac, macOS 14+ | Shortcut groups, reviewed name codes, account labels, optional OpenAI sign-in, draft review, comparisons, a timed keep-awake option and local writing support | No project scanning, arbitrary file changes or automatic cloud quota monitoring |
| [iPhone and iPad](Prototypes/PhonePreview/README.md), iOS and iPadOS 17+ | Device unlock, project lists, optional name storage, reviewed clipboard requests, My queue, sample handoffs and replies, Undo, compact and split layouts | The inbox runs on example data. There is no AgentHub device bridge or cloud sync |
| [Optional CLI](Prototypes/MacPreview/Sources/PreviewCLI/CLI.swift) | Built-in checks and example output | No personal project list, account tokens or remote shell |
| [Web demo](Showcase/README.md) | Try account switching, moving project names, the team inbox and memory profiles | Results are simulated. The browser does not scan the computer |

For live work away from your Mac, see [OpenAI's remote connection instructions](https://learn.chatgpt.com/docs/remote-connections). The host needs to be online and awake. The AgentHub timer can prevent idle sleep for a limited period. It cannot wake a sleeping Mac.

## Build and verify

Use current Apple developer tools with Swift 6, the macOS SDK and Python 3. The Mac app and optional CLI are universal binaries for Apple silicon and Intel. The standard package uses no external Swift packages. Run from a clean checkout.

```bash
cd Prototypes/MacPreview
bash Scripts/test.sh
bash Scripts/build.sh "$PWD/LocalBuild"
bash Scripts/cli.sh "$PWD/LocalBuild/Optional CLI"
bash Scripts/check-ui.sh
open "$PWD/LocalBuild/AgentHub Preview.app"
```

For a busy Mac, set `export AGENTHUB_BUILD_JOBS=1` before building. The scripts default to two compiler workers. This setting has no effect on model inference. Use a new output directory for a second build. The scripts preserve earlier applications. The local build uses an ad-hoc signature. Developer ID signing and notarisation are still needed before general binary distribution.

For a model-capable build, follow [the local engine instructions](Docs/LOCAL_AI.md) from the repository root. The engine is optional. Model files are never bundled or installed automatically. The app can verify a matching file you select or request a fixed download after confirmation.

For iOS, open [AgentHubPhone.xcodeproj](Prototypes/PhonePreview/AgentHubPhone.xcodeproj) in Xcode. Keep MacPreview beside PhonePreview because both targets use the same SwiftUI source. See [the device and simulator guide](Prototypes/PhonePreview/README.md).

From the repository root, run `python3 Checks/check-preview.py` with Node 22 or later to check the site, documentation, app versions and source index. Run `uv run Registry/check.py` for the registry fixtures. See [how to repeat each check](TESTING.md).

## Project notes

| Topic | Documentation |
| --- | --- |
| Architecture and review findings | [Current architecture](ARCHITECTURE.md) and [decision records](Docs/DECISIONS.md) |
| Scope and handling of private data | [Security review](Docs/SECURITY_REVIEW_06.md), [privacy](PRIVACY.md) and [threat model](THREAT_MODEL.md) |
| Verification and release status | [Tests](TESTING.md) and [changes](CHANGELOG.md) |
| Research and design | [15 decisions](Docs/Research/README.md), [source-line matrix](Docs/Research/matrix.csv) and [prioritised backlog](Docs/Research/BACKLOG.md) |
| Proposed support for additional clients | [Registry](REGISTRY.md), [early research](Docs/RESEARCH.md) and [phone and cloud proposal](Docs/PHONE_AND_CLOUD.md) |
| Earlier walkthrough | [Preview 0.4 video](https://github.com/12kareem2323-png/agenthub-mac-preview/raw/refs/heads/main/AgentHub.mp4), [captions](https://github.com/12kareem2323-png/agenthub-mac-preview/blob/main/AgentHub.vtt) and [illustrated guide](https://github.com/12kareem2323-png/agenthub-mac-preview/blob/main/Walkthrough.pdf) |

## Licence and credits

Copyright 2026 Karim Eldamaty. Original AgentHub code is licensed under [Apache 2.0](LICENSE). See the [NOTICE](NOTICE) and [upstream credits and changes](Prototypes/MacPreview/Support/Licenses/CREDITS.md) for incorporated open-source work. Model weights are separate. Built with Codex.

AgentHub is a working title. [An existing Mac app](https://www.agenthubmac.com/), [a configuration app for Xcode](https://apps.apple.com/sg/app/agenthub-for-xcode/id6802938470?mt=12) and [a separate CLI](https://wiki.theagenthub.app/CLI-Reference) already use similar names. Review the final name before distributing a product. This is an independent preview.
