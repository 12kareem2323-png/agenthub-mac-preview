#if os(iOS)
import SwiftUI
import VisionKit
import AVFoundation
#if SWIFT_PACKAGE
import RequestCore
#endif

/// Presented only by the Scan button on a blank Add projects form. VisionKit
/// returns QR text. AgentHub never requests a photo, video or microphone stream.
struct ProjectScanSheet:View {
    let window:RequestWindow
    let ticket:ProjectScan
    let fill:(String)->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @ScreenState private var state = State.checking

    private enum State:Equatable {
        case checking, scanning, stopped(String), finished
    }
    private enum Notice {
        static let unsupported = "This device can’t scan project codes. Type or paste the names from your Mac instead."
        static let denied = "Camera access is off. You can allow it in Settings or enter the project names yourself."
        static let unavailable = "The camera isn’t available right now. Enter names instead or tap Scan again later."
        static let inactive = "Scanning stopped when you left the app. Tap Scan again when you’re ready."
    }

    var body:some View {
        VStack(spacing:0) {
            HStack(spacing:8) {
                Text("Scan project names").font(.title2.bold()).fixedSize(horizontal:false,vertical:true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength:0)
                Button { stop() } label:{
                    Image(systemName:"xmark").font(.body.weight(.semibold))
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel("Cancel scan").accessibilityIdentifier("scan.cancel")
            }.padding(.leading,20).padding(.trailing,8).padding(.vertical,8)
            Divider()
            switch state {
            case .checking, .finished:
                ProgressView("Preparing scanner…").frame(maxWidth:.infinity,maxHeight:.infinity)
            case .scanning:
                GeometryReader { area in
                    let landscape = area.size.width > area.size.height * 1.3
                    let layout = landscape ? AnyLayout(HStackLayout(spacing:0)) : AnyLayout(VStackLayout(spacing:0))
                    layout {
                        ProjectCamera(allowed:{ active && state == .scanning },receive:receive,
                                      unavailable:{ fail(Notice.unavailable) })
                            .accessibilityLabel("Point the camera at the AgentHub project code")
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                        ScrollView {
                            VStack(alignment:.leading,spacing:10) {
                                Text("Point at the code in AgentHub on your Mac.").font(.headline)
                                Text("Choose File → Project names for iPhone or iPad. Select names, review them and choose Show QR code.")
                                Label("Only the names go to the review screen. No images are saved or sent.",systemImage:"lock")
                                    .font(.footnote).foregroundStyle(Color.hubSecondary)
                            }.fixedSize(horizontal:false,vertical:true).padding(18)
                        }.frame(maxWidth:landscape ? area.size.width * 0.47 : nil,
                                maxHeight:landscape ? nil : area.size.height * 0.4)
                    }
                }
            case .stopped(let note):
                ScrollView {
                    VStack(alignment:.leading,spacing:17) {
                        Image(systemName:"qrcode.viewfinder").font(.largeTitle).foregroundStyle(Color.hubAccent)
                        Text("No projects added").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text(note).fixedSize(horizontal:false,vertical:true).accessibilityIdentifier("scan.message")
                    }.frame(maxWidth:510,alignment:.leading).padding(24)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Divider()
            Button { stop() } label:{
                Text("Enter names instead").frame(maxWidth:.infinity)
            }.buttonStyle(CompanionButtonStyle()).padding(.horizontal,18).padding(.vertical,10)
                .frame(maxWidth:550).accessibilityIdentifier("scan.manual")
        }
        .background(Color.hubBase.ignoresSafeArea())
        .tint(Color.hubAccent).privacySensitive()
        .task { await start() }
        .onChange(of:phase) { _,value in
            if value != .active { fail(Notice.inactive) }
        }
        .onDisappear { window.cancelScan(ticket) }
    }

    private var active:Bool {
        window.mayScan(ticket) && phase == .active && UIApplication.shared.applicationState == .active
    }

    private func start() async {
        guard state == .checking, active, !Task.isCancelled else { fail(Notice.inactive); return }
        #if targetEnvironment(simulator)
        // Only the isolated layout test target can supply a synthetic barcode.
        #if LAYOUT_SCAN_FIXTURE
        if let sample = await PracticeScan.example, active, state == .checking {
            state = .scanning
            receive(sample)
            return
        }
        #endif
        fail(Notice.unsupported)
        #else
        guard DataScannerViewController.isSupported else { fail(Notice.unsupported); return }
        let permission = AVCaptureDevice.authorizationStatus(for:.video)
        if permission == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for:.video)
        }
        guard !Task.isCancelled, active, state == .checking else { fail(Notice.inactive); return }
        guard AVCaptureDevice.authorizationStatus(for:.video) == .authorized else { fail(Notice.denied); return }
        guard DataScannerViewController.isAvailable else { fail(Notice.unavailable); return }
        state = .scanning
        #endif
    }

    private func receive(_ payload:String) {
        guard active, state == .scanning else { fail(Notice.inactive); return }
        do {
            let input = try window.readScan(payload,from:ticket)
            state = .finished
            fill(input)
            dismiss()
        } catch {
            fail(error.message)
        }
    }

    private func fail(_ notice:String) {
        guard state == .checking || state == .scanning else { return }
        window.cancelScan(ticket)
        state = .stopped(notice)
    }

    private func stop() {
        window.cancelScan(ticket)
        state = .finished
        dismiss()
    }
}

/// Never respond to a barcode as a URL. Stop the live preview as soon as the
/// first QR payload arrives, on dismissal, or when the application loses focus.
private struct ProjectCamera:UIViewControllerRepresentable {
    let allowed:()->Bool
    let receive:(String)->Void
    let unavailable:()->Void
    func makeUIViewController(context:Context) -> CameraHost {
        CameraHost(owner:self)
    }
    func updateUIViewController(_ host:CameraHost,context:Context) {
        host.owner = self
        if !allowed() { host.stop() }
    }
    static func dismantleUIViewController(_ host:CameraHost,coordinator:()) { host.stop() }

    final class CameraHost:UIViewController,DataScannerViewControllerDelegate {
        var owner:ProjectCamera
        private var scanner:DataScannerViewController?
        private var retired = false

        init(owner:ProjectCamera) {
            self.owner = owner
            super.init(nibName:nil,bundle:nil)
        }
        @available(*,unavailable)
        required init?(coder:NSCoder) { return nil }

        override func viewDidAppear(_ animated:Bool) {
            super.viewDidAppear(animated)
            guard !retired, scanner == nil, owner.allowed() else { return }
            guard AVCaptureDevice.authorizationStatus(for:.video) == .authorized,
                  DataScannerViewController.isSupported, DataScannerViewController.isAvailable else {
                stop()
                owner.unavailable()
                return
            }
            NotificationCenter.default.addObserver(self,selector:#selector(stop),
                name:UIApplication.willResignActiveNotification,object:nil)
            let live = DataScannerViewController(recognizedDataTypes:[.barcode(symbologies:[.qr])],
                qualityLevel:.balanced,recognizesMultipleItems:false,isHighFrameRateTrackingEnabled:false,
                isPinchToZoomEnabled:true,isGuidanceEnabled:true,isHighlightingEnabled:true)
            scanner = live
            live.delegate = self
            addChild(live)
            live.view.frame = view.bounds
            live.view.autoresizingMask = [.flexibleWidth,.flexibleHeight]
            view.addSubview(live.view)
            live.didMove(toParent:self)
            do { try live.startScanning() }
            catch { stop(); owner.unavailable() }
        }

        override func viewWillDisappear(_ animated:Bool) {
            stop()
            super.viewWillDisappear(animated)
        }

        @objc func stop() {
            guard !retired else { return }
            retired = true
            NotificationCenter.default.removeObserver(self,name:UIApplication.willResignActiveNotification,object:nil)
            guard let scanner else { return }
            scanner.delegate = nil
            scanner.stopScanning()
            scanner.willMove(toParent:nil)
            scanner.view.removeFromSuperview()
            scanner.removeFromParent()
            self.scanner = nil
        }

        func dataScanner(_ live:DataScannerViewController,didAdd items:[RecognizedItem],allItems:[RecognizedItem]) {
            guard !retired, live === scanner, owner.allowed(), items.count == 1,
                  case .barcode(let code) = items[0] else { return }
            stop()
            owner.receive(code.payloadStringValue ?? "")
        }

        func dataScanner(_ live:DataScannerViewController,
                         becameUnavailableWithError error:DataScannerViewController.ScanningUnavailable) {
            guard !retired, live === scanner else { return }
            stop()
            owner.unavailable()
        }
    }
}
#endif
