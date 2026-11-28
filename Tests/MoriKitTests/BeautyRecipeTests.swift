import XCTest
import CoreImage
@testable import MoriKit

final class BeautyRecipeTests: XCTestCase {
    func testZeroStrengthRecipeLeavesImageUnchanged() {
        let image = TestSupport.syntheticImage()
        let faces = [TestSupport.syntheticFace(), TestSupport.syntheticFace(box: CGRect(x: 0.05, y: 0.55, width: 0.25, height: 0.3))]
        let recipe = BeautyRecipe.standard()
        XCTAssertTrue(recipe.isIdentity)
        let out = recipe.applying(to: image, faces: faces)
        XCTAssertEqual(TestSupport.maxDifference(TestSupport.rgba(image), TestSupport.rgba(out)), 0)
    }

    func testEffectsAtZeroStrengthLeaveImageUnchanged() {
        // Even bypassing the recipe's own guard, every built-in effect must be a no-op at zero strength.
        let image = TestSupport.syntheticImage()
        let faces = [TestSupport.syntheticFace()]
        let effects: [any FaceEffect] = [EyeEnlargeEffect(), FaceSlimEffect(), SkinSmoothEffect(), BlushEffect()]
        for e in effects {
            let out = e.apply(to: image, faces: faces, strength: 0)
            XCTAssertLessThanOrEqual(TestSupport.maxDifference(TestSupport.rgba(image), TestSupport.rgba(out)), 1, e.id)
        }
    }

    func testNonZeroRecipeChangesImage() {
        let image = TestSupport.syntheticImage()
        let faces = [TestSupport.syntheticFace()]
        let out = BeautyRecipe.gekimori.applying(to: image, faces: faces)
        XCTAssertEqual(out.extent, image.extent)
        XCTAssertGreaterThan(TestSupport.maxDifference(TestSupport.rgba(image), TestSupport.rgba(out)), 4)
    }

    func testStagesRunColorBeforeWarp() {
        struct Marker: FaceEffect {
            var id: String
            var stage: EffectStage
            let log: LogBox
            func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage { log.append(id); return image }
        }
        let log = LogBox()
        var recipe = BeautyRecipe()
        recipe.append(Marker(id: "w1", stage: .warp, log: log), strength: 1)
        recipe.append(Marker(id: "c1", stage: .color, log: log), strength: 1)
        recipe.append(Marker(id: "w2", stage: .warp, log: log), strength: 1)
        recipe.append(Marker(id: "c2", stage: .color, log: log), strength: 0.5)
        _ = recipe.applying(to: TestSupport.syntheticImage(), faces: [TestSupport.syntheticFace()])
        XCTAssertEqual(log.values, ["c1", "c2", "w1", "w2"])
        XCTAssertEqual(recipe.warpsOnly.entries.map(\.effect.id), ["w1", "w2"])
    }

    func testPresetsAndAccessors() {
        XCTAssertEqual(BeautyRecipe.gekimori.strength(of: "eyeEnlarge"), 0.7, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(BeautyRecipe.gekimori.strength(of: "eyeEnlarge"), 0.7)
        XCTAssertEqual(BeautyRecipe.natural.entries.map(\.effect.id), ["eyeEnlarge", "faceSlim", "skinSmooth", "blush"])
        let changed = BeautyRecipe.natural.settingStrength(0.9, of: "blush")
        XCTAssertEqual(changed.strength(of: "blush"), 0.9)
        XCTAssertEqual(BeautyRecipe.natural.strength(of: "nope"), 0)
    }

    func testOffsetExtentIsPreserved() {
        let image = TestSupport.syntheticImage().transformed(by: CGAffineTransform(translationX: 40, y: 25))
        let out = BeautyRecipe.mori.applying(to: image, faces: [TestSupport.syntheticFace()])
        XCTAssertEqual(out.extent, image.extent)
    }

    func testRendererProducesCGImageAndFillsPixelBuffer() throws {
        let renderer = MoriRenderer(useSoftwareRenderer: true)
        let image = TestSupport.syntheticImage(width: 200, height: 120)
        let cg = try XCTUnwrap(renderer.render(image, recipe: .mori, faces: [TestSupport.syntheticFace()]))
        XCTAssertEqual(cg.width, 200)
        XCTAssertEqual(cg.height, 120)

        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 100, 60, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferCGImageCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        let pb = try XCTUnwrap(buffer)
        renderer.render(image, recipe: .mori, faces: [TestSupport.syntheticFace()], to: pb)
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(pb)).assumingMemoryBound(to: UInt8.self)
        XCTAssertGreaterThan(Int(base[3]), 200, "alpha channel written")
    }
}

final class LogBox: @unchecked Sendable {
    private var items: [String] = []
    func append(_ s: String) { items.append(s) }
    var values: [String] { items }
}
