import CoreGraphics
import Foundation

/// Estimates landmark regions from a face bounding box using fixed ratios.
///
/// Used where Vision's landmark points are unreliable (the iOS Simulator). All points are
/// normalized relative to the bounding box (bottom-left origin), the same convention as
/// Vision landmark regions.
public enum BoundingBoxFaceEstimator {

    /// A face whose regions are estimated from `boundingBox`; `isEstimated` is true.
    public static func estimatedFace(boundingBox: CGRect) -> Face {
        Face(boundingBox: boundingBox, regions: regions(), isEstimated: true)
    }

    /// Estimated landmark regions, normalized relative to the bounding box.
    public static func regions() -> [LandmarkRegion: [CGPoint]] {
        var r: [LandmarkRegion: [CGPoint]] = [:]
        // Vision's "left" is the subject's left, which is on the image's right.
        r[.leftEye] = ellipse(cx: 0.70, cy: 0.60, rx: 0.12, ry: 0.040, count: 12)
        r[.rightEye] = ellipse(cx: 0.30, cy: 0.60, rx: 0.12, ry: 0.040, count: 12)
        r[.leftEyebrow] = arc(cx: 0.70, cy: 0.66, rx: 0.14, ry: 0.035, from: 0.15 * .pi, to: 0.85 * .pi, count: 6)
        r[.rightEyebrow] = arc(cx: 0.30, cy: 0.66, rx: 0.14, ry: 0.035, from: 0.15 * .pi, to: 0.85 * .pi, count: 6)
        // Jaw: ear (left of image) -> chin -> ear, 21 points, like Vision's ordering.
        r[.faceContour] = arc(cx: 0.5, cy: 0.62, rx: 0.48, ry: 0.62, from: .pi, to: 2 * .pi, count: 21)
        r[.nose] = arc(cx: 0.5, cy: 0.40, rx: 0.10, ry: 0.04, from: .pi, to: 2 * .pi, count: 7)
        r[.noseCrest] = (0..<6).map { CGPoint(x: 0.5, y: 0.62 - 0.22 * Double($0) / 5) }
        r[.outerLips] = ellipse(cx: 0.5, cy: 0.24, rx: 0.17, ry: 0.055, count: 14)
        r[.innerLips] = ellipse(cx: 0.5, cy: 0.24, rx: 0.11, ry: 0.014, count: 8)
        r[.medianLine] = (0..<10).map { CGPoint(x: 0.5, y: 0.75 - 0.72 * Double($0) / 9) }
        return r
    }

    private static func ellipse(cx: Double, cy: Double, rx: Double, ry: Double, count: Int) -> [CGPoint] {
        (0..<count).map { i in
            let t = 2 * Double.pi * Double(i) / Double(count)
            return CGPoint(x: cx + rx * cos(t), y: cy + ry * sin(t))
        }
    }

    private static func arc(cx: Double, cy: Double, rx: Double, ry: Double,
                            from: Double, to: Double, count: Int) -> [CGPoint] {
        (0..<count).map { i in
            let t = from + (to - from) * Double(i) / Double(count - 1)
            return CGPoint(x: cx + rx * cos(t), y: cy + ry * sin(t))
        }
    }
}
