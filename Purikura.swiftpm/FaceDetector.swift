import UIKit
import Vision
import CoreML

enum FaceDetector {
    /// The Simulator cannot create a GPU inference context for Vision's ML requests
    /// ("Could not create inference context", code 9), so fall back to the CPU there.
    /// Caveat (verified 2026-11-17 on iOS 18.5 and 27.0 Simulators): with the CPU
    /// fallback, face bounding boxes are correct but landmark points come out shrunk
    /// toward the face centre. Landmarks are only trustworthy on a real device.
    static func preferCPUOnSimulator(_ request: VNRequest) {
        #if targetEnvironment(simulator)
        request.usesCPUOnly = true
        #endif
    }

    /// Detects faces and landmarks. Points are returned in Vision's normalized coordinates.
    static func detect(in image: UIImage) async throws -> [DetectedFace] {
        guard let cgImage = image.cgImage else { return [] }
        let orientation = FaceGeometry.cgOrientation(from: image.imageOrientation)
        return try await Task.detached(priority: .userInitiated) {
            let request = VNDetectFaceLandmarksRequest()
            Self.preferCPUOnSimulator(request)
            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
            try handler.perform([request])
            return (request.results ?? []).map { obs in
                var regions: [LandmarkRegion: [CGPoint]] = [:]
                if let l = obs.landmarks {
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
                }
                #if targetEnvironment(simulator)
                // Landmark points are unreliable here; keep only the (correct) bounding box.
                return FaceEstimator.estimatedFace(boundingBox: obs.boundingBox)
                #else
                return DetectedFace(boundingBox: obs.boundingBox, regions: regions)
                #endif
            }
        }.value
    }
}
