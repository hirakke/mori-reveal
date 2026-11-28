import CoreGraphics
import CoreImage
import CoreVideo
import Foundation

/// Renders recipes to bitmaps. Thread-safe: a single `CIContext` is shared by all callers.
///
/// The default context is Metal-backed where available; pass `useSoftwareRenderer: true`
/// for a CPU-only context.
public final class MoriRenderer: @unchecked Sendable {

    /// A renderer with the default (GPU-backed when possible) context, shared by the whole process.
    public static let shared = MoriRenderer()

    /// The context used for all rendering and measuring.
    public let context: CIContext

    /// - Parameter context: supply your own context to share caches with other Core Image work.
    public init(context: CIContext) {
        self.context = context
    }

    public convenience init(useSoftwareRenderer: Bool = false) {
        self.init(context: CIContext(options: [
            .cacheIntermediates: false,
            .useSoftwareRenderer: useSoftwareRenderer,
        ]))
    }

    /// Applies `recipe` and returns the result as a `CGImage` covering the extent of `image`.
    /// Returns nil if Core Image could not render.
    public func render(_ image: CIImage, recipe: BeautyRecipe, faces: [Face]) -> CGImage? {
        let edited = recipe.applying(to: image, faces: faces)
        let extent = image.extent
        guard !extent.isInfinite, !extent.isEmpty else { return nil }
        return context.createCGImage(edited, from: extent)
    }

    /// Applies `recipe` and draws the result into `pixelBuffer` (for live video output).
    /// If the sizes differ, the image is scaled to fill the buffer.
    public func render(_ image: CIImage, recipe: BeautyRecipe, faces: [Face], to pixelBuffer: CVPixelBuffer) {
        var edited = MoriInput.zeroOrigin(recipe.applying(to: image, faces: faces))
        let extent = image.extent
        let w = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let h = CGFloat(CVPixelBufferGetHeight(pixelBuffer))
        if extent.width > 0, extent.height > 0, extent.width != w || extent.height != h {
            edited = edited.transformed(by: CGAffineTransform(scaleX: w / extent.width, y: h / extent.height))
        }
        context.render(edited, to: pixelBuffer)
    }
}
