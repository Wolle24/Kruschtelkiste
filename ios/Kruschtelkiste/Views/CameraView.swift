import AVFoundation
import SwiftUI

/// Takes one photo, upright or sideways. The camera screen that comes with iOS works upright only.
struct CameraView: View {
    @Environment(\.dismiss) private var dismiss
    let picked: (UIImage) -> Void

    @State private var camera = Camera()
    @State private var photo: UIImage?
    @State private var denied = false
    @State private var zoomStart: CGFloat?

    /// The simulator has no camera. The tests open the screen there anyway, to turn the device.
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video) != nil || CommandLine.arguments.contains("-ohne-kamera") }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let photo {
                Image(uiImage: photo).resizable().scaledToFit().accessibilityLabel("Aufgenommenes Foto")
            } else if denied {
                ContentUnavailableView {
                    Label("Kein Zugriff auf die Kamera", systemImage: "camera")
                } actions: {
                    Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
                }
            } else {
                Preview(camera: camera).ignoresSafeArea()
                    .gesture(MagnifyGesture().onChanged { value in
                        let start = zoomStart ?? camera.zoom
                        zoomStart = start
                        camera.zoom = start * value.magnification
                    }.onEnded { _ in zoomStart = nil })
            }
        }
        .safeAreaInset(edge: .bottom) { controls }
        .environment(\.colorScheme, .dark)
        .task {
            guard await AVCaptureDevice.requestAccess(for: .video) else { denied = true; return }
            camera.start()
        }
        .onDisappear { camera.stop() }
    }

    private var controls: some View {
        HStack {
            Button(photo == nil ? "Abbrechen" : "Wiederholen") {
                if photo == nil { dismiss() } else { photo = nil; camera.start() }
            }
            .accessibilityIdentifier("Kamera schließen")
            .frame(maxWidth: .infinity, alignment: .leading)
            if photo == nil {
                Button {
                    camera.take { image in
                        photo = image
                        if image != nil { camera.stop() }
                    }
                } label: {
                    Circle().fill(.white).frame(width: 64, height: 64)
                        .padding(5).overlay { Circle().stroke(.white, lineWidth: 3) }
                }
                .accessibilityLabel("Foto aufnehmen")
                .disabled(denied || !camera.ready)
            }
            Group {
                if let photo {
                    Button("Foto verwenden") {
                        picked(photo)
                        dismiss()
                    }
                    .bold()
                } else if camera.hasFlash {
                    Button(camera.flash ? "Blitz ausschalten" : "Blitz einschalten",
                           systemImage: camera.flash ? "bolt.fill" : "bolt.slash.fill") { camera.flash.toggle() }
                        .labelStyle(.iconOnly).font(.title2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .tint(.white)
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(.black.opacity(0.4))
    }

    private struct Preview: UIViewRepresentable {
        let camera: Camera

        final class Screen: UIView {
            override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
            var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        }

        func makeUIView(context: Context) -> Screen {
            let view = Screen()
            view.preview.videoGravity = .resizeAspect
            camera.show(in: view.preview)
            return view
        }

        func updateUIView(_ view: Screen, context: Context) {}
    }
}

@Observable
final class Camera: NSObject, AVCapturePhotoCaptureDelegate {
    private(set) var ready = false
    private(set) var hasFlash = false
    var flash = false

    @ObservationIgnored private let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    /// Starting and stopping blocks, so it stays away from the main thread.
    @ObservationIgnored private let queue = DispatchQueue(label: "kamera")
    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private weak var layer: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var watching: NSKeyValueObservation?
    @ObservationIgnored private var done: ((UIImage?) -> Void)?

    /// 1 is the view of the normal lens, also on cameras that start with a wider one.
    var zoom: CGFloat {
        get { (device?.videoZoomFactor ?? 1) / normal }
        set {
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            let most = min(device.maxAvailableVideoZoomFactor, normal * 8)
            device.videoZoomFactor = min(max(newValue * normal, device.minAvailableVideoZoomFactor), most)
            device.unlockForConfiguration()
        }
    }

    private var normal: CGFloat {
        guard let device, device.constituentDevices.first?.deviceType == .builtInUltraWideCamera else { return 1 }
        return device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1
    }

    func start() {
        if device == nil { setUp() }
        guard device != nil else { return }
        queue.async { [self] in
            if !session.isRunning { session.startRunning() }
            DispatchQueue.main.async { self.ready = true }
        }
    }

    func stop() {
        ready = false
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    private func setUp() {
        // The combined cameras change to the close-up lens by themselves.
        let kinds: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        guard let found = AVCaptureDevice.DiscoverySession(deviceTypes: kinds, mediaType: .video, position: .back).devices.first
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: found) else { return }
        session.beginConfiguration()
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(output) else { return session.commitConfiguration() }
        session.addInput(input)
        session.addOutput(output)
        // Next to another app on iPad.
        if session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
        session.commitConfiguration()
        device = found
        hasFlash = output.supportedFlashModes.contains(.on)
        zoom = 1
        if let layer { follow(layer) }
    }

    func show(in layer: AVCaptureVideoPreviewLayer) {
        layer.session = session
        self.layer = layer
        if device != nil { follow(layer) }
    }

    /// Keeps the picture level while the device is turned.
    private func follow(_ layer: AVCaptureVideoPreviewLayer) {
        guard let device else { return }
        let rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        self.rotation = rotation
        watching = rotation.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak layer] rotation, _ in
            let angle = rotation.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                if let connection = layer?.connection, connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
            }
        }
    }

    func take(_ done: @escaping (UIImage?) -> Void) {
        guard ready, self.done == nil, let connection = output.connection(with: .video), connection.isActive else { return }
        // Also right when the screen itself is locked to upright.
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        self.done = done
        let settings = AVCapturePhotoSettings()
        if hasFlash { settings.flashMode = flash ? .on : .off }
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        DispatchQueue.main.async { [self] in
            done?(image)
            done = nil
        }
    }
}
