import PhotosUI
import SwiftUI

/// Takes a photo with the camera or picks one from the library.
struct PhotoButtons: View {
    let title: String
    let picked: (UIImage) -> Void
    @State private var camera = false
    @State private var library = false
    @State private var selection: PhotosPickerItem?

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Foto aufnehmen", systemImage: "camera") { camera = true }
            }
            Button("Aus der Mediathek", systemImage: "photo.on.rectangle") { library = true }
        } label: {
            Label(title, systemImage: "camera")
        }
        .photosPicker(isPresented: $library, selection: $selection, matching: .images)
        .onChange(of: selection) {
            guard let selection else { return }
            Task {
                if let data = try? await selection.loadTransferable(type: Data.self), let image = UIImage(data: data) { picked(image) }
                self.selection = nil
            }
        }
        .fullScreenCover(isPresented: $camera) { Camera(picked: picked).ignoresSafeArea() }
    }
}

/// Shows the photo of a place or an item and replaces it on the server.
struct PhotoEditor: View {
    @Environment(Session.self) private var session
    let photo: String
    let url: String
    @State private var busy = false
    @State private var large = false

    var body: some View {
        if !photo.isEmpty {
            Button { large = true } label: {
                Photo(name: photo).frame(maxWidth: .infinity).frame(height: 200).clipShape(.rect(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Foto vergrößern")
            .sheet(isPresented: $large) { FullPhoto(name: photo) }
        }
        PhotoButtons(title: busy ? "Lädt …" : photo.isEmpty ? "Foto hinzufügen" : "Foto ersetzen") { save($0) }.disabled(busy)
        if !photo.isEmpty {
            Button("Foto löschen", systemImage: "trash", role: .destructive) { save(nil) }.foregroundStyle(.red).disabled(busy)
        }
    }

    private func save(_ image: UIImage?) {
        busy = true
        Task {
            await session.attempt { try await session.setPhoto(image, at: url) }
            busy = false
        }
    }
}

private struct FullPhoto: View {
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
