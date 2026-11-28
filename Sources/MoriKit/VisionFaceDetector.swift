import CoreGraphics
import CoreImage
import Foundation
import Vision
#if targetEnvironment(simulator)
import CoreML
#endif

/// Detects faces and landmarks with Vision.
///
/// ### iOS Simulator
/// The Simulator cannot create a GPU inference context for Vision's landmark model
/// ("Could not create inference context"). Running on the CPU avoids the error, but then
/// face bounding boxes are correct while the landmark points come out shrunk toward the
/// face centre. So in the Simulator the default `simulatorFallback` keeps only the bounding
/// boxes and fills the regions with `BoundingBoxFaceEstimator` (`isEstimated == true`).
/// On devices and on macOS the real Vision landmarks are returned.
public struct VisionFaceDetector: FaceDetecting {

    /// What to do when running in the iOS Simulator.
    public enum SimulatorFallback: Sendable {
        /// Run on the CPU, keep Vision's bounding boxes and estimate the landmarks from them.
        case estimateFromBoundingBox
        /// Run Vision unmodified. In the Simulator this typically throws an inference error.
        case none
    }

    /// Behaviour inside the iOS Simulator. Ignored on devices and macOS.
    public var simulatorFallback: SimulatorFallback

    public init(simulatorFallback: SimulatorFallback = .estimateFromBoundingBox) {
        self.simulatorFallback = simulatorFallback
    }

    public func detectFaces(in image: CIImage) async throws -> [Face] {
        let fallback = simulatorFallback
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try Self.detect(image, fallback: fallback) })
            }
        }
    }

    private static func detect(_ image: CIImage, fallback: SimulatorFallback) throws -> [Face] {
        let request = VNDetectFaceLandmarksRequest()
        #if targetEnvironment(simulator)
        let estimate = fallback == .estimateFromBoundingBox
        if estimate { preferCPU(request) }
        #endif
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        try handler.perform([request])
        return (request.results ?? []).map { obs in
            #if targetEnvironment(simulator)
            if estimate { return BoundingBoxFaceEstimator.estimatedFace(boundingBox: obs.boundingBox) }
            #endif
            return Face(boundingBox: obs.boundingBox, regions: regions(of: obs))
        }
    }

    #if targetEnvironment(simulator)
    private static func preferCPU(_ request: VNRequest) {
        if let cpu = MLComputeDevice.allComputeDevices.first(where: {
            if case .cpu = $0 { return true } else { return false }
        }) {
            request.setComputeDevice(cpu, for: .main)
        }
    }
    #endif

    private static func regions(of obs: VNFaceObservation) -> [LandmarkRegion: [CGPoint]] {
        var regions: [LandmarkRegion: [CGPoint]] = [:]
        guard let l = obs.landmarks else { return regions }
        func put(_ r: LandmarkRegion, _ v: VNFaceLandmarkRegion2D?) {
            if let v { regions[r] = v.normalizedPoints }
        }
        put(.faceContour, l.faceContour)
        put(.leftEye, l.leftEye)
        put(.rightEye, l.rightEye)
        put(.leftEyebrow, l.leftEyebrow)
        put(.rightEyebrow, l.rightEyebrow)
        put(.nose, l.nose)
        put(.noseCrest, l.noseCrest)
        put(.outerLips, l.outerLips)
        put(.innerLips, l.innerLips)
        put(.medianLine, l.medianLine)
        return regions
    }
}
