import CoreImage
import ImageIO
import MoriKit
#if canImport(UIKit)
import UIKit

extension CGImagePropertyOrientation {
    /// The EXIF-style orientation equivalent to a `UIImage.Orientation`.
    public init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

extension UIImage {
    /// Returns an upright (`.up`) bitmap whose long side is at most `maxLongSide`
    /// pixels (scale 1, so `size` equals pixel size). Bakes in EXIF orientation.
    public func normalized(maxLongSide: CGFloat = 2048) -> UIImage {
        let longSide = max(size.width, size.height)
        let ratio = longSide > maxLongSide ? maxLongSide / longSide : 1
        let target = CGSize(width: (size.width * ratio).rounded(),
                            height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// The image as an upright `CIImage` for MoriKit, honouring `imageOrientation`.
    /// Returns nil for images without a `CGImage` backing.
    public func moriUprightImage(maxLongSide: CGFloat? = nil) -> CIImage? {
        guard let cgImage else { return nil }
        return MoriInput.upright(from: cgImage, orientation: CGImagePropertyOrientation(imageOrientation),
                                 maxLongSide: maxLongSide)
    }
}

#if os(iOS)
import SwiftUI

/// `UIImagePickerController` wrapper for taking a photo with the system camera.
/// The delivered image is normalized (upright, long side at most `maxLongSide`).
public struct CameraPicker: UIViewControllerRepresentable {
    private let maxLongSide: CGFloat
    private let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    public init(maxLongSide: CGFloat = 2048, onImage: @escaping (UIImage) -> Void) {
        self.maxLongSide = maxLongSide
        self.onImage = onImage
    }

    /// Whether the device has a camera the picker can use.
    public static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    public func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    public func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    public func makeCoordinator() -> Coordinator { Coordinator(self) }

    public final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        public func imagePickerController(_ picker: UIImagePickerController,
                                          didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image.normalized(maxLongSide: parent.maxLongSide))
            }
            parent.dismiss()
        }

        public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
#endif
#endif
