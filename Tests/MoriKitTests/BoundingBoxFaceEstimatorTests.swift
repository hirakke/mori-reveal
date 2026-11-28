import XCTest
@testable import MoriKit

final class BoundingBoxFaceEstimatorTests: XCTestCase {
    func testAllPointsInsideTheFaceBox() {
        let regions = BoundingBoxFaceEstimator.regions()
        XCTAssertEqual(Set(regions.keys), Set(LandmarkRegion.allCases))
        for (region, pts) in regions {
            XCTAssertFalse(pts.isEmpty, "\(region)")
            for p in pts {
                XCTAssertTrue((0...1).contains(p.x) && (0...1).contains(p.y), "\(region): \(p)")
            }
        }
    }

    func testEstimatedFaceInImageSpaceStaysInsideBoxRect() {
        let box = CGRect(x: 0.2, y: 0.1, width: 0.5, height: 0.6)
        let face = BoundingBoxFaceEstimator.estimatedFace(boundingBox: box)
        XCTAssertTrue(face.isEstimated)
        let size = CGSize(width: 1000, height: 800)
        let px = FaceGeometry.imageRect(fromNormalized: box, imageSize: size).insetBy(dx: -1e-6, dy: -1e-6)
        for pts in face.regions.values {
            for p in pts {
                XCTAssertTrue(px.contains(FaceGeometry.imagePoint(fromLandmark: p, in: box, imageSize: size)))
            }
        }
    }

    func testPrecomputedDetectorReturnsGivenFaces() async throws {
        let faces = [TestSupport.syntheticFace()]
        let out = try await PrecomputedFaceDetector(faces: faces).detectFaces(in: TestSupport.syntheticImage())
        XCTAssertEqual(out, faces)
    }
}

final class VisionFaceDetectorTests: XCTestCase {
    func testRunsOnImageWithoutFaces() async throws {
        let faces = try await VisionFaceDetector().detectFaces(in: TestSupport.syntheticImage())
        XCTAssertTrue(faces.isEmpty)
    }
}
