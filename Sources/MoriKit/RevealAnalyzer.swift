import CoreGraphics
import CoreImage
import Foundation

/// Per-face numbers produced by `RevealAnalyzer`. Changes are fractions (0.18 means +18%).
public struct FaceRevealMetrics: Identifiable, Sendable {
    /// The `Face.id` these numbers belong to.
    public let id: UUID
    /// Change of the eye area caused by the recipe's warp effects.
    public var eyeAreaChange: Double
    /// Change of the face-contour area caused by the recipe's warp effects.
    public var faceAreaChange: Double
    /// Strength (0...1) of every effect in the recipe, keyed by `FaceEffect.id`.
    public var effectStrengths: [String: Double]

    public init(id: UUID, eyeAreaChange: Double, faceAreaChange: Double, effectStrengths: [String: Double]) {
        self.id = id
        self.eyeAreaChange = eyeAreaChange
        self.faceAreaChange = faceAreaChange
        self.effectStrengths = effectStrengths
    }
}

/// Everything a "reveal" screen needs.
public struct RevealReport: @unchecked Sendable {
    /// Cyan grid pushed through the recipe's warps, transparent elsewhere. Same size as the photo.
    public var mesh: CGImage?
    /// One entry per face, in the order of the input faces.
    public var faces: [FaceRevealMetrics]
    /// Per face, landmarks after the warps, in image pixels (top-left origin).
    public var movedLandmarks: [[LandmarkRegion: [CGPoint]]]

    public init(mesh: CGImage?, faces: [FaceRevealMetrics], movedLandmarks: [[LandmarkRegion: [CGPoint]]]) {
        self.mesh = mesh
        self.faces = faces
        self.movedLandmarks = movedLandmarks
    }
}

/// Shows what a recipe does to the geometry of a photo.
///
/// Helper images (a grid, masks, a coordinate map) are pushed through `recipe.warpsOnly`, so the
/// maths of the distortion is never re-implemented here and custom warp effects are measured too.
public struct RevealAnalyzer: @unchecked Sendable {

    /// Which region's area to measure.
    public enum AreaMeasure: Sendable {
        /// Both eyes together.
        case eyes
        /// The polygon of the face contour (jaw line).
        case faceContour
    }

    private let context: CIContext

    public init(renderer: MoriRenderer = .shared) {
        self.context = renderer.context
    }

    /// Computes the mesh, moved landmarks and per-face metrics in one go.
    public func analyze(recipe: BeautyRecipe, faces: [Face], imageSize: CGSize) -> RevealReport {
        var strengths: [String: Double] = [:]
        for e in recipe.entries { strengths[e.effect.id] = max(strengths[e.effect.id] ?? 0, min(max(e.strength, 0), 1)) }
        let metrics = faces.map { f in
            FaceRevealMetrics(id: f.id,
                              eyeAreaChange: areaChange(.eyes, face: f, imageSize: imageSize, recipe: recipe),
                              faceAreaChange: areaChange(.faceContour, face: f, imageSize: imageSize, recipe: recipe),
                              effectStrengths: strengths)
        }
        return RevealReport(mesh: warpedMesh(recipe: recipe, faces: faces, size: imageSize),
                            faces: metrics,
                            movedLandmarks: movedLandmarks(recipe: recipe, faces: faces, imageSize: imageSize))
    }

    // MARK: - Mesh

    /// Transparent image with cyan lines every 2% of the long side. Lines are offset by half a
    /// spacing so none sits on the border (the warp clamps edge pixels).
    public func meshImage(size: CGSize) -> CIImage? {
        let w = Int(size.width), h = Int(size.height)
        guard w > 0, h > 0, let ctx = Self.rgbaContext(w, h) else { return nil }
        let long = CGFloat(max(w, h))
        let spacing = long * 0.02
        ctx.setStrokeColor(CGColor(red: 0, green: 0.9, blue: 1, alpha: 0.9))
        ctx.setLineWidth(max(1, long / 1000))
        var x = spacing / 2
        while x < CGFloat(w) { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: CGFloat(h))); x += spacing }
        var y = spacing / 2
        while y < CGFloat(h) { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: CGFloat(w), y: y)); y += spacing }
        ctx.strokePath()
        return ctx.makeImage().map { CIImage(cgImage: $0) }
    }

    /// The mesh pushed through the recipe's warps, rendered at `size`.
    public func warpedMesh(recipe: BeautyRecipe, faces: [Face], size: CGSize) -> CGImage? {
        guard let grid = meshImage(size: size) else { return nil }
        let warped = recipe.applyingWarpsOnly(to: grid, faces: faces)
        return context.createCGImage(warped, from: CGRect(origin: .zero, size: size))
    }

    // MARK: - Area change

    /// (area after the warps) / (area before) - 1, using a white-on-black mask of the region.
    public func areaChange(_ measure: AreaMeasure, face: Face, imageSize: CGSize, recipe: BeautyRecipe) -> Double {
        let size = Self.scaled(imageSize, longSide: 512)
        let regions: [LandmarkRegion] = measure == .eyes ? [.leftEye, .rightEye] : [.faceContour]
        let polys = regions.compactMap { r -> [CGPoint]? in
            guard let pts = face.regions[r], pts.count >= 3 else { return nil }
            return pts.map { FaceGeometry.ciPoint(fromLandmark: $0, in: face.boundingBox, imageSize: size) }
        }
        guard !polys.isEmpty, let ctx = Self.rgbaContext(Int(size.width), Int(size.height)) else { return 0 }
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(origin: .zero, size: size))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        for p in polys { ctx.addLines(between: p); ctx.closePath(); ctx.fillPath() }
        guard let cg = ctx.makeImage() else { return 0 }
        // No colour management: pixel values stay exactly 0 or 1.
        let mask = CIImage(cgImage: cg, options: [.colorSpace: NSNull()])
        let before = mean(mask)
        let after = mean(recipe.applyingWarpsOnly(to: mask, faces: [face]))
        return before > 0 ? after / before - 1 : 0
    }

    private func mean(_ image: CIImage) -> Double {
        let avg = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        var px = [Float](repeating: 0, count: 4)
        context.render(avg, toBitmap: &px, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBAf, colorSpace: nil)
        return Double(px[0])
    }

    // MARK: - Landmark motion

    /// Where the recipe's warps move each landmark, in image pixels (top-left origin).
    ///
    /// A "coordinate image" (R = x/W, G = y/H) is warped; the result tells, for every output pixel,
    /// which source position it was sampled from. Each landmark's new position is the output pixel
    /// whose source is the landmark, found by fixed-point iteration.
    public func movedLandmarks(recipe: BeautyRecipe, faces: [Face], imageSize: CGSize) -> [[LandmarkRegion: [CGPoint]]] {
        let size = Self.scaled(imageSize, longSide: 256)
        let w = Int(size.width), h = Int(size.height)
        let extent = CGRect(origin: .zero, size: size)
        func gradient(_ end: CIVector, _ color: CIColor) -> CIImage? {
            CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": end,
                "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 1), "inputColor1": color,
            ])?.outputImage?.cropped(to: extent)
        }
        guard let gx = gradient(CIVector(x: size.width, y: 0), CIColor(red: 1, green: 0, blue: 0, alpha: 1)),
              let gy = gradient(CIVector(x: 0, y: size.height), CIColor(red: 0, green: 1, blue: 0, alpha: 1))
        else { return faces.map { _ in [:] } }
        let coord = gx.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: gy])
        let warped = recipe.applyingWarpsOnly(to: coord, faces: faces)

        var buf = [Float](repeating: 0, count: w * h * 4)
        context.render(warped, toBitmap: &buf, rowBytes: w * 16, bounds: extent, format: .RGBAf, colorSpace: nil)

        /// Source position (in `size` pixels, Core Image coordinates) that output point `p` samples.
        func source(at p: CGPoint) -> CGPoint {
            // Buffer row 0 is the top of the image; pixel centres sit at +0.5.
            let fx = min(max(p.x - 0.5, 0), CGFloat(w - 1))
            let fy = min(max((CGFloat(h) - p.y) - 0.5, 0), CGFloat(h - 1))
            let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
            let tx = Float(fx - CGFloat(x0)), ty = Float(fy - CGFloat(y0))
            func v(_ x: Int, _ y: Int, _ c: Int) -> Float { buf[(y * w + x) * 4 + c] }
            func lerp(_ c: Int) -> Float {
                let a = v(x0, y0, c) * (1 - tx) + v(x1, y0, c) * tx
                let b = v(x0, y1, c) * (1 - tx) + v(x1, y1, c) * tx
                return a * (1 - ty) + b * ty
            }
            return CGPoint(x: CGFloat(lerp(0)) * size.width, y: CGFloat(lerp(1)) * size.height)
        }

        return faces.map { face in
            var out: [LandmarkRegion: [CGPoint]] = [:]
            for (region, pts) in face.regions {
                out[region] = pts.map { lm in
                    let target = FaceGeometry.ciPoint(fromLandmark: lm, in: face.boundingBox, imageSize: size)
                    var q = target
                    for _ in 0..<30 {
                        let s = source(at: q)
                        q = CGPoint(x: q.x + target.x - s.x, y: q.y + target.y - s.y)
                    }
                    let img = FaceGeometry.imagePoint(fromCIPoint: q, imageSize: size)
                    return CGPoint(x: img.x * imageSize.width / size.width, y: img.y * imageSize.height / size.height)
                }
            }
            return out
        }
    }

    // MARK: - Helpers

    private static func rgbaContext(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func scaled(_ size: CGSize, longSide: CGFloat) -> CGSize {
        let k = min(1, longSide / max(size.width, size.height))
        return CGSize(width: max(1, (size.width * k).rounded()), height: max(1, (size.height * k).rounded()))
    }
}
