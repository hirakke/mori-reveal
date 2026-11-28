import MoriKit
import SwiftUI

/// Draws face bounding boxes and landmark polylines over an aspect-fit image.
///
/// Give it the same container as the image view (it fills its parent) and the image's pixel size.
public struct LandmarkOverlay: View {
    public var faces: [Face]
    public var imageSize: CGSize

    public init(faces: [Face], imageSize: CGSize) {
        self.faces = faces
        self.imageSize = imageSize
    }

    public var body: some View {
        Canvas { context, size in
            let display = FaceGeometry.displayRect(forImageSize: imageSize, in: size)
            func toView(_ p: CGPoint) -> CGPoint {
                FaceGeometry.displayPoint(fromImagePoint: p, imageSize: imageSize, displayRect: display)
            }
            for face in faces {
                let box = FaceGeometry.imageRect(fromNormalized: face.boundingBox, imageSize: imageSize)
                let boxView = FaceGeometry.displayRect(fromImageRect: box, imageSize: imageSize, displayRect: display)
                let r = Self.dotRadius(faceWidth: boxView.width)
                context.stroke(Path(roundedRect: boxView, cornerRadius: 4),
                               with: .color(.yellow), lineWidth: max(1, r))

                for (region, pts) in face.regions where !pts.isEmpty {
                    let viewPts = pts.map {
                        toView(FaceGeometry.imagePoint(fromLandmark: $0, in: face.boundingBox, imageSize: imageSize))
                    }
                    var path = Path()
                    path.addLines(viewPts)
                    if region.isClosed { path.closeSubpath() }
                    context.stroke(path, with: .color(.pink), lineWidth: r / 2)
                    for p in viewPts {
                        context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                                     with: .color(.white))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// Dot radius in points: about 1.2% of the displayed face width, clamped to 1...3.
    static func dotRadius(faceWidth: CGFloat) -> CGFloat { min(max(faceWidth * 0.012, 1), 3) }
}

/// Original landmarks (white, faint) and where an edit moved them (pink).
/// `moved` comes from `RevealReport.movedLandmarks`.
public struct MovedLandmarkOverlay: View {
    public var faces: [Face]
    public var moved: [[LandmarkRegion: [CGPoint]]]
    public var imageSize: CGSize

    public init(faces: [Face], moved: [[LandmarkRegion: [CGPoint]]], imageSize: CGSize) {
        self.faces = faces
        self.moved = moved
        self.imageSize = imageSize
    }

    public var body: some View {
        Canvas { ctx, size in
            let display = FaceGeometry.displayRect(forImageSize: imageSize, in: size)
            func toView(_ p: CGPoint) -> CGPoint {
                FaceGeometry.displayPoint(fromImagePoint: p, imageSize: imageSize, displayRect: display)
            }
            func draw(_ pts: [CGPoint], closed: Bool, color: Color, radius: CGFloat) {
                let v = pts.map(toView)
                var path = Path(); path.addLines(v)
                if closed { path.closeSubpath() }
                ctx.stroke(path, with: .color(color), lineWidth: radius / 2)
                for p in v {
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)),
                             with: .color(color))
                }
            }
            for (i, face) in faces.enumerated() where i < moved.count {
                let box = FaceGeometry.imageRect(fromNormalized: face.boundingBox, imageSize: imageSize)
                let faceWidth = FaceGeometry.displayRect(fromImageRect: box, imageSize: imageSize, displayRect: display).width
                let r = LandmarkOverlay.dotRadius(faceWidth: faceWidth)
                for (region, pts) in face.regions where !pts.isEmpty {
                    let orig = pts.map { FaceGeometry.imagePoint(fromLandmark: $0, in: face.boundingBox, imageSize: imageSize) }
                    draw(orig, closed: region.isClosed, color: .white.opacity(0.4), radius: r * 0.75)
                    if let m = moved[i][region] { draw(m, closed: region.isClosed, color: .pink, radius: r) }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
