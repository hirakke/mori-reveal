import CoreGraphics
import CoreImage

/// Softens skin texture: a Gaussian blur blended in through a feathered face mask that
/// excludes eyes, eyebrows and lips.
public struct SkinSmoothEffect: FaceEffect {
    public var id: String { "skinSmooth" }
    public var stage: EffectStage { .color }

    /// Blur sigma at strength 0, as a fraction of the face width.
    public var baseSigmaFactor: Double
    /// Extra blur sigma at strength 1, as a fraction of the face width.
    public var extraSigmaFactor: Double
    /// Mask feather sigma as a fraction of the face width.
    public var featherFactor: Double

    public init(baseSigmaFactor: Double = 0.006, extraSigmaFactor: Double = 0.010, featherFactor: Double = 0.025) {
        self.baseSigmaFactor = baseSigmaFactor
        self.extraSigmaFactor = extraSigmaFactor
        self.featherFactor = featherFactor
    }

    public func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
        withZeroOrigin(image, faces: faces, strength: strength) { base, extent, cis, amount in
            var out = base
            for face in cis { out = smooth(out, face: face, amount: amount, extent: extent) }
            return out
        }
    }

    private func smooth(_ image: CIImage, face: CIFace, amount: Double, extent: CGRect) -> CIImage {
        let contour = face.points(.faceContour)
        guard contour.count >= 3 else { return image }

        let faceW = face.box.width
        let region = face.box
            .insetBy(dx: -faceW * 0.3, dy: -face.box.height * 0.2)
            .intersection(extent)
            .integral
            .intersection(extent)
        guard region.width > 1, region.height > 1 else { return image }

        // Mask: filled face (jaw contour + forehead arc up to the bbox top), minus eyes, brows, lips.
        let w = Int(region.width), h = Int(region.height)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.translateBy(x: -region.minX, y: -region.minY)   // CGContext is bottom-left, like Core Image.
        ctx.setFillColor(CGColor(gray: 1, alpha: amount))
        ctx.addPath(Self.facePath(contour: contour, topY: face.box.maxY))
        ctx.fillPath()
        ctx.setBlendMode(.clear)
        let exclusions: [(LandmarkRegion, CGFloat)] = [
            (.leftEye, 1.5), (.rightEye, 1.5), (.leftEyebrow, 1.3), (.rightEyebrow, 1.3), (.outerLips, 1.15),
        ]
        for (r, scale) in exclusions {
            let pts = face.points(r)
            guard pts.count >= 3, let c = face.center(r) else { continue }
            let scaled = pts.map { CGPoint(x: c.x + ($0.x - c.x) * scale, y: c.y + ($0.y - c.y) * scale) }
            ctx.addPath(Self.polygon(scaled))
            ctx.fillPath()
        }
        guard let maskCG = ctx.makeImage() else { return image }
        let feather = max(2, faceW * featherFactor)
        let mask = CIImage(cgImage: maskCG)
            .transformed(by: CGAffineTransform(translationX: region.minX, y: region.minY))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: feather)
            .cropped(to: region)

        let sigma = max(1.5, faceW * (baseSigmaFactor + extraSigmaFactor * amount))
        let blurred = image.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: region)
        return blurred
            .applyingFilter("CIBlendWithMask", parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: mask,
            ])
            .cropped(to: region)
            .composited(over: image)
            .cropped(to: extent)
    }

    private static func polygon(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: pts)
        p.closeSubpath()
        return p
    }

    /// Jaw contour closed over the top with a half-ellipse reaching the bbox top (forehead).
    private static func facePath(contour: [CGPoint], topY: CGFloat) -> CGPath {
        guard let first = contour.first, let last = contour.last else { return CGMutablePath() }
        var pts = contour
        let mid = CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2)
        let rx = abs(last.x - first.x) / 2
        let ry = max(0, topY - mid.y)
        let startAtRight = last.x >= mid.x
        let steps = 16
        for i in 1..<steps {
            let f = Double(i) / Double(steps)
            let theta = startAtRight ? f * .pi : .pi - f * .pi
            pts.append(CGPoint(x: mid.x + rx * cos(theta), y: mid.y + ry * sin(theta)))
        }
        return polygon(pts)
    }
}
