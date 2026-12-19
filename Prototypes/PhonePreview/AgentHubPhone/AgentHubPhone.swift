import SwiftUI
import UIKit

@main
struct AgentHubPhone:App {
    @UIApplicationDelegateAdaptor(ShieldDelegate.self) var delegate
    var body:some Scene {
        WindowGroup { DeviceCompanion() }
    }
}

/// Hide the entire scene, including presented sheets, before UIKit takes
/// a task-switcher snapshot. This overlay never displays private labels.
@MainActor final class ShieldDelegate:NSObject,UIApplicationDelegate {
    private var covers:[ObjectIdentifier:UIWindow] = [:]
    func application(_ application:UIApplication,
                     didFinishLaunchingWithOptions launchOptions:[UIApplication.LaunchOptionsKey:Any]? = nil) -> Bool {
        let center = NotificationCenter.default
        center.addObserver(self,selector:#selector(cover(_:)),name:UIScene.willDeactivateNotification,object:nil)
        center.addObserver(self,selector:#selector(uncover(_:)),name:UIScene.didActivateNotification,object:nil)
        center.addObserver(self,selector:#selector(uncover(_:)),name:UIScene.didDisconnectNotification,object:nil)
        return true
    }
    @objc private func cover(_ notification:Notification) {
        guard let scene = notification.object as? UIWindowScene, covers[ObjectIdentifier(scene)] == nil else { return }
        let shield = UIWindow(windowScene:scene)
        let controller = UIViewController()
        controller.view.backgroundColor = .systemBackground
        let symbol = UIImageView(image:UIImage(systemName:"lock.fill",withConfiguration:UIImage.SymbolConfiguration(pointSize:34)))
        symbol.tintColor = .systemTeal
        symbol.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(symbol)
        NSLayoutConstraint.activate([symbol.centerXAnchor.constraint(equalTo:controller.view.centerXAnchor),
                                     symbol.centerYAnchor.constraint(equalTo:controller.view.centerYAnchor)])
        shield.rootViewController = controller
        shield.windowLevel = .alert + 1
        shield.accessibilityViewIsModal = true
        shield.isHidden = false
        covers[ObjectIdentifier(scene)] = shield
    }
    @objc private func uncover(_ notification:Notification) {
        guard let scene = notification.object as? UIWindowScene else { return }
        covers.removeValue(forKey:ObjectIdentifier(scene))?.isHidden = true
    }
}
