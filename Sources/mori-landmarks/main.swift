// Precomputes Vision face landmarks on macOS (where Vision landmarks are correct) so an app
// can ship them as JSON and skip Vision in the iOS Simulator.
//
// Usage: swift run mori-landmarks <image> <out.json>
//
// Output: a JSON array of faces in MoriKit's `Face` format:
//   { "boundingBox": [x, y, w, h],                  // Vision-normalized, bottom-left origin
//     "regions": { "leftEye": [[x, y], ...], ... }, // normalized relative to boundingBox
//     "isEstimated": false }
// The image's EXIF orientation is applied first, so the results are in the upright image's space.
// Normalized coordinates are resolution independent.
import Foundation
import ImageIO
import MoriKit

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write(Data("usage: mori-landmarks <image> <out.json>\n".utf8))
    exit(2)
}
let inURL = URL(fileURLWithPath: args[1])
let outURL = URL(fileURLWithPath: args[2])

guard let source = CGImageSourceCreateWithURL(inURL as CFURL, nil),
      let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    FileHandle.standardError.write(Data("cannot read image\n".utf8)); exit(1)
}
let orientation = MoriInput.orientation(of: source)
let image = MoriInput.upright(from: cg, orientation: orientation)

do {
    let faces = try await VisionFaceDetector(simulatorFallback: .none).detectFaces(in: image)
    try faces.write(to: outURL)
    print("orientation=\(orientation.rawValue) size=\(cg.width)x\(cg.height) faces=\(faces.count) -> \(outURL.path)")
} catch {
    FileHandle.standardError.write(Data("Vision failed: \(error)\n".utf8)); exit(1)
}
