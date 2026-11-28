import CoreGraphics
import CoreImage

/// Slims the face by pulling the lower jaw inward.
///
/// A negative bump shrinks content toward its centre. The centre sits inside the face,
/// slightly in from each lower jaw point, so the jawline moves inward.
public struct FaceSlimEffect: FaceEffect {
    public var id: String { "faceSlim" }
    public var stage: EffectStage { .warp }

    /// Bump scale at strength 1. Negative values shrink.
    public var maxScale: Double
    /// How far the bump centre sits inward from the jaw point (0 = on the jaw, 1 = on the face centre line).
    public var inset: Double
    /// Distortion radius as a multiple of the face width.
    public var radiusFactor: Double
    /// Positions along the face contour (0...1) where the jaw is pulled in.
    public var contourPositions: [Double]

    public init(maxScale: Double = -0.30, inset: Double = 0.35, radiusFactor: Double = 0.45,
                contourPositions: [Double] = [0.25, 0.75]) {
        self.maxScale = maxScale
        self.inset = inset
        self.radiusFactor = radiusFactor
        self.contourPositions = contourPositions
    }

    public func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
        withZeroOrigin(image, faces: faces, strength: strength) { base, extent, cis, amount in
            var out = base.clampedToExtent()
            for face in cis {
                let contour = face.points(.faceContour)
                guard contour.count >= 5 else { continue }
                let n = contour.count
                let centerX = face.box.midX
                for t in contourPositions {
                    let jaw = contour[Int((Double(n - 1) * t).rounded())]
                    let c = CGPoint(x: jaw.x + (centerX - jaw.x) * inset, y: jaw.y)
                    out = out.applyingFilter("CIBumpDistortion", parameters: [
                        kCIInputCenterKey: CIVector(cgPoint: c),
                        kCIInputRadiusKey: face.box.width * radiusFactor,
                        kCIInputScaleKey: maxScale * amount,
                    ])
                }
            }
            return out.cropped(to: extent)
        }
    }
}
