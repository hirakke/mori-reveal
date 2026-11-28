import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import ImageIO

/// Builds the **upright** `CIImage` that every detector and effect in MoriKit expects:
/// EXIF orientation baked in, extent origin at zero, optionally downscaled.
///
/// The same entry points serve still photos (`CGImage` + EXIF orientation) and live camera
/// frames (`CVPixelBuffer` + the orientation that makes the buffer upright, for example
/// `.leftMirrored` for a portrait front camera).
public enum MoriInput {

    /// Upright image from a `CGImage` and the orientation it is stored with.
    /// - Parameter maxLongSide: if set, the result is downscaled so its long side is at most this many pixels.
    public static func upright(from cgImage: CGImage,
                               orientation: CGImagePropertyOrientation = .up,
                               maxLongSide: CGFloat? = nil) -> CIImage {
        upright(from: CIImage(cgImage: cgImage), orientation: orientation, maxLongSide: maxLongSide)
    }

    /// Upright image from a camera frame and the orientation that makes it upright.
    public static func upright(from pixelBuffer: CVPixelBuffer,
                               orientation: CGImagePropertyOrientation = .up,
                               maxLongSide: CGFloat? = nil) -> CIImage {
        upright(from: CIImage(cvPixelBuffer: pixelBuffer), orientation: orientation, maxLongSide: maxLongSide)
    }

    /// Upright image from any `CIImage` and the orientation it is stored with.
    public static func upright(from image: CIImage,
                               orientation: CGImagePropertyOrientation = .up,
                               maxLongSide: CGFloat? = nil) -> CIImage {
        var out = orientation == .up ? image : image.oriented(orientation)
        out = zeroOrigin(out)
        if let maxLongSide, maxLongSide > 0 {
            out = downscaled(out, maxLongSide: maxLongSide)
        }
        return out
    }

    /// Reads an image file and returns it upright, using its EXIF orientation.
    public static func upright(contentsOf url: URL, maxLongSide: CGFloat? = nil) -> CIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return upright(from: source, maxLongSide: maxLongSide)
    }

    /// Decodes image data (JPEG, HEIC, PNG...) and returns it upright, using its EXIF orientation.
    public static func upright(from data: Data, maxLongSide: CGFloat? = nil) -> CIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return upright(from: source, maxLongSide: maxLongSide)
    }

    /// The orientation stored in an image source (`.up` when absent).
    public static func orientation(of source: CGImageSource) -> CGImagePropertyOrientation {
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let raw = props[kCGImagePropertyOrientation] as? UInt32,
           let o = CGImagePropertyOrientation(rawValue: raw) {
            return o
        }
        return .up
    }

    private static func upright(from source: CGImageSource, maxLongSide: CGFloat?) -> CIImage? {
        guard let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return upright(from: cg, orientation: orientation(of: source), maxLongSide: maxLongSide)
    }

    /// Translates the image so its extent starts at (0, 0).
    public static func zeroOrigin(_ image: CIImage) -> CIImage {
        let e = image.extent
        guard !e.isInfinite, e.origin != .zero else { return image }
        return image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
    }

    private static func downscaled(_ image: CIImage, maxLongSide: CGFloat) -> CIImage {
        let e = image.extent
        let long = max(e.width, e.height)
        guard long > maxLongSide, long.isFinite else { return image }
        let k = maxLongSide / long
        let target = CGSize(width: max(1, (e.width * k).rounded()), height: max(1, (e.height * k).rounded()))
        let scaled = image.transformed(by: CGAffineTransform(scaleX: target.width / e.width,
                                                             y: target.height / e.height),
                                       highQualityDownsample: true)
        return zeroOrigin(scaled).cropped(to: CGRect(origin: .zero, size: target))
    }
}
