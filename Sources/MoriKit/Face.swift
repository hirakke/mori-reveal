import CoreGraphics
import Foundation

/// A facial feature group reported by Vision (or estimated by `BoundingBoxFaceEstimator`).
public enum LandmarkRegion: String, CaseIterable, Codable, Hashable, Sendable {
    case faceContour, leftEye, rightEye, leftEyebrow, rightEyebrow
    case nose, noseCrest, outerLips, innerLips, medianLine

    /// Whether the polyline should be closed when drawn.
    public var isClosed: Bool {
        switch self {
        case .leftEye, .rightEye, .outerLips, .innerLips: return true
        default: return false
        }
    }
}

/// One detected face.
///
/// Coordinates follow Vision's conventions: `boundingBox` is normalized to the image with a
/// **bottom-left** origin, and every point in `regions` is normalized **relative to
/// `boundingBox`** (also bottom-left origin). Use `FaceGeometry` to convert to pixels.
///
/// JSON layout (compatible with files written by earlier versions of this project):
///
///     { "boundingBox": [x, y, w, h],
///       "regions": { "leftEye": [[x, y], ...], ... },
///       "isEstimated": false }
public struct Face: Identifiable, Codable, Sendable, Equatable {
    /// Identity of this face value. Not part of the JSON; a new one is generated on decode.
    public let id: UUID
    /// Vision-normalized bounding box (bottom-left origin).
    public var boundingBox: CGRect
    /// Points normalized relative to `boundingBox` (bottom-left origin).
    public var regions: [LandmarkRegion: [CGPoint]]
    /// True when `regions` were estimated from the bounding box instead of coming from
    /// Vision landmarks (for example in the iOS Simulator).
    public var isEstimated: Bool

    public init(id: UUID = UUID(),
                boundingBox: CGRect,
                regions: [LandmarkRegion: [CGPoint]],
                isEstimated: Bool = false) {
        self.id = id
        self.boundingBox = boundingBox
        self.regions = regions
        self.isEstimated = isEstimated
    }

    /// Two faces are equal when their geometry matches; `id` is ignored.
    public static func == (a: Face, b: Face) -> Bool {
        a.boundingBox == b.boundingBox && a.regions == b.regions && a.isEstimated == b.isEstimated
    }

    private enum CodingKeys: String, CodingKey { case boundingBox, regions, isEstimated }

    public init(from decoder: Decoder) throws {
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

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode([boundingBox.minX, boundingBox.minY, boundingBox.width, boundingBox.height],
                     forKey: .boundingBox)
        var raw: [String: [[Double]]] = [:]
        for (region, pts) in regions { raw[region.rawValue] = pts.map { [Double($0.x), Double($0.y)] } }
        try c.encode(raw, forKey: .regions)
        try c.encode(isEstimated, forKey: .isEstimated)
    }
}

extension Array where Element == Face {
    /// Decodes faces from a JSON file such as the ones written by `mori-landmarks`.
    public static func load(from url: URL) throws -> [Face] {
        try decode(from: Data(contentsOf: url))
    }

    /// Decodes faces from JSON data.
    public static func decode(from data: Data) throws -> [Face] {
        try JSONDecoder().decode([Face].self, from: data)
    }

    /// Encodes the faces as pretty-printed JSON with sorted keys.
    public func encode() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Writes the faces as JSON to `url`.
    public func write(to url: URL) throws {
        try encode().write(to: url)
    }
}
