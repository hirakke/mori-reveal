import XCTest
@testable import MoriKit

final class LandmarkSmootherTests: XCTestCase {
    private func face(x: CGFloat, y: CGFloat = 0.3, eyeX: CGFloat = 0.3) -> Face {
        Face(boundingBox: CGRect(x: x, y: y, width: 0.3, height: 0.3),
             regions: [.leftEye: [CGPoint(x: eyeX, y: 0.6)]])
    }

    func testConvergesTowardNewValue() {
        var s = LandmarkSmoother(alpha: 0.5)
        let first = s.smooth([face(x: 0.30, eyeX: 0.30)])
        XCTAssertEqual(first[0].boundingBox.minX, 0.30, accuracy: 1e-9, "first frame passes through")

        var last = first
        var previousError = Double.infinity
        for _ in 0..<6 {
            last = s.smooth([face(x: 0.34, eyeX: 0.50)])
            let error = abs(Double(last[0].boundingBox.minX) - 0.34)
            XCTAssertLessThan(error, previousError)
            previousError = error
        }
        XCTAssertEqual(last[0].boundingBox.minX, 0.34, accuracy: 0.002)
        XCTAssertEqual(last[0].regions[.leftEye]?[0].x ?? 0, 0.50, accuracy: 0.01)
        XCTAssertEqual(last[0].id, first[0].id, "identity is kept across frames")
    }

    func testFirstStepIsHalfwayForAlphaHalf() {
        var s = LandmarkSmoother(alpha: 0.5)
        _ = s.smooth([face(x: 0.30)])
        let out = s.smooth([face(x: 0.34)])
        XCTAssertEqual(out[0].boundingBox.minX, 0.32, accuracy: 1e-9)
    }

    func testKeepsFacesSeparate() {
        var s = LandmarkSmoother(alpha: 0.5)
        let a = face(x: 0.05, eyeX: 0.2), b = face(x: 0.65, eyeX: 0.8)
        let f0 = s.smooth([a, b])
        // Frame 2: order swapped, both moved slightly.
        let f1 = s.smooth([face(x: 0.67, eyeX: 0.8), face(x: 0.07, eyeX: 0.2)])
        XCTAssertEqual(f1[0].id, f0[1].id)
        XCTAssertEqual(f1[1].id, f0[0].id)
        XCTAssertEqual(f1[0].boundingBox.minX, 0.66, accuracy: 1e-9)
        XCTAssertEqual(f1[1].boundingBox.minX, 0.06, accuracy: 1e-9)
    }

    func testNewFaceStartsFreshAndResetForgets() {
        var s = LandmarkSmoother()
        let a = s.smooth([face(x: 0.05)])
        let out = s.smooth([face(x: 0.65)])           // no overlap: treated as a new face
        XCTAssertNotEqual(out[0].id, a[0].id)
        XCTAssertEqual(out[0].boundingBox.minX, 0.65, accuracy: 1e-9)
        s.reset()
        let again = s.smooth([face(x: 0.66)])
        XCTAssertEqual(again[0].boundingBox.minX, 0.66, accuracy: 1e-9)
    }

    func testIoU() {
        let r = CGRect(x: 0, y: 0, width: 1, height: 1)
        XCTAssertEqual(LandmarkSmoother.iou(r, r), 1, accuracy: 1e-9)
        XCTAssertEqual(LandmarkSmoother.iou(r, r.offsetBy(dx: 2, dy: 0)), 0)
        XCTAssertEqual(LandmarkSmoother.iou(r, r.offsetBy(dx: 0.5, dy: 0)), 1.0 / 3.0, accuracy: 1e-9)
    }
}
