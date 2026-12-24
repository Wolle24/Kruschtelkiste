import AVFoundation
import SwiftUI
import VisionKit

struct ScanView: View {
    @Environment(Session.self) private var session
    @Environment(\.scenePhase) private var phase
    let visible: Bool

    @State private var path: [Step] = []
    @State private var allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
    @State private var denied = false
    @State private var typed = ""
    @State private var typing = false
    @State private var busy = false
    @State private var hint: String?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if !DataScannerViewController.isSupported {
                    ContentUnavailableView {
                        Label("Dieses Gerät kann nicht scannen", systemImage: "qrcode.viewfinder")
                    } description: {
                        Text("Tippe stattdessen den Kurzcode vom Etikett ein.")
                    } actions: {
                        Button("Kurzcode eingeben") { typing = true }.buttonStyle(.borderedProminent)
                    }
                } else if denied {
                    ContentUnavailableView {
                        Label("Kein Zugriff auf die Kamera", systemImage: "camera")
                    } actions: {
                        Link("Einstellungen öffnen", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                } else if allowed {
                    Scanner(active: visible && path.isEmpty && phase == .active && !busy && !typing, found: open)
                        .ignoresSafeArea()
                        .overlay(alignment: .bottom) {
                            Text(hint ?? "Halte die Kamera auf ein Etikett.")
                                .font(.subheadline).padding(.horizontal, 16).padding(.vertical, 10)
                                .background(.regularMaterial, in: .capsule).padding()
                        }
                } else {
                    Color.clear
                }
            }
            .pageBackground()
            .navigationTitle("Scannen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Kurzcode eingeben", systemImage: "keyboard") { typing = true } }
            .alert("Kurzcode", isPresented: $typing) {
                TextField("Kurzcode", text: $typed).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Abbrechen", role: .cancel) { typed = "" }
                Button("Öffnen") { open(typed) }
            } message: {
                Text("Er steht auf dem Etikett unter dem Namen.")
            }
            .routes()
        }
        .task(id: visible) {
            guard visible, !allowed, DataScannerViewController.isSupported else { return }
            allowed = await AVCaptureDevice.requestAccess(for: .video)
            denied = !allowed
        }
        .sensoryFeedback(.success, trigger: path) { $1.count == 1 && $0.isEmpty }
    }

    private func open(_ text: String) {
        guard !busy else { return }
        guard let code = Format.code(in: text) else {
            hint = "Das ist kein Etikett der Kruschtelkiste."
            if text == typed { session.problem = hint }
            return
        }
        busy = true
        hint = nil
        Task {
            await session.attempt {
                path = [Step(try await session.resolve(code))]
                typed = ""
            }
            busy = false
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let active: Bool
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.found = found
        if active {
            try? scanner.startScanning()
        } else {
            scanner.stopScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var found: (String) -> Void

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ scanner: DataScannerViewController, didAdd added: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in added {
                if let text = code.payloadStringValue { return found(text) }
            }
        }
    }
}
