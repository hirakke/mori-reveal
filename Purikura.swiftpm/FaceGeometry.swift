import CoreGraphics
import ImageIO
#if canImport(UIKit)
import UIKit
#endif

/// The single place where all coordinate conversion lives.
///
/// Conventions used across the app:
/// - Vision returns normalized coordinates (0...1) with a **bottom-left** origin.
///   Landmark region points are normalized **relative to the face bounding box**.
/// - Vision is handed the image together with its EXIF orientation, so results
///   are in the coordinate space of the *upright* image. Because the app
///   normalizes every loaded `UIImage` to `.up` before detection and display,
///   "image pixel coordinates" here means the upright bitmap, top-left origin.
/// - On screen, the image is shown aspect-fit; `displayRect(forImageSize:in:)`
///   gives the rect it occupies inside its container.
enum FaceGeometry {

    /// Vision-normalized rect (bottom-left origin) -> image pixel rect (top-left origin).
    static func imageRect(fromNormalized rect: CGRect, imageSize: CGSize) -> CGRect {
        CGRect(
            x: rect.minX * imageSize.width,
            y: (1 - rect.maxY) * imageSize.height,
            width: rect.width * imageSize.width,
            height: rect.height * imageSize.height
        )
    }

    /// A landmark point (normalized relative to the face bounding box, bottom-left origin)
    /// -> image pixel point (top-left origin).
    static func imagePoint(fromLandmark point: CGPoint,
                           in boundingBox: CGRect,
                           imageSize: CGSize) -> CGPoint {
        // Step 1: region point -> image-normalized (still bottom-left origin).
        let nx = boundingBox.minX + point.x * boundingBox.width
        let ny = boundingBox.minY + point.y * boundingBox.height
        // Step 2: scale to pixels and flip Y to top-left origin.
        return CGPoint(x: nx * imageSize.width, y: (1 - ny) * imageSize.height)
    }

    /// Rect occupied by an aspect-fit image of `imageSize` inside `containerSize`.
    static func displayRect(forImageSize imageSize: CGSize, in containerSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else { return .zero }
        let scale = min(containerSize.width / imageSize.width,
                        containerSize.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (containerSize.width - w) / 2,
                      y: (containerSize.height - h) / 2,
                      width: w, height: h)
    }

    /// Image pixel point -> point inside the container, given the aspect-fit display rect.
    static func displayPoint(fromImagePoint p: CGPoint, imageSize: CGSize, displayRect: CGRect) -> CGPoint {
        CGPoint(x: displayRect.minX + p.x / imageSize.width * displayRect.width,
                y: displayRect.minY + p.y / imageSize.height * displayRect.height)
    }

    /// Image pixel rect -> rect inside the container.
    static func displayRect(fromImageRect r: CGRect, imageSize: CGSize, displayRect: CGRect) -> CGRect {
        let o = displayPoint(fromImagePoint: r.origin, imageSize: imageSize, displayRect: displayRect)
        return CGRect(x: o.x, y: o.y,
                      width: r.width / imageSize.width * displayRect.width,
                      height: r.height / imageSize.height * displayRect.height)
    }

    /// Image pixel point (top-left origin) -> Core Image point (bottom-left origin).
    static func ciPoint(fromImagePoint p: CGPoint, imageSize: CGSize) -> CGPoint {
        CGPoint(x: p.x, y: imageSize.height - p.y)
    }

    /// Core Image point (bottom-left origin) -> image pixel point (top-left origin). Same flip as `ciPoint`.
    static func imagePoint(fromCIPoint p: CGPoint, imageSize: CGSize) -> CGPoint {
        CGPoint(x: p.x, y: imageSize.height - p.y)
    }

    /// A landmark point (normalized relative to the face bounding box) -> Core Image pixel point.
    static func ciPoint(fromLandmark point: CGPoint, in boundingBox: CGRect, imageSize: CGSize) -> CGPoint {
        ciPoint(fromImagePoint: imagePoint(fromLandmark: point, in: boundingBox, imageSize: imageSize),
                imageSize: imageSize)
    }

    /// Vision-normalized rect (bottom-left origin) -> Core Image pixel rect (bottom-left origin).
    static func ciRect(fromNormalized rect: CGRect, imageSize: CGSize) -> CGRect {
        let r = imageRect(fromNormalized: rect, imageSize: imageSize)
        return CGRect(x: r.minX, y: imageSize.height - r.maxY, width: r.width, height: r.height)
    }

#if canImport(UIKit)
    /// Maps `UIImage.Orientation` to the EXIF-style orientation Vision expects.
    static func cgOrientation(from o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: return .up
        case .upMirrored: return .upMirrored
        case .down: return .down
        case .downMirrored: return .downMirrored
        case .left: return .left
        case .leftMirrored: return .leftMirrored
        case .right: return .right
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
#endif
}

#if canImport(UIKit)

extension UIImage {
    /// Returns an upright (`.up`) bitmap whose long side is at most `maxLongSide`
    /// pixels (scale 1, so `size` equals pixel size). Bakes in EXIF orientation.
    func normalized(maxLongSide: CGFloat = 2048) -> UIImage {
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
}
#endif
