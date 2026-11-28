import CoreGraphics
import Foundation

enum LandmarkRegion: String, CaseIterable, Codable, Hashable, Sendable {
    case faceContour, leftEye, rightEye, leftEyebrow, rightEyebrow
    case nose, noseCrest, outerLips, innerLips, medianLine

    /// Whether the polyline should be closed when drawn.
    var isClosed: Bool {
        switch self {
        case .leftEye, .rightEye, .outerLips, .innerLips: return true
        default: return false
        }
    }
}

struct DetectedFace: Identifiable, Codable, Sendable {
    let id: UUID
    /// Vision-normalized bounding box (bottom-left origin).
    let boundingBox: CGRect
    /// Points normalized relative to `boundingBox` (bottom-left origin).
    let regions: [LandmarkRegion: [CGPoint]]
    /// True when `regions` were estimated from the bounding box (Simulator fallback)
    /// instead of coming from Vision landmarks.
    var isEstimated: Bool

    init(boundingBox: CGRect, regions: [LandmarkRegion: [CGPoint]], isEstimated: Bool = false) {
        self.id = UUID()
        self.boundingBox = boundingBox
        self.regions = regions
        self.isEstimated = isEstimated
    }

    // JSON layout (see Tools/precompute_landmarks.swift):
    //   boundingBox: [x, y, w, h]; regions: { "leftEye": [[x, y], ...] }; isEstimated: Bool
    private enum CodingKeys: String, CodingKey { case boundingBox, regions, isEstimated }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let b = try c.decode([Double].self, forKey: .boundingBox)
        guard b.count == 4 else {
            throw DecodingError.dataCorruptedError(forKey: .boundingBox, in: c,
                                                   debugDescription: "expected [x, y, w, h]")
        }
        let raw = try c.decode([String: [[Double]]].self, forKey: .regions)
        var regions: [LandmarkRegion: [CGPoint]] = [:]
        for (name, pts) in raw {
            guard let region = LandmarkRegion(rawValue: name) else { continue }
            regions[region] = pts.compactMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        }
        self.init(boundingBox: CGRect(x: b[0], y: b[1], width: b[2], height: b[3]),
                  regions: regions,
                  isEstimated: try c.decodeIfPresent(Bool.self, forKey: .isEstimated) ?? false)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode([boundingBox.minX, boundingBox.minY, boundingBox.width, boundingBox.height],
                     forKey: .boundingBox)
        var raw: [String: [[Double]]] = [:]
        for (region, pts) in regions { raw[region.rawValue] = pts.map { [Double($0.x), Double($0.y)] } }
        try c.encode(raw, forKey: .regions)
        try c.encode(isEstimated, forKey: .isEstimated)
    }
}
