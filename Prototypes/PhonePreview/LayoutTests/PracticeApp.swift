// This standalone simulator fixture contains only synthetic inbox state.
// It is a separate executable, identifier and scheme. It cannot read the real app.
#if targetEnvironment(simulator)
import SwiftUI

/// Camera-free test input. These switches only exist in the synthetic bundle.
enum PracticeScan {
    static var example:String? {
        get async {
            let flags = ProcessInfo.processInfo.arguments
            guard flags.contains("--sample-code") || flags.contains("--other-code") else { return nil }
            // Simulate an asynchronous recognition after UIKit has presented the cover.
            try? await Task.sleep(for:.milliseconds(700))
            if Task.isCancelled { return nil }
            if flags.contains("--other-code") { return "https://example.org/not-a-project" }
            return "[AgentHub projects 1]\nWallet Studio\nBeacon API"
        }
    }
}

@main
struct PracticeApp:App {
    @ScreenState private var inbox = CompanionModel(nameFile:.onDevice())
    var body:some Scene {
        WindowGroup {
            CompanionView(model:inbox,copyRequest:{ text in
                // Test only synthetic text in a temporary pasteboard. Neither
                // read nor replace the device owner's general clipboard.
                let board = UIPasteboard.withUniqueName()
                defer { UIPasteboard.remove(withName:board.name) }
                return RequestClipboard.put(text,on:board) && board.string == text
            }) { inbox.clearOverlays() }
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("--night") ? .dark : .light)
        }
    }
}
#endif
