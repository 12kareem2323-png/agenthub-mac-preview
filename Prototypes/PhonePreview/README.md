# AgentHub on iPhone and iPad

Open **AgentHubPhone.xcodeproj** in full Xcode with an iOS 17 or later SDK. Keep the sibling **MacPreview** directory beside this folder. It supplies the shared SwiftUI views, request templates, text checks, device-owner check, inbox model and licence notices. Xcode needs no additional packages to open the existing project.

The app uses Apple’s [LocalAuthentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication) to unlock with the method available on the device. Apple can offer a device passcode if Face ID or Touch ID is unavailable. The app never asks for a PIN in an AgentHub field. The app shows a privacy cover during transitions and clears any pending review when locking.

## Start on Your projects

Choose the label at the top. Tap **Add projects** to type or paste one name per line. To bring names across from the Mac, choose **File → Project names for iPhone or iPad** on the Mac, select labels and show the reviewed code. Tap **Scan from Mac** on iPhone or iPad. Only that tap can request the camera. If permission interrupts the app, unlock and tap Scan again. Check the account and edit the list before adding it. Names do not grant access to a folder. Photos of the code remain readable after it disappears.

Tap a project to start a request. Use the picker in the editor to move between drafts, name a quick draft, rename a project or remove an empty project. Up to 32 project names fit under each of 32 account labels. The quick draft is separate. Search only checks visible project names. Hide names also hides the add controls. The **Practice** tab is an independent sample inbox.

**Remember names on this device** is optional in Accounts. The default is to forget everything on exit. Confirming saves all account nicknames and project names on this device, including future edits. Check the status before quitting. A saved list reopens after authentication with fresh, empty drafts. If saving fails, retry or turn it off. Confirm removal to erase the saved list and the dedicated Keychain item. The running session keeps its current names and drafts. See [the storage review](../../Docs/SECURITY_REVIEW_06.md) for file protection and limits.

**Compose** prepares text you can use in a real chat. It keeps one temporary request per project and label, separate from the example inbox. You can return to it from **Drafts**. The four choices use the [same formatter](../MacPreview/Sources/RequestCore/RequestCore.swift) as the Mac. Review the entire request before copying. Only the reviewed text goes to the clipboard. No account label, path or device identifier is added. AgentHub asks iOS to keep the copy on this device and expire it after two minutes. Other apps can receive a pasted copy. Keep credentials and personal data out of drafts.

**My queue** shows open examples assigned to you. **Team inbox** brings back all open examples. A new label starts with its own queue. Search becomes available above five labels. When names are hidden, search by the visible number. Requests and practice replies clear on quit, even when names are saved. There is no device-to-Mac transport, token transfer, project access or shell here. For actual work away from home, follow [OpenAI’s remote setup](https://learn.chatgpt.com/docs/remote-connections) with a supported ChatGPT device.

## Device checks for the first installation

1. Open the scheme **AgentHubPhone**, select an available simulator and build. Select a development team only for the actual device build. Keep any certificates and provisioning files outside this repository.
2. With a passcode and biometrics configured, open the app. Check that no account or draft appears before authentication. Reject and cancel the prompt, then unlock normally. Repeat with the device passcode fallback.
3. In a question, choose a reply and open the review. Send the app to the background. Check the app switcher preview, notifications and the device lock screen for private text. Reopen and authenticate again. Verify that the draft survived and approval was cancelled.
4. Change the account while a question has a draft. The new account should have a blank editor. Switch back and confirm the draft reappears. Confirm and undo a local answer.
5. Check VoiceOver reading order, large text, both orientations, a small phone keyboard, iPad window resizing and a hardware keyboard. Test a device with no enrolled biometric and one with no passcode. The latter should stay locked and explain what to do.
6. Use Compose under two labels with different fictional questions. Review one, background the app, return and verify that a new review is required. Try clearing a request and cancelling. Test clipboard expiry with disposable text on a dedicated device.
7. On a test device, reject the camera prompt. Enter two sample names manually. Then allow the camera, scan a sample list, cancel and try again. Check that an unrelated QR code never opens a URL and adding requires an explicit tap. Lock while scanning and check that returning cannot resume the old scan.
8. Keep saving off, restart and confirm no new names survive. Enable it using sample names only. Add names and a draft. Quit and unlock. Check that only the names return. Turn it off, cancel, then confirm removal and relaunch. Do not remove a personal device passcode to test key loss.
9. On a dedicated signed test build, check the saved file and its directory for complete file protection and the backup exclusion attribute. Check the Keychain accessibility class, cold launch, locked device and an interrupted save. Keep all test accounts and projects fictional.

## Reproduce the layout tests

Keep Xcode's simulator tools and the iOS runtime installed. Open **LayoutTests/CompanionLayouts.xcodeproj** and select the **CompanionLayouts** scheme. Choose a small iPhone or an iPad and use **Product → Test**. Run both sizes separately to reduce memory pressure. From this directory you can also run the following commands with your own simulator ID.

```bash
bash Support/check.sh
xcrun simctl list devices available
bash Support/check-layout.sh "$SIMULATOR_ID"
```

The script validates the simulator ID, builds the fixture once and uses eight bounded XCTest sessions for 20 tests. It checks the name of each passing test against the suite and exports screenshots. An interruption or missing test fails verification. Inspect the results folder printed by the script.

To verify the exported captures, use the results directory printed by the script and the same simulator identifier. Choose `phone` for the compact iPhone layout or `ipad` for the split iPad mini layout. Keep the whole source tree available when running the check.

```bash
xcrun swift Support/CheckCaptures.swift "$RESULTS" phone "$SIMULATOR_ID"
```

This reads the exported PNGs and test manifests. It checks the expected labels, case names, device identity, pixel dimensions, contrast variation and orientation, including the rotation stored in the image metadata. A visual review is still needed for clipped controls and text.

The fixture has a separate identifier and entry point. It uses the actual SwiftUI list, editor, filters and reviews with synthetic data. The test-only scan flag supplies a sample code or an unrelated string. It makes no claim about camera focus or permission prompts. The relaunch test exercises the actual name store under the fixture’s sandbox and Keychain identity. Its copy action writes a temporary named pasteboard, verifies the text and removes that pasteboard immediately. It never accesses the device owner’s general clipboard. Tests cover the keyboard, growing text, protection against accidentally replacing a draft, account isolation, filtering, Undo, accessibility text sizes, orientation and dark appearance. In Xcode's test report, expand the attachments to see the captured screens.

Test Apple's unlock prompt through the **AgentHubPhone** app separately. The fixture contains no biometric challenge. Use a simulator created for the test, enrol a simulated identity, check a mismatch and a match, then switch away and return. Never place a sign-in bypass in the normal target.

## Check the normal iOS build

Use a fresh folder outside the repository. This builds the release product without signing or installing it. It is separate from the layout fixture.

```bash
out="$(mktemp -d)"
xcodebuild -project AgentHubPhone.xcodeproj -scheme AgentHubPhone -jobs 2 \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$out" CODE_SIGNING_ALLOWED=NO build
python3 Support/check-product.py "$out/Build/Products/Release-iphoneos/AgentHubPhone.app" iphoneos
```

The product check reads the compiled Info.plist, deployment target, supported devices and architecture. It checks the camera purpose and looks for sample-only launch flags in the product. It cannot verify real camera capture, hardware Keychain enforcement, signing or store eligibility.

## Verification boundaries

On this Mac, `bash Support/check.sh` checks syntax, required files, both privacy strings and project structure. With full Xcode it also attempts an unsigned iOS Simulator build. The Mac app hosts the same SwiftUI inbox at several sizes. Neither a Mac screenshot nor a syntax check establishes that Face ID, app switching or the keyboard work on a physical iPhone.
