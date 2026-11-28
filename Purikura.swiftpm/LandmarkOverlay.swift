import SwiftUI

struct LandmarkOverlay: View {
    let faces: [DetectedFace]
    let imageSize: CGSize

    var body: some View {
        Canvas { context, size in
            let display = FaceGeometry.displayRect(forImageSize: imageSize, in: size)
            func toView(_ p: CGPoint) -> CGPoint {
                FaceGeometry.displayPoint(fromImagePoint: p, imageSize: imageSize, displayRect: display)
            }
            for face in faces {
                let box = FaceGeometry.imageRect(fromNormalized: face.boundingBox, imageSize: imageSize)
                let boxView = FaceGeometry.displayRect(fromImageRect: box, imageSize: imageSize, displayRect: display)
                context.stroke(Path(roundedRect: boxView, cornerRadius: 4),
                               with: .color(.yellow), lineWidth: 2)

                for (region, pts) in face.regions where !pts.isEmpty {
                    let viewPts = pts.map {
                        toView(FaceGeometry.imagePoint(fromLandmark: $0, in: face.boundingBox, imageSize: imageSize))
                    }
                    var path = Path()
                    path.addLines(viewPts)
                    if region.isClosed { path.closeSubpath() }
                    context.stroke(path, with: .color(.pink), lineWidth: 1.5)
                    for p in viewPts {
                        context.fill(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4)),
                                     with: .color(.white))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
