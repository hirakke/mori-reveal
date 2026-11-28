import CoreGraphics

/// The single place where all coordinate conversion lives.
///
/// Conventions:
/// - Vision returns normalized coordinates (0...1) with a **bottom-left** origin.
///   Landmark region points are normalized **relative to the face bounding box**.
/// - "Image pixel" coordinates are those of the *upright* bitmap with a **top-left** origin
///   (the way UI frameworks address images).
/// - "Core Image" coordinates are pixels of the upright image with a **bottom-left** origin.
/// - On screen an image is usually shown aspect-fit; `displayRect(forImageSize:in:)` gives the
///   rect it occupies inside its container.
public enum FaceGeometry {

    // MARK: Normalized <-> image pixels (top-left)

    /// Vision-normalized rect (bottom-left origin) to image pixel rect (top-left origin).
    public static func imageRect(fromNormalized rect: CGRect, imageSize: CGSize) -> CGRect {
        CGRect(
            x: rect.minX * imageSize.width,
            y: (1 - rect.maxY) * imageSize.height,
            width: rect.width * imageSize.width,
            height: rect.height * imageSize.height
        )
    }

    /// Image pixel rect (top-left origin) to Vision-normalized rect (bottom-left origin).
    public static func normalizedRect(fromImageRect rect: CGRect, imageSize: CGSize) -> CGRect {
        CGRect(
            x: rect.minX / imageSize.width,
            y: 1 - rect.maxY / imageSize.height,
            width: rect.width / imageSize.width,
            height: rect.height / imageSize.height
        )
    }

    /// A landmark point (normalized relative to the face bounding box, bottom-left origin)
    /// to image pixel point (top-left origin).
    public static func imagePoint(fromLandmark point: CGPoint,
                                  in boundingBox: CGRect,
                                  imageSize: CGSize) -> CGPoint {
        // Region point -> image-normalized (still bottom-left origin), then scale and flip Y.
        let nx = boundingBox.minX + point.x * boundingBox.width
        let ny = boundingBox.minY + point.y * boundingBox.height
        return CGPoint(x: nx * imageSize.width, y: (1 - ny) * imageSize.height)
    }

    /// Image pixel point (top-left origin) to a landmark point normalized relative to `boundingBox`.
    public static func landmark(fromImagePoint p: CGPoint,
                                in boundingBox: CGRect,
                                imageSize: CGSize) -> CGPoint {
        let nx = p.x / imageSize.width
        let ny = 1 - p.y / imageSize.height
        return CGPoint(x: (nx - boundingBox.minX) / boundingBox.width,
                       y: (ny - boundingBox.minY) / boundingBox.height)
    }

    // MARK: Image pixels <-> Core Image

    /// Image pixel point (top-left origin) to Core Image point (bottom-left origin).
    public static func ciPoint(fromImagePoint p: CGPoint, imageSize: CGSize) -> CGPoint {
        CGPoint(x: p.x, y: imageSize.height - p.y)
    }

    /// Core Image point (bottom-left origin) to image pixel point (top-left origin).
    public static func imagePoint(fromCIPoint p: CGPoint, imageSize: CGSize) -> CGPoint {
        CGPoint(x: p.x, y: imageSize.height - p.y)
    }

    /// A landmark point (normalized relative to the face bounding box) to a Core Image pixel point.
    public static func ciPoint(fromLandmark point: CGPoint, in boundingBox: CGRect, imageSize: CGSize) -> CGPoint {
        ciPoint(fromImagePoint: imagePoint(fromLandmark: point, in: boundingBox, imageSize: imageSize),
                imageSize: imageSize)
    }

    /// Vision-normalized rect (bottom-left origin) to Core Image pixel rect (bottom-left origin).
    public static func ciRect(fromNormalized rect: CGRect, imageSize: CGSize) -> CGRect {
        let r = imageRect(fromNormalized: rect, imageSize: imageSize)
        return CGRect(x: r.minX, y: imageSize.height - r.maxY, width: r.width, height: r.height)
    }

    /// Core Image pixel rect (bottom-left origin) to Vision-normalized rect (bottom-left origin).
    public static func normalizedRect(fromCIRect rect: CGRect, imageSize: CGSize) -> CGRect {
        CGRect(x: rect.minX / imageSize.width,
               y: rect.minY / imageSize.height,
               width: rect.width / imageSize.width,
               height: rect.height / imageSize.height)
    }

    // MARK: Display (aspect fit)

    /// Rect occupied by an aspect-fit image of `imageSize` inside `containerSize`.
    public static func displayRect(forImageSize imageSize: CGSize, in containerSize: CGSize) -> CGRect {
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
    public static func displayPoint(fromImagePoint p: CGPoint, imageSize: CGSize, displayRect: CGRect) -> CGPoint {
        CGPoint(x: displayRect.minX + p.x / imageSize.width * displayRect.width,
                y: displayRect.minY + p.y / imageSize.height * displayRect.height)
    }

    /// Image pixel rect -> rect inside the container.
    public static func displayRect(fromImageRect r: CGRect, imageSize: CGSize, displayRect: CGRect) -> CGRect {
        let o = displayPoint(fromImagePoint: r.origin, imageSize: imageSize, displayRect: displayRect)
        return CGRect(x: o.x, y: o.y,
                      width: r.width / imageSize.width * displayRect.width,
                      height: r.height / imageSize.height * displayRect.height)
    }
}
