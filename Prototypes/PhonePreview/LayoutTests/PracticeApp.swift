// This standalone simulator fixture contains only synthetic inbox state.
// It is a separate executable, identifier and scheme. It cannot read the real app.
#if targetEnvironment(simulator)
import SwiftUI

@main
struct PracticeApp:App {
    @ScreenState private var inbox = CompanionModel()
    var body:some Scene {
        WindowGroup {
            CompanionView(model:inbox) { inbox.clearOverlays() }
                .preferredColorScheme(ProcessInfo.processInfo.arguments.contains("--night") ? .dark : .light)
        }
    }
}
#endif
