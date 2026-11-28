import CoreImage
import CoreGraphics

/// Strengths for each edit, all in 0...1.
struct BeautySettings: Equatable, Sendable {
    var eyeEnlarge: Double = 0
    var faceSlim: Double = 0
    var skinSmooth: Double = 0
    var blush: Double = 0

    var isIdentity: Bool {
        eyeEnlarge <= 0 && faceSlim <= 0 && skinSmooth <= 0 && blush <= 0
    }
}

/// Face editing built only from stock Core Image filters.
/// All geometry is converted to Core Image pixel space (bottom-left origin) through `FaceGeometry`.
enum BeautyFilter {

    /// Pure function: returns `image` with the edits applied around each face.
    /// `faces` are in Vision-normalized coordinates of the same (upright) image.
    static func apply(_ settings: BeautySettings, to image: CIImage, faces: [DetectedFace]) -> CIImage {
        guard !settings.isIdentity, !faces.isEmpty else { return image }
        let originalExtent = image.extent
        guard originalExtent.width > 0, originalExtent.height > 0, originalExtent.isInfinite == false else { return image }
        let base = originalExtent.origin == .zero
            ? image
            : image.transformed(by: CGAffineTransform(translationX: -originalExtent.minX, y: -originalExtent.minY))
        let extent = CGRect(origin: .zero, size: originalExtent.size)
        let cis = faces.map { CIFace($0, imageSize: extent.size) }

        var out = base
        // Colour/texture edits first, while landmarks still match the source pixels.
        if settings.skinSmooth > 0 {
            for f in cis { out = smoothSkin(out, face: f, amount: clamp01(settings.skinSmooth), extent: extent) }
        }
        if settings.blush > 0 {
            for f in cis { out = addBlush(out, face: f, amount: clamp01(settings.blush), extent: extent) }
        }
        // Geometric warps last.
        out = warpedZeroOrigin(settings, out, cis: cis, extent: extent)
        if originalExtent.origin != .zero {
            out = out.transformed(by: CGAffineTransform(translationX: originalExtent.minX, y: originalExtent.minY))
        }
        return out
    }

    /// Only the geometric warps (eye enlarge, face slim). Used by the reveal view to push
    /// any image (grid, masks, coordinate maps) through exactly the same distortion as the photo.
    /// Output has the same extent as `image`.
    static func applyWarps(_ settings: BeautySettings, to image: CIImage, faces: [DetectedFace]) -> CIImage {
        guard settings.eyeEnlarge > 0 || settings.faceSlim > 0, !faces.isEmpty else { return image }
        let originalExtent = image.extent
        guard originalExtent.width > 0, originalExtent.height > 0, originalExtent.isInfinite == false else { return image }
        let base = originalExtent.origin == .zero
            ? image
            : image.transformed(by: CGAffineTransform(translationX: -originalExtent.minX, y: -originalExtent.minY))
        let extent = CGRect(origin: .zero, size: originalExtent.size)
        var out = warpedZeroOrigin(settings, base, cis: faces.map { CIFace($0, imageSize: extent.size) }, extent: extent)
        if originalExtent.origin != .zero {
            out = out.transformed(by: CGAffineTransform(translationX: originalExtent.minX, y: originalExtent.minY))
        }
        return out
    }

    private static func warpedZeroOrigin(_ settings: BeautySettings, _ image: CIImage,
                                         cis: [CIFace], extent: CGRect) -> CIImage {
        guard settings.eyeEnlarge > 0 || settings.faceSlim > 0 else { return image }
        var warped = image.clampedToExtent()
        for f in cis {
            if settings.eyeEnlarge > 0 { warped = enlargeEyes(warped, face: f, amount: clamp01(settings.eyeEnlarge)) }
            if settings.faceSlim > 0 { warped = slimFace(warped, face: f, amount: clamp01(settings.faceSlim)) }
        }
        return warped.cropped(to: extent)
    }

    private static func clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }

    // MARK: - Face in Core Image pixel space

    private struct CIFace {
        let box: CGRect                       // bottom-left origin pixels
        let regions: [LandmarkRegion: [CGPoint]]

        init(_ face: DetectedFace, imageSize: CGSize) {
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

    // MARK: - Eyes

    private static func enlargeEyes(_ image: CIImage, face: CIFace, amount: Double) -> CIImage {
        var out = image
        for region in [LandmarkRegion.leftEye, .rightEye] {
            guard let c = face.center(region) else { continue }
            let eyeWidth = max(face.width(region), face.box.width * 0.12)
            out = out.applyingFilter("CIBumpDistortion", parameters: [
                kCIInputCenterKey: CIVector(cgPoint: c),
                kCIInputRadiusKey: eyeWidth * 1.6,
                kCIInputScaleKey: 0.5 * amount,
            ])
        }
        return out
    }

    // MARK: - Slim face

    /// A negative bump shrinks content toward its centre. The centre sits inside the face,
    /// slightly in from each lower jaw point, so the jawline is pulled inward.
    private static func slimFace(_ image: CIImage, face: CIFace, amount: Double) -> CIImage {
        let contour = face.points(.faceContour)
        guard contour.count >= 5 else { return image }
        let n = contour.count
        let centerX = face.box.midX
        var out = image
        for t in [0.25, 0.75] {
            let jaw = contour[Int((Double(n - 1) * t).rounded())]
            let c = CGPoint(x: jaw.x + (centerX - jaw.x) * 0.35, y: jaw.y)
            out = out.applyingFilter("CIBumpDistortion", parameters: [
                kCIInputCenterKey: CIVector(cgPoint: c),
                kCIInputRadiusKey: face.box.width * 0.45,
                kCIInputScaleKey: -0.30 * amount,
            ])
        }
        return out
    }

    // MARK: - Skin smoothing

    private static func smoothSkin(_ image: CIImage, face: CIFace, amount: Double, extent: CGRect) -> CIImage {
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
        ctx.addPath(facePath(contour: contour, topY: face.box.maxY))
        ctx.fillPath()
        ctx.setBlendMode(.clear)
        let exclusions: [(LandmarkRegion, CGFloat)] = [
            (.leftEye, 1.5), (.rightEye, 1.5), (.leftEyebrow, 1.3), (.rightEyebrow, 1.3), (.outerLips, 1.15),
        ]
        for (r, scale) in exclusions {
            let pts = face.points(r)
            guard pts.count >= 3, let c = face.center(r) else { continue }
            let scaled = pts.map { CGPoint(x: c.x + ($0.x - c.x) * scale, y: c.y + ($0.y - c.y) * scale) }
            ctx.addPath(polygon(scaled))
            ctx.fillPath()
        }
        guard let maskCG = ctx.makeImage() else { return image }
        let feather = max(2, faceW * 0.025)
        let mask = CIImage(cgImage: maskCG)
            .transformed(by: CGAffineTransform(translationX: region.minX, y: region.minY))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: feather)
            .cropped(to: region)

        let sigma = max(1.5, faceW * (0.006 + 0.010 * amount))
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

    // MARK: - Blush

    private static func addBlush(_ image: CIImage, face: CIFace, amount: Double, extent: CGRect) -> CIImage {
        guard let a = face.center(.leftEye), let b = face.center(.rightEye) else { return image }
        let left = a.x <= b.x ? a : b
        let right = a.x <= b.x ? b : a
        let dx = right.x - left.x, dy = right.y - left.y
        let dist = hypot(dx, dy)
        guard dist > 1 else { return image }
        let e = CGPoint(x: dx / dist, y: dy / dist)          // along the eye line, pointing right
        let up = CGPoint(x: -e.y, y: e.x)                     // perpendicular, pointing up the face
        let radius = max(face.box.width * 0.17, dist * 0.32)
        let drop = face.box.height * 0.20
        let outward = dist * 0.06

        var out = image
        for (eye, side) in [(left, CGFloat(-1)), (right, CGFloat(1))] {
            let c = CGPoint(x: eye.x - up.x * drop + e.x * outward * side,
                            y: eye.y - up.y * drop + e.y * outward * side)
            let pink = CIColor(red: 1.0, green: 0.42, blue: 0.52, alpha: 0.75 * amount)
            let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(cgPoint: c),
                "inputRadius0": radius * 0.2,
                "inputRadius1": radius,
                "inputColor0": pink,
                "inputColor1": pink.settingAlpha(0),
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

private extension CIColor {
    func settingAlpha(_ a: CGFloat) -> CIColor {
        CIColor(red: red, green: green, blue: blue, alpha: a)
    }
}
