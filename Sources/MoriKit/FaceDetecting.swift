import CoreGraphics
import CoreImage
import Foundation

/// Finds faces in an upright image (see `MoriInput`).
public protocol FaceDetecting: Sendable {
    /// Returns faces in Vision-normalized coordinates of `image`.
    func detectFaces(in image: CIImage) async throws -> [Face]
}

/// Returns a fixed list of faces regardless of the image. Useful for bundled demo photos
/// whose landmarks were computed ahead of time (see `mori-landmarks`) and for tests.
public struct PrecomputedFaceDetector: FaceDetecting {
    /// The faces returned by every call.
    public var faces: [Face]

    public init(faces: [Face]) {
        self.faces = faces
    }

    public func detectFaces(in image: CIImage) async throws -> [Face] { faces }
}
