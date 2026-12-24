import PhotosUI
import SwiftUI

enum PhotoSource { case camera, library }

/// The entries for a menu or a form. The view around them needs `photoSource`.
struct PhotoButtons: View {
    @Binding var source: PhotoSource?

    var body: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            // Goes straight to the server; nothing is written to the photo library.
            Button("Foto aufnehmen", systemImage: "camera") { source = .camera }
        }
        Button("Bild aus der Mediathek", systemImage: "photo.on.rectangle") { source = .library }
    }
}

extension View {
    /// Opens the camera or the photo library.
    func photoSource(_ source: Binding<PhotoSource?>, picked: @escaping (UIImage) -> Void) -> some View {
        modifier(PhotoSourceModifier(source: source, picked: picked))
    }
}

private struct PhotoSourceModifier: ViewModifier {
    @Binding var source: PhotoSource?
    let picked: (UIImage) -> Void
    @State private var selection: PhotosPickerItem?

    private func shows(_ wanted: PhotoSource) -> Binding<Bool> {
        Binding { source == wanted } set: { if !$0, source == wanted { source = nil } }
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: shows(.camera)) { Camera(picked: picked).ignoresSafeArea() }
            .photosPicker(isPresented: shows(.library), selection: $selection, matching: .images)
            .onChange(of: selection) {
                guard let selection else { return }
                Task {
                    if let data = try? await selection.loadTransferable(type: Data.self), let image = UIImage(data: data) { picked(image) }
                    self.selection = nil
                }
            }
    }
}

struct FullPhoto: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let name: String
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFit() } else { ProgressView() }
            }
            .toolbar { Button("Fertig") { dismiss() } }
        }
        .task { image = await session.photo(name) }
    }
}

private struct Camera: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let picked: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: Camera

        init(_ parent: Camera) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.picked(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
