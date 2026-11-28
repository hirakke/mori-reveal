// Precomputes Vision face landmarks on macOS (where Vision landmarks are correct)
// so the app can ship them as JSON and skip Vision in the iOS Simulator.
//
// Usage: swift Tools/precompute_landmarks.swift <image> <out.json>
//
// Output: a JSON array of faces matching the app's `DetectedFace` Codable model:
//   { "boundingBox": [x, y, w, h],          // Vision-normalized, bottom-left origin
//     "regions": { "leftEye": [[x, y], ...], ... },   // normalized relative to boundingBox
//     "isEstimated": false }
// EXIF orientation is passed to Vision, so results are in the upright image's space,
// which is what the app uses after normalizing images to `.up`. Normalized coordinates
// are resolution independent, so the app's 2048px cap does not matter.
import Foundation
import Vision
import ImageIO

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write(Data("usage: swift precompute_landmarks.swift <image> <out.json>\n".utf8))
    exit(2)
}
let inURL = URL(fileURLWithPath: args[1])
let outURL = URL(fileURLWithPath: args[2])

guard let src = CGImageSourceCreateWithURL(inURL as CFURL, nil),
      let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
    FileHandle.standardError.write(Data("cannot read image\n".utf8)); exit(1)
}
var orientation = CGImagePropertyOrientation.up
if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
   let raw = props[kCGImagePropertyOrientation] as? UInt32,
   let o = CGImagePropertyOrientation(rawValue: raw) {
    orientation = o
}

let request = VNDetectFaceLandmarksRequest()
let handler = VNImageRequestHandler(cgImage: cg, orientation: orientation, options: [:])
do { try handler.perform([request]) } catch {
    FileHandle.standardError.write(Data("Vision failed: \(error)\n".utf8)); exit(1)
}

func pts(_ r: VNFaceLandmarkRegion2D?) -> [[Double]]? {
    r.map { $0.normalizedPoints.map { [Double($0.x), Double($0.y)] } }
}

var faces: [[String: Any]] = []
for obs in request.results ?? [] {
    var regions: [String: [[Double]]] = [:]
    if let l = obs.landmarks {
        let table: [(String, VNFaceLandmarkRegion2D?)] = [
            ("faceContour", l.faceContour), ("leftEye", l.leftEye), ("rightEye", l.rightEye),
            ("leftEyebrow", l.leftEyebrow), ("rightEyebrow", l.rightEyebrow),
            ("nose", l.nose), ("noseCrest", l.noseCrest),
            ("outerLips", l.outerLips), ("innerLips", l.innerLips), ("medianLine", l.medianLine),
        ]
        for (name, r) in table { if let p = pts(r) { regions[name] = p } }
    }
    let b = obs.boundingBox
    faces.append([
        "boundingBox": [Double(b.minX), Double(b.minY), Double(b.width), Double(b.height)],
        "regions": regions,
        "isEstimated": false,
    ])
}
let data = try JSONSerialization.data(withJSONObject: faces, options: [.prettyPrinted, .sortedKeys])
try data.write(to: outURL)
print("orientation=\(orientation.rawValue) size=\(cg.width)x\(cg.height) faces=\(faces.count) -> \(outURL.path)")
