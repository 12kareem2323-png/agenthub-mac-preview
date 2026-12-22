import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Root view for the native companion. The sample inbox is constructed only
/// after the device owner succeeds. Sheets are removed before backgrounding.
public struct DeviceCompanion:View {
    @ScreenState private var gate = DeviceGate()
    @ScreenState private var inbox:CompanionModel?
    @Environment(\.scenePhase) private var phase

    public init() {}
    public var body:some View {
        Group {
            if phase != .active {
                Color.hubBase.ignoresSafeArea().overlay {
                    Image(systemName:"lock.fill").font(.largeTitle).foregroundStyle(.secondary)
                }
            } else if gate.phase == .open, let inbox {
                #if os(iOS)
                CompanionView(model:inbox,copyRequest:{ text in
                    guard gate.phase == .open, phase == .active, UIApplication.shared.applicationState == .active else { return false }
                    return RequestClipboard.put(text,on:.general)
                },onLock:secure)
                    .privacySensitive()
                #else
                CompanionView(model:inbox,onLock:secure)
                    .privacySensitive()
                #endif
            } else {
                DeviceLockView(gate:gate)
            }
        }.onChange(of:gate.phase) { _,new in
            if new == .open && inbox == nil {
                #if os(iOS)
                inbox = CompanionModel(nameFile:.onDevice())
                #else
                inbox = CompanionModel()
                #endif
            }
        }
        .onChange(of:phase) { _,now in
            if now == .background || (now == .inactive && gate.phase == .open) { secure() }
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in secure() }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didEnterBackgroundNotification)) { _ in secure() }
        #endif
    }

    private func secure() {
        gate.lock()
        inbox?.clearOverlays()
    }
}
