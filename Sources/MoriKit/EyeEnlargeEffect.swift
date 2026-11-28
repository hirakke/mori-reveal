import CoreGraphics
import CoreImage

/// Enlarges both eyes with a bump distortion centred on each eye.
public struct EyeEnlargeEffect: FaceEffect {
    public var id: String { "eyeEnlarge" }
    public var stage: EffectStage { .warp }

    /// Distortion radius as a multiple of the eye width.
    public var radiusFactor: Double
    /// Bump scale at strength 1. Positive values enlarge.
    public var maxScale: Double
    /// Lower bound for the eye width, as a fraction of the face width (guards against tiny landmark sets).
    public var minEyeWidthFactor: Double

    public init(radiusFactor: Double = 1.6, maxScale: Double = 0.5, minEyeWidthFactor: Double = 0.12) {
        self.radiusFactor = radiusFactor
        self.maxScale = maxScale
        self.minEyeWidthFactor = minEyeWidthFactor
    }

    public func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
        withZeroOrigin(image, faces: faces, strength: strength) { base, extent, cis, amount in
            var out = base.clampedToExtent()
            for face in cis {
                for region in [LandmarkRegion.leftEye, .rightEye] {
                    guard let c = face.center(region) else { continue }
                    let eyeWidth = max(face.width(region), face.box.width * minEyeWidthFactor)
                    out = out.applyingFilter("CIBumpDistortion", parameters: [
                        kCIInputCenterKey: CIVector(cgPoint: c),
                        kCIInputRadiusKey: eyeWidth * radiusFactor,
                        kCIInputScaleKey: maxScale * amount,
                    ])
                }
            }
            return out.cropped(to: extent)
        }
    }
}
