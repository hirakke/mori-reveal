import CoreGraphics
import CoreImage

/// Multiplies a soft round patch of colour onto each cheek.
public struct BlushEffect: FaceEffect, @unchecked Sendable {
    public var id: String { "blush" }
    public var stage: EffectStage { .color }

    /// Patch colour. Its alpha is ignored; see `maxAlpha`.
    public var color: CIColor
    /// Patch opacity at strength 1.
    public var maxAlpha: Double
    /// Patch radius as a fraction of the face width (the larger of this and the eye-distance rule is used).
    public var radiusFactor: Double
    /// How far below the eye line the patch sits, as a fraction of the face height.
    public var dropFactor: Double

    public init(color: CIColor = CIColor(red: 1.0, green: 0.42, blue: 0.52),
                maxAlpha: Double = 0.75,
                radiusFactor: Double = 0.17,
                dropFactor: Double = 0.20) {
        self.color = color
        self.maxAlpha = maxAlpha
        self.radiusFactor = radiusFactor
        self.dropFactor = dropFactor
    }

    public func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
        withZeroOrigin(image, faces: faces, strength: strength) { base, extent, cis, amount in
            var out = base
            for face in cis { out = blush(out, face: face, amount: amount, extent: extent) }
            return out
        }
    }

    private func blush(_ image: CIImage, face: CIFace, amount: Double, extent: CGRect) -> CIImage {
        guard let a = face.center(.leftEye), let b = face.center(.rightEye) else { return image }
        let left = a.x <= b.x ? a : b
        let right = a.x <= b.x ? b : a
        let dx = right.x - left.x, dy = right.y - left.y
        let dist = hypot(dx, dy)
        guard dist > 1 else { return image }
        let e = CGPoint(x: dx / dist, y: dy / dist)          // along the eye line, pointing right
        let up = CGPoint(x: -e.y, y: e.x)                     // perpendicular, pointing up the face
        let radius = max(face.box.width * radiusFactor, dist * 0.32)
        let drop = face.box.height * dropFactor
        let outward = dist * 0.06

        var out = image
        for (eye, side) in [(left, CGFloat(-1)), (right, CGFloat(1))] {
            let c = CGPoint(x: eye.x - up.x * drop + e.x * outward * side,
                            y: eye.y - up.y * drop + e.y * outward * side)
            let tint = CIColor(red: color.red, green: color.green, blue: color.blue, alpha: maxAlpha * amount)
            let clear = CIColor(red: color.red, green: color.green, blue: color.blue, alpha: 0)
            let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(cgPoint: c),
                "inputRadius0": radius * 0.2,
                "inputRadius1": radius,
                "inputColor0": tint,
                "inputColor1": clear,
            ])?.outputImage
            guard let gradient else { continue }
            let patch = CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
                .intersection(extent)
            out = gradient.cropped(to: patch)
                .applyingFilter("CIMultiplyBlendMode", parameters: [kCIInputBackgroundImageKey: out])
                .composited(over: out)
                .cropped(to: extent)
        }
        return out
    }
}
