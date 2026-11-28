import CoreGraphics
import CoreImage
import Foundation

/// When an effect runs inside a `BeautyRecipe`.
public enum EffectStage: Sendable {
    /// Colour and texture edits. They run first, while landmarks still match the source pixels.
    case color
    /// Geometric warps. They run after every `.color` effect and can be replayed on helper
    /// images (grids, masks) to measure what they do; see `RevealAnalyzer`.
    case warp
}

/// A single edit applied around detected faces.
///
/// Implement this to add your own effect and append it to a `BeautyRecipe`. `image` is an
/// upright image (see `MoriInput`) and `faces` are in Vision-normalized coordinates of that
/// same image; use `FaceGeometry` for conversions. Implementations must be pure and must
/// return an image with the same extent as the input.
public protocol FaceEffect: Sendable {
    /// Stable identifier, for example `"eyeEnlarge"`. Defaults to the type name.
    var id: String { get }
    /// Whether this is a colour edit or a geometric warp.
    var stage: EffectStage { get }
    /// Returns `image` with the effect applied. `strength` is in 0...1.
    func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage
}

extension FaceEffect {
    public var id: String { String(describing: type(of: self)) }
}

// MARK: - Shared helpers for the built-in effects

/// A face converted to Core Image pixel space (bottom-left origin) for one image size.
struct CIFace {
    let box: CGRect
    let regions: [LandmarkRegion: [CGPoint]]

    init(_ face: Face, imageSize: CGSize) {
        box = FaceGeometry.ciRect(fromNormalized: face.boundingBox, imageSize: imageSize)
        var r: [LandmarkRegion: [CGPoint]] = [:]
        for (region, pts) in face.regions {
            r[region] = pts.map {
                FaceGeometry.ciPoint(fromLandmark: $0, in: face.boundingBox, imageSize: imageSize)
            }
        }
        regions = r
    }

    func points(_ r: LandmarkRegion) -> [CGPoint] { regions[r] ?? [] }

    func center(_ r: LandmarkRegion) -> CGPoint? {
        let p = points(r)
        guard !p.isEmpty else { return nil }
        let n = CGFloat(p.count)
        return CGPoint(x: p.reduce(0) { $0 + $1.x } / n, y: p.reduce(0) { $0 + $1.y } / n)
    }

    func width(_ r: LandmarkRegion) -> CGFloat {
        let xs = points(r).map(\.x)
        guard let lo = xs.min(), let hi = xs.max() else { return 0 }
        return hi - lo
    }
}

func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }

/// Runs `body` on `image` translated to a zero origin and translates the result back.
/// Returns `image` untouched when `strength` is zero, there are no faces or the extent is unusable.
func withZeroOrigin(_ image: CIImage, faces: [Face], strength: Double,
                    _ body: (_ base: CIImage, _ extent: CGRect, _ faces: [CIFace], _ amount: Double) -> CIImage) -> CIImage {
    let amount = clamp01(strength)
    let originalExtent = image.extent
    guard amount > 0, !faces.isEmpty,
          !originalExtent.isInfinite, originalExtent.width > 0, originalExtent.height > 0 else { return image }
    let base = MoriInput.zeroOrigin(image)
    let extent = CGRect(origin: .zero, size: originalExtent.size)
    var out = body(base, extent, faces.map { CIFace($0, imageSize: extent.size) }, amount)
    if originalExtent.origin != .zero {
        out = out.transformed(by: CGAffineTransform(translationX: originalExtent.minX, y: originalExtent.minY))
    }
    return out
}
