import XCTest
import CoreGraphics
@testable import MoriKit

final class FaceGeometryTests: XCTestCase {
    let size = CGSize(width: 1234, height: 987)
    let eps = 1e-6

    func testRectRoundTripNormalizedPixelCI() {
        let n = CGRect(x: 0.21, y: 0.33, width: 0.4, height: 0.25)
        let px = FaceGeometry.imageRect(fromNormalized: n, imageSize: size)
        let backFromPixel = FaceGeometry.normalizedRect(fromImageRect: px, imageSize: size)
        assertEqual(backFromPixel, n)

        let ci = FaceGeometry.ciRect(fromNormalized: n, imageSize: size)
        let backFromCI = FaceGeometry.normalizedRect(fromCIRect: ci, imageSize: size)
        assertEqual(backFromCI, n)

        // pixel (top-left) -> CI (bottom-left) agree with each other.
        XCTAssertEqual(ci.minY, size.height - px.maxY, accuracy: eps)
    }

    func testLandmarkRoundTrip() {
        let box = CGRect(x: 0.2, y: 0.1, width: 0.5, height: 0.6)
        let lm = CGPoint(x: 0.37, y: 0.82)
        let px = FaceGeometry.imagePoint(fromLandmark: lm, in: box, imageSize: size)
        let ci = FaceGeometry.ciPoint(fromImagePoint: px, imageSize: size)
        XCTAssertEqual(ci, FaceGeometry.ciPoint(fromLandmark: lm, in: box, imageSize: size))
        let pxAgain = FaceGeometry.imagePoint(fromCIPoint: ci, imageSize: size)
        let back = FaceGeometry.landmark(fromImagePoint: pxAgain, in: box, imageSize: size)
        XCTAssertEqual(back.x, lm.x, accuracy: eps)
        XCTAssertEqual(back.y, lm.y, accuracy: eps)
    }

    func testBottomLeftBecomesTopLeft() {
        // Bottom-left corner of the normalized image is the bottom-left pixel, i.e. y == height.
        let p = FaceGeometry.imagePoint(fromLandmark: .zero, in: CGRect(x: 0, y: 0, width: 1, height: 1), imageSize: size)
        XCTAssertEqual(p, CGPoint(x: 0, y: size.height))
    }

    func testAspectFitDisplayRect() {
        let r = FaceGeometry.displayRect(forImageSize: CGSize(width: 200, height: 100), in: CGSize(width: 100, height: 100))
        XCTAssertEqual(r, CGRect(x: 0, y: 25, width: 100, height: 50))
        let p = FaceGeometry.displayPoint(fromImagePoint: CGPoint(x: 100, y: 50), imageSize: CGSize(width: 200, height: 100), displayRect: r)
        XCTAssertEqual(p.x, 50, accuracy: eps)
        XCTAssertEqual(p.y, 50, accuracy: eps)
        XCTAssertEqual(FaceGeometry.displayRect(forImageSize: .zero, in: CGSize(width: 10, height: 10)), .zero)
    }

    private func assertEqual(_ a: CGRect, _ b: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.minX, b.minX, accuracy: eps, file: file, line: line)
        XCTAssertEqual(a.minY, b.minY, accuracy: eps, file: file, line: line)
        XCTAssertEqual(a.width, b.width, accuracy: eps, file: file, line: line)
        XCTAssertEqual(a.height, b.height, accuracy: eps, file: file, line: line)
    }
}
