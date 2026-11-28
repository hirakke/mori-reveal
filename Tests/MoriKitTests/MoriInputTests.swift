import XCTest
import CoreImage
import ImageIO
@testable import MoriKit

final class MoriInputTests: XCTestCase {
    private func makeCGImage(width: Int, height: Int) throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(ctx.makeImage())
    }

    func testOrientationRightSwapsSizeAndZeroesOrigin() throws {
        let cg = try makeCGImage(width: 120, height: 80)
        let out = MoriInput.upright(from: cg, orientation: .right)
        XCTAssertEqual(out.extent.width, 80)
        XCTAssertEqual(out.extent.height, 120)
        XCTAssertEqual(out.extent.origin, .zero)
    }

    func testMirroredOrientationsFromPixelBuffer() throws {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 160, 90, kCVPixelFormatType_32BGRA, nil, &buffer)
        let pb = try XCTUnwrap(buffer)
        for o: CGImagePropertyOrientation in [.leftMirrored, .rightMirrored] {
            let out = MoriInput.upright(from: pb, orientation: o)
            XCTAssertEqual(out.extent, CGRect(x: 0, y: 0, width: 90, height: 160), "\(o)")
        }
        let up = MoriInput.upright(from: pb, orientation: .upMirrored)
        XCTAssertEqual(up.extent, CGRect(x: 0, y: 0, width: 160, height: 90))
    }

    func testDownscaleToMaxLongSide() throws {
        let cg = try makeCGImage(width: 400, height: 300)
        let out = MoriInput.upright(from: cg, orientation: .up, maxLongSide: 100)
        XCTAssertEqual(out.extent, CGRect(x: 0, y: 0, width: 100, height: 75))
        let small = MoriInput.upright(from: cg, orientation: .up, maxLongSide: 1000)
        XCTAssertEqual(small.extent.size, CGSize(width: 400, height: 300), "never upscales")
        let rotated = MoriInput.upright(from: cg, orientation: .left, maxLongSide: 150)
        XCTAssertEqual(rotated.extent, CGRect(x: 0, y: 0, width: 113, height: 150))
    }

    func testOffsetInputGetsZeroOrigin() {
        let image = TestSupport.syntheticImage().transformed(by: CGAffineTransform(translationX: 30, y: 10))
        XCTAssertEqual(MoriInput.upright(from: image).extent.origin, .zero)
    }

    func testReadsExifOrientationFromData() throws {
        let cg = try makeCGImage(width: 60, height: 40)
        let data = NSMutableData()
        let dest = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, [kCGImagePropertyOrientation: 6] as CFDictionary)   // .right
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        let out = try XCTUnwrap(MoriInput.upright(from: data as Data))
        XCTAssertEqual(out.extent, CGRect(x: 0, y: 0, width: 40, height: 60))
    }
}
