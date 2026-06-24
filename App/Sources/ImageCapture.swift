import SwiftUI
import PhotosUI
import UIKit

/// Downscale + JPEG-compress a captured image so the encrypted vault stays light.
enum ImageEncoding {
    static func encode(_ image: UIImage, maxDimension: CGFloat = 1400, quality: CGFloat = 0.6) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let scaled = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        return scaled.jpegData(compressionQuality: quality)
    }
}

/// A front/back photo slot: shows the image or an "Add" placeholder; lets the user take a
/// photo, pick from the library, or remove. Binds to optional compressed JPEG data.
struct ImageSlot: View {
    let label: String
    @Binding var data: Data?

    @State private var dialog = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var viewing = false

    private var uiImage: UIImage? { data.flatMap(UIImage.init(data:)) }

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if let uiImage {
                    Image(uiImage: uiImage)
                        .resizable().scaledToFill()
                        .frame(height: 104).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.12)))
                        .onTapGesture { viewing = true }
                } else {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(.secondarySystemBackground))
                        .frame(height: 104)
                        .overlay(
                            VStack(spacing: 4) {
                                Image(systemName: "camera.fill")
                                Text("Add \(label)").font(.caption)
                            }.foregroundStyle(.secondary)
                        )
                        .onTapGesture { dialog = true }
                }
            }

            HStack {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if data != nil {
                    Button { dialog = true } label: { Image(systemName: "pencil") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
        }
        .confirmationDialog(label, isPresented: $dialog, titleVisibility: .visible) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo") { showCamera = true }
            }
            Button("Choose from Library") { showLibrary = true }
            if data != nil { Button("Remove", role: .destructive) { data = nil } }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in data = ImageEncoding.encode(image) }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let d = try? await item.loadTransferable(type: Data.self),
                   let ui = UIImage(data: d) {
                    data = ImageEncoding.encode(ui)
                }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $viewing) {
            if let uiImage { FullImageView(image: uiImage) }
        }
    }
}

/// UIKit camera bridge (PhotosPicker covers the library; the camera needs this).
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Full-screen, pinch-to-zoom viewer for a stored photo.
struct FullImageView: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    @State private var scale: CGFloat = 1

    var body: some View {
        NavigationStack {
            Color.black.ignoresSafeArea().overlay(
                Image(uiImage: image)
                    .resizable().scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnificationGesture()
                        .onChanged { scale = max(1, $0) }
                        .onEnded { _ in withAnimation { scale = max(1, min(scale, 4)) } })
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.tint(.white)
                }
            }
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }
}
