# AgentHub showcase

The site includes four browser demos, a gallery from the Mac and simulator builds, a short architecture guide and a searchable index of 220 open-source projects. The examples live in the page’s memory. No account, live agent, file permission, installation or actual model is required.

The [chapter player](tour/index.html) is separate from the small offline demo. Open the [MP4](tour/Walkthrough.mp4) or the [illustrated guide](tour/GettingStarted.pdf) directly for offline viewing. The [captions](tour/Walkthrough.vtt) and text version cover all 15 scenes. No speech is required to follow the walkthrough.

## Preview on your Mac

Open the repository’s **index.html** in a browser, even when offline. To make a fresh build, use Node 22 or later from the repository root.

```bash
node Showcase/build.mjs
open Showcase/dist/index.html
```

To take the full walkthrough offline, build to a fresh folder. The two main tour links will open its local video player and PDF. Keep the **Showcase** folder beside **index.html**. The offline player embeds the English text so Finder launches do not depend on a browser loading a second local caption file. Choose **Follow text below** for a changing line of text beneath the film. External source and help links still require a connection.

```bash
node Showcase/build.mjs "$HOME/Downloads/AgentHub offline" --with-tour
open "$HOME/Downloads/AgentHub offline/index.html"
```

For a local web server, run `python3 -m http.server 49302 --bind 127.0.0.1 --directory Showcase/dist` and visit [the local preview](http://127.0.0.1:49302/). Stop that server with Control–C.

The build uses Node’s built-in tools to embed the local artwork, screenshots, catalogue and research data in a single file. It checks the catalogue, file size, internal links and source references. The content security policy allows only the specific bundled script and style hashes. Network requests from the page are blocked. GitHub and documentation links open only when you choose them.

## Gallery and walkthrough

Open **Screens & tour**, select Mac, iPhone or iPad and use the three views for that device. Select a screenshot to enlarge it, then press Escape or choose Close to return. The gallery remembers the last view for each device while the page is open.

Use the synthetic examples from the test builds when refreshing the gallery. The source image names refer to the Mac UI check and Xcode attachment names in [the verification guide](../TESTING.md). Preserve each image’s aspect ratio.

| Source capture | File under `Showcase/media` | Long edge in pixels |
| --- | --- | --- |
| Mac account tour · Workspace | mac.png | 1700 |
| Mac folder batch · Choose | folders.png | 1000 |
| Mac project names · Code | names.png | 1120 |
| iPhone · Conversation | phone.png | 1250 |
| iPhone · ComposeReady | compose.png | 1250 |
| iPhone · ScanReview | scan.png | 1150 |
| iPad · Conversation | ipad.png | 1270 |
| iPad · Focus | focus.png | 1270 |
| iPad · HomeWithDraft | projects.png | 1300 |

Keep the generated examples free of personal data. Check the visible text, system banners and project labels before replacing a capture. The gallery uses embedded files. The chapter player loads a separate MP4 and caption track only on its own page.

## Try the examples

- **Mac projects**. Change a Wallet Studio draft, switch to Study, then return to Personal. Switch between an example and your own note, then review the complete prompt.
- Open **Phone & iPad**. Pick two names and review them. Choose **Add to demo**, write a different note under each project and switch accounts. Select **What if I quit?** to compare the two name retention settings without losing your example. This exercise uses sample names inside the page. It does not open the camera, clipboard or a real project.
- **Team inbox**. Choose a quick reply or write a sample reply. Switch back and forth without losing it. Hand a request to Sam, undo the handoff and review a reply. Switch accounts during a review. The previous confirmation is no longer available.
- **Local AI**. Compare 8, 16, 64 and 512 GB Macs. Simulate memory pressure, decline the download or give permission to see a prepared result. The example does not inspect your computer.
- **Research**. Search by project name, code symbol or proposal. Filter by theme and follow a source line at its recorded revision.

## Scan a sample from another screen

Open [the phone demo](https://12kareem2323-png.github.io/agenthub-mac-preview/#phone-demo) on a Mac, or choose **Phone & iPad** in the offline copy. Choose one or more names, review them and select **Show QR code for the app**. In the native companion, open **Your projects → Add projects → Scan from Mac**. Review the names on the device. Use **Add to demo** if you only want to try the browser example.

All seven choices are prebuilt pictures for the three fictional projects. The browser never encodes a draft, account, URL or personal text. The code has no expiry or verified author. It cannot grant access to a project. Closing the window or leaving the page hides the picture. A screenshot can still be scanned.

To verify the checked-in images on a Mac, run these commands from the repository root. Use a new empty directory with `--generate` to make a fresh set. The tool refuses to overwrite an existing file.

```bash
work="$(mktemp -d)"
swiftc -parse-as-library -swift-version 6 \
    Prototypes/MacPreview/Sources/RequestCore/RequestCore.swift \
    Prototypes/MacPreview/Sources/RequestCore/ProjectNames.swift \
    Showcase/SampleCodes.swift -o "$work/sample-codes"
"$work/sample-codes" --verify Showcase/media
```

The Chrome check below also captures all seven rendered symbols. Run `"$work/sample-codes" --verify "$tools/chrome/codes"` after that check to decode the browser output with Apple Vision and the same parser the app uses.

## Browser checks

The optional developer test uses Playwright, WebKit, an installed Google Chrome and axe-core. The production page has no package dependency. Use a separate tools directory for the test packages.

```bash
tools="$(mktemp -d)"
npm install --prefix "$tools" --ignore-scripts --no-audit --no-fund playwright@1.66.0 axe-core@4.11.0
"$tools/node_modules/.bin/playwright" install webkit
export NODE_PATH="$tools/node_modules"
node Showcase/check.cjs Showcase/dist/index.html webkit "$tools/webkit"
node Showcase/check.cjs Showcase/dist/index.html chrome "$tools/chrome"
node Showcase/check-tour.cjs webkit "$tools/webkit"
node Showcase/check-tour.cjs chrome "$tools/chrome"
node Showcase/build.mjs "$tools/offline" --with-tour
node Showcase/check-offline.cjs "$tools/offline" chrome
node Showcase/check-offline.cjs "$tools/offline" webkit
```

The suite exercises nine browser sizes from 320 × 568 to 1440 × 950 with networking off and reduced motion enabled. It validates the workflow controls, project/account boundaries, simulated resource choices, research filters, gallery and keyboard dismissal. Automated accessibility scans complement visual inspection and real assistive-device testing.

The separate tour check opens a temporary loopback server for the listed public assets. It tests chapter playback, seeking, captions, touch targets, transcript and the unavailable-video state at four sizes. For manual testing, serve the repository root locally, for example with `python3 -m http.server 8080 --bind 127.0.0.1` in a clean checkout. Open `http://127.0.0.1:8080/Showcase/tour/`. Some browsers block captions when you double-click an HTML file. Stop the server with Control–C when finished.

## Publish

Use `node Showcase/build.mjs .` in a clean checkout to regenerate the repository root **index.html**. GitHub Pages can serve that file from the main branch and root directory. Keep the existing `.nojekyll` marker. See the [GitHub Pages publishing guide](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site).

The app implementation and third-party notices are listed in the [source guide](../README.md). The desktop screenshots use example data. Companion images were made with an independent iOS Simulator test target that shares the native SwiftUI screens. The unlock checks run in the separate device app.
