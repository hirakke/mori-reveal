import XCTest
@testable import MoriKit

final class FaceJSONTests: XCTestCase {
    /// Written the way earlier versions of the project's tool produced it (including unknown region names).
    let legacyJSON = """
    [
      {
        "boundingBox" : [0.25, 0.5, 0.125, 0.25],
        "isEstimated" : false,
        "regions" : {
          "leftEye" : [[0.5, 0.5], [0.75, 0.5], [0.5, 0.25]],
          "faceContour" : [[0.0, 0.5], [0.5, 0.0], [1.0, 0.5]],
          "somethingNew" : [[0.1, 0.1]]
        }
      },
      { "boundingBox": [0, 0, 1, 1], "regions": {} }
    ]
    """

    func testDecodesLegacyFormat() throws {
        let faces = try [Face].decode(from: Data(legacyJSON.utf8))
        XCTAssertEqual(faces.count, 2)
        XCTAssertEqual(faces[0].boundingBox, CGRect(x: 0.25, y: 0.5, width: 0.125, height: 0.25))
        XCTAssertEqual(faces[0].regions[.leftEye]?.count, 3)
        XCTAssertEqual(faces[0].regions[.leftEye]?[1], CGPoint(x: 0.75, y: 0.5))
        XCTAssertNil(faces[0].regions[.rightEye])
        XCTAssertEqual(faces[0].regions.count, 2, "unknown regions are ignored")
        XCTAssertFalse(faces[0].isEstimated)
        XCTAssertFalse(faces[1].isEstimated, "isEstimated defaults to false")
    }

    func testRoundTrip() throws {
        let original = [TestSupport.syntheticFace(), TestSupport.syntheticFace(box: CGRect(x: 0, y: 0, width: 0.2, height: 0.3))]
        let data = try original.encode()
        let decoded = try [Face].decode(from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertTrue(decoded[0].isEstimated)
    }

    func testEncodedLayoutMatchesOldTool() throws {
        let data = try [TestSupport.syntheticFace()].encode()
        let object = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        let face = try XCTUnwrap(object?.first)
        XCTAssertEqual((face["boundingBox"] as? [Double])?.count, 4)
        XCTAssertNotNil(face["isEstimated"] as? Bool)
        let regions = try XCTUnwrap(face["regions"] as? [String: [[Double]]])
        XCTAssertEqual(regions["leftEye"]?.first?.count, 2)
    }

    func testFileLoad() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mori-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let faces = [TestSupport.syntheticFace()]
        try faces.write(to: url)
        XCTAssertEqual(try [Face].load(from: url), faces)
    }

    func testRejectsBadBoundingBox() {
        XCTAssertThrowsError(try [Face].decode(from: Data(#"[{"boundingBox":[1,2],"regions":{}}]"#.utf8)))
    }
}
