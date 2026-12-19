# AgentHub on iPhone and iPad

Open **AgentHubPhone.xcodeproj** in full Xcode with an iOS 17 or later SDK. Keep the sibling **MacPreview** directory beside this folder. It supplies the shared SwiftUI views, device-owner check, inbox model and licence notices. Xcode needs no additional packages to open the existing project.

The app uses Apple’s [LocalAuthentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication) to unlock with the method available on the device. Apple can offer a device passcode if Face ID or Touch ID is unavailable. The app never asks for a PIN in an AgentHub field. The app shows a privacy cover during transitions and clears any pending review when locking.

The inbox includes fictional projects, account labels, a draft tray, quick replies and an undo option. Labels and replies stay in the running app and reset on quit. There is no device-to-Mac transport, token transfer, project access or shell here. For actual work away from home, follow [OpenAI’s remote setup](https://learn.chatgpt.com/docs/remote-connections) with a supported ChatGPT device.

## Device checks for the first installation

1. Open the scheme **AgentHubPhone**, select an available simulator and build. Select a development team only for the actual device build. Keep any certificates and provisioning files outside this repository.
2. With a passcode and biometrics configured, open the app. Check that no account or draft appears before authentication. Reject and cancel the prompt, then unlock normally. Repeat with the device passcode fallback.
3. In a question, choose a reply and open the review. Send the app to the background. Check the app switcher preview, notifications and the device lock screen for private text. Reopen and authenticate again. Verify that the draft survived and approval was cancelled.
4. Change the account while a question has a draft. The new account should have a blank editor. Switch back and confirm the draft reappears. Confirm and undo a local answer.
5. Check VoiceOver reading order, large text, both orientations, a small phone keyboard, iPad window resizing and a hardware keyboard. Test a device with no enrolled biometric and one with no passcode. The latter should stay locked and explain what to do.

## Reproduce the layout tests

Keep Xcode's simulator tools and the iOS runtime installed. Open **LayoutTests/CompanionLayouts.xcodeproj** and select the **CompanionLayouts** scheme. Choose a small iPhone or an iPad and use **Product → Test**. Run both sizes separately to reduce memory pressure. From this directory you can also run the following commands with your own simulator ID.

```bash
bash Support/check.sh
xcrun simctl list devices available
xcodebuild -project LayoutTests/CompanionLayouts.xcodeproj \
  -scheme CompanionLayouts -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO -jobs 2 test
```

The fixture has a separate identifier and entry point. It uses the actual SwiftUI list, editor, filters and reviews with synthetic data. Tests cover the keyboard, growing text, protection against accidentally replacing a draft, account isolation, filtering, Undo, accessibility text sizes, orientation and dark appearance. In Xcode's test report, expand the attachments to see the captured screens.

Test Apple's unlock prompt through the **AgentHubPhone** app separately. The fixture contains no biometric challenge. Use a simulator created for the test, enrol a simulated identity, check a mismatch and a match, then switch away and return. Never place a sign-in bypass in the normal target.

## Verification boundaries

On this Mac, `bash Support/check.sh` checks syntax, required files, the privacy string and project structure. With full Xcode it also attempts an unsigned iOS Simulator build. The Mac app hosts the same SwiftUI inbox at several sizes. Neither a Mac screenshot nor a syntax check establishes that Face ID, app switching or the keyboard work on a physical iPhone.
