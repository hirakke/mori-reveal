import CoreGraphics
import Foundation

/// Reduces landmark jitter across video frames with an exponential moving average.
///
/// Each incoming face is matched to a face from the previous frame by bounding-box IoU.
/// A matched face keeps the previous face's `id` and moves a fraction `alpha` of the way
/// toward the new measurement; unmatched faces start fresh.
public struct LandmarkSmoother: Sendable {
    /// Weight of the new measurement, 0...1. Higher follows faster, lower is steadier.
    public var alpha: Double
    /// Minimum bounding-box IoU for two faces in consecutive frames to count as the same face.
    public var minimumIoU: Double

    private var previous: [Face] = []

    public init(alpha: Double = 0.5, minimumIoU: Double = 0.3) {
        self.alpha = alpha
        self.minimumIoU = minimumIoU
    }

    /// Smooths one frame's faces and remembers the result for the next frame.
    public mutating func smooth(_ faces: [Face]) -> [Face] {
        let a = min(max(alpha, 0), 1)
        var available = Array(previous.indices)
        var result: [Face] = []
        for face in faces {
            var best: (index: Int, iou: Double)?
            for i in available {
                let v = Self.iou(previous[i].boundingBox, face.boundingBox)
                if v >= minimumIoU, v > (best?.iou ?? -1) { best = (i, v) }
            }
            if let best {
                available.removeAll { $0 == best.index }
                result.append(Self.blend(previous[best.index], toward: face, alpha: a))
            } else {
                result.append(face)
            }
        }
        previous = result
        return result
    }

    /// Forgets all tracked faces.
    public mutating func reset() {
        previous = []
    }

    /// Intersection over union of two rects.
    public static func iou(_ a: CGRect, _ b: CGRect) -> Double {
        let inter = a.intersection(b)
        guard !inter.isNull, inter.width > 0, inter.height > 0 else { return 0 }
        let i = Double(inter.width * inter.height)
        let u = Double(a.width * a.height + b.width * b.height) - i
        return u > 0 ? i / u : 0
    }

    private static func blend(_ old: Face, toward new: Face, alpha: Double) -> Face {
        func mix(_ p: CGFloat, _ q: CGFloat) -> CGFloat { p + (q - p) * CGFloat(alpha) }
        let box = CGRect(x: mix(old.boundingBox.minX, new.boundingBox.minX),
                         y: mix(old.boundingBox.minY, new.boundingBox.minY),
                         width: mix(old.boundingBox.width, new.boundingBox.width),
                         height: mix(old.boundingBox.height, new.boundingBox.height))
        var regions: [LandmarkRegion: [CGPoint]] = [:]
        for (region, pts) in new.regions {
            if let oldPts = old.regions[region], oldPts.count == pts.count {
                regions[region] = zip(oldPts, pts).map { CGPoint(x: mix($0.x, $1.x), y: mix($0.y, $1.y)) }
            } else {
                regions[region] = pts
            }
        }
        return Face(id: old.id, boundingBox: box, regions: regions, isEstimated: new.isEstimated)
    }
}
