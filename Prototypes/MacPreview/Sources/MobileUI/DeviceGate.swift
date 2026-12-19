import Foundation
import LocalAuthentication
import Observation
import SwiftUI

/// One device-owner authentication per unlock. The system chooses the available
/// biometric or the owner's passcode/password. No password field or app-made PIN.
@MainActor @Observable public final class DeviceGate {
    public enum Phase:Equatable { case locked, authenticating, open }
    public private(set) var phase = Phase.locked
    public private(set) var message:String?
    public private(set) var button = "Unlock AgentHub"
    public private(set) var symbol = "lock.fill"
    @ObservationIgnored public var didUnlock:(@MainActor () -> Void)?
    private var challenge:UUID?
    private var context:LAContext?

    public init() { inspect() }

    public func inspect() {
        let probe = LAContext()
        defer { probe.invalidate() }
        let available = probe.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:nil)
        let owner = probe.canEvaluatePolicy(.deviceOwnerAuthentication,error:nil)
        #if os(iOS)
        let fallback = "Use device passcode"
        #else
        let fallback = "Use Mac password"
        #endif
        button = owner ? fallback : "Try unlocking"
        symbol = "lock.fill"
        if available {
            switch probe.biometryType {
            case .touchID: button = "Unlock with Touch ID"; symbol = "touchid"
            case .faceID: button = "Unlock with Face ID"; symbol = "faceid"
            default: button = "Unlock AgentHub"
            }
        }
    }

    /// Called on sleep, session change, backgrounding or manual lock.
    /// A late result from an invalidated LAContext cannot reopen the app.
    public func lock() {
        challenge = nil
        phase = .locked
        message = nil
        context?.invalidate()
        context = nil
    }

    func start() -> UUID? {
        guard phase == .locked else { return nil }
        let request = UUID()
        challenge = request
        phase = .authenticating
        message = nil
        return request
    }

    func complete(_ request:UUID,allowed:Bool,issue:String? = nil) {
        guard request == challenge, phase == .authenticating else { return }
        challenge = nil
        context?.invalidate()
        context = nil
        phase = allowed ? .open : .locked
        message = allowed ? nil : (issue ?? "Still locked. Try again when you’re ready.")
        if allowed { didUnlock?() }
    }

    public func authenticate() async {
        guard let request = start() else { return }
        let check = LAContext()
        context = check
        check.localizedCancelTitle = "Stay locked"
        check.touchIDAuthenticationAllowableReuseDuration = 0
        var error:NSError?
        guard check.canEvaluatePolicy(.deviceOwnerAuthentication,error:&error) else {
            #if os(iOS)
            let issue = "Set a device passcode in Settings, then try again."
            #else
            let issue = "Unlock your Mac and check your login password in System Settings. Then try again."
            #endif
            complete(request,allowed:false,issue:issue)
            return
        }
        do {
            let approved = try await check.evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason:"Unlock your projects, accounts and drafts.")
            complete(request,allowed:approved && !Task.isCancelled)
        } catch {
            complete(request,allowed:false)
        }
    }

    #if PREVIEW_QA
    // Compiled exclusively in the separate, temporary test application.
    public func fixtureResult(_ success:Bool) {
        if let id = start() { complete(id,allowed:success) }
    }
    #endif
}

public struct DeviceLockView:View {
    @Bindable var gate:DeviceGate
    @Environment(\.dynamicTypeSize) private var typeSize
    public init(gate:DeviceGate) { self.gate = gate }
    public var body:some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 800 && proxy.size.height >= 450 && !typeSize.isAccessibilitySize
            let compact = proxy.size.height < 490
            let shape = RoundedRectangle(cornerRadius:25,style:.continuous)
            ScrollView {
                Group {
                    if wide {
                        HStack(spacing:0) {
                            Color.clear.frame(width:345).overlay { landscape }
                            prompt.frame(maxWidth:.infinity)
                        }.frame(maxWidth:790,minHeight:422).fixedSize(horizontal:false,vertical:true)
                    } else {
                        VStack(spacing:0) {
                            if !compact {
                                landscape.frame(height:min(206,max(126,proxy.size.height * 0.235)))
                            }
                            prompt
                        }.frame(maxWidth:475)
                    }
                }
                .background(Color.hubCard,in:shape).clipShape(shape)
                .overlay(shape.strokeBorder(Color.hubRule,lineWidth:1))
                .shadow(color:.black.opacity(0.055),radius:22,y:10)
                .padding(compact ? 12 : 20).frame(maxWidth:.infinity,minHeight:proxy.size.height)
            }
        }.background(Color.hubBase.ignoresSafeArea()).onAppear { gate.inspect() }
    }

    private var landscape:some View {
        CompanionRidge()
            .overlay(LinearGradient(colors:[Color.black.opacity(0.25),.clear,.clear],
                                    startPoint:.top,endPoint:.bottom))
            .overlay(alignment:.topLeading) {
                HStack(spacing:7) {
                    HubMark().frame(width:29,height:29)
                    Text("AgentHub").font(.system(size:17,weight:.bold)).foregroundStyle(.white)
                }.padding(.horizontal,10).padding(.vertical,7)
                    .background(Color(red:0.02,green:0.16,blue:0.17).opacity(0.86),in:RoundedRectangle(cornerRadius:13))
                    .padding(17).accessibilityHidden(true)
            }
    }

    private var prompt:some View {
        VStack(spacing:17) {
            Image(systemName:gate.symbol).font(.system(size:32,weight:.medium))
                .foregroundStyle(Color.hubAccent).frame(width:64,height:64)
                .background(Color.hubAccent.opacity(0.095),in:Circle()).accessibilityHidden(true)
            VStack(spacing:9) {
                Text("AgentHub is locked").font(.title.bold()).accessibilityAddTraits(.isHeader)
                #if os(macOS)
                Text("Use Touch ID or your Mac password to open your workspace.")
                #else
                Text("Use Face ID, Touch ID or your device passcode to open your workspace.")
                #endif
            }.frame(maxWidth:316).fixedSize(horizontal:false,vertical:true)
            if gate.phase == .authenticating {
                ProgressView("Checking with your device…").controlSize(.regular)
                Button("Stay locked") { gate.lock() }.frame(minHeight:44)
            } else {
                Button { Task { await gate.authenticate() } } label:{
                    HStack(spacing:9) {
                        Image(systemName:gate.symbol)
                        Text(gate.button).font(.headline)
                    }.padding(.horizontal,18).padding(.vertical,13)
                        .frame(maxWidth:285,minHeight:48).foregroundStyle(.white)
                        .background(Color.hubButton,in:RoundedRectangle(cornerRadius:14,style:.continuous))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("gate.unlock")
            }
            if let message = gate.message {
                Text(message).font(.callout).foregroundStyle(Color.hubSecondary)
                    .frame(maxWidth:312).fixedSize(horizontal:false,vertical:true)
            }
            #if os(macOS)
            Text("Locks when you switch apps or after 5 minutes of inactivity.")
                .font(.callout).foregroundStyle(Color.hubSecondary)
                .frame(maxWidth:286).fixedSize(horizontal:false,vertical:true)
            #endif
            Label("Only your device checks your identity.",systemImage:"lock.shield")
                .font(.footnote).foregroundStyle(Color.hubSecondary)
        }.lineSpacing(2).multilineTextAlignment(.center).padding(.horizontal,23).padding(.vertical,27)
            .frame(maxWidth:.infinity)
    }
}
