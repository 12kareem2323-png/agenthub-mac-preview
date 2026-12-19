// This standalone simulator fixture contains only synthetic inbox state.
// It is a separate executable, identifier and scheme. It cannot read the real app.
#if targetEnvironment(simulator)
import SwiftUI

@main
struct PracticeApp:App {
    @ScreenState private var inbox = CompanionModel()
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
