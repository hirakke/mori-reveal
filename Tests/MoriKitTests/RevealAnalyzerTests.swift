import XCTest
@testable import MoriKit

final class RevealAnalyzerTests: XCTestCase {
    let analyzer = RevealAnalyzer(renderer: MoriRenderer(useSoftwareRenderer: true))
    let size = CGSize(width: 512, height: 512)

    func testZeroRecipeChangesNothing() {
        let face = TestSupport.syntheticFace()
        let report = analyzer.analyze(recipe: .standard(), faces: [face], imageSize: size)
        XCTAssertEqual(report.faces.count, 1)
        XCTAssertEqual(report.faces[0].eyeAreaChange, 0, accuracy: 1e-9)
        XCTAssertEqual(report.faces[0].faceAreaChange, 0, accuracy: 1e-9)
        XCTAssertEqual(report.faces[0].id, face.id)
        XCTAssertEqual(report.faces[0].effectStrengths["eyeEnlarge"], 0)
        // Landmarks stay where they are.
        let moved = report.movedLandmarks[0][.leftEye] ?? []
        for (m, lm) in zip(moved, face.regions[.leftEye] ?? []) {
            let p = FaceGeometry.imagePoint(fromLandmark: lm, in: face.boundingBox, imageSize: size)
            XCTAssertEqual(m.x, p.x, accuracy: 1.5)
            XCTAssertEqual(m.y, p.y, accuracy: 1.5)
        }
    }

    func testEyeRecipeEnlargesEyes() {
        let face = TestSupport.syntheticFace()
        let recipe = BeautyRecipe.standard(eyeEnlarge: 1)
        let eyes = analyzer.areaChange(.eyes, face: face, imageSize: size, recipe: recipe)
        XCTAssertGreaterThan(eyes, 0.05)
        let report = analyzer.analyze(recipe: recipe, faces: [face], imageSize: size)
        XCTAssertGreaterThan(report.faces[0].eyeAreaChange, 0.05)
        XCTAssertEqual(report.faces[0].effectStrengths["eyeEnlarge"], 1)
        XCTAssertNotNil(report.mesh)
    }

    func testSlimRecipeShrinksFace() {
        let face = TestSupport.syntheticFace()
        let recipe = BeautyRecipe.standard(faceSlim: 1)
        let change = analyzer.areaChange(.faceContour, face: face, imageSize: size, recipe: recipe)
        XCTAssertLessThan(change, -0.01)
    }

    func testColorOnlyRecipeDoesNotMoveGeometry() {
        let face = TestSupport.syntheticFace()
        let recipe = BeautyRecipe.standard(skinSmooth: 1, blush: 1)
        XCTAssertEqual(analyzer.areaChange(.eyes, face: face, imageSize: size, recipe: recipe), 0, accuracy: 1e-9)
    }

    func testMovedLandmarksFollowTheWarp() {
        let face = TestSupport.syntheticFace()
        let recipe = BeautyRecipe.standard(eyeEnlarge: 1)
        let moved = analyzer.movedLandmarks(recipe: recipe, faces: [face], imageSize: size)
        let before = (face.regions[.leftEye] ?? []).map { FaceGeometry.imagePoint(fromLandmark: $0, in: face.boundingBox, imageSize: size) }
        let after = moved[0][.leftEye] ?? []
        XCTAssertEqual(before.count, after.count)
        func spread(_ pts: [CGPoint]) -> CGFloat { (pts.map(\.x).max() ?? 0) - (pts.map(\.x).min() ?? 0) }
        XCTAssertGreaterThan(spread(after), spread(before))
    }

    func testCustomWarpEffectIsMeasured() {
        struct Grow: FaceEffect {
            var stage: EffectStage { .warp }
            var id: String { "grow" }
            func apply(to image: CIImage, faces: [Face], strength: Double) -> CIImage {
                EyeEnlargeEffect(radiusFactor: 2, maxScale: 0.5).apply(to: image, faces: faces, strength: strength)
            }
        }
        let recipe = BeautyRecipe().appending(Grow(), strength: 1)
        let change = analyzer.areaChange(.eyes, face: TestSupport.syntheticFace(), imageSize: size, recipe: recipe)
        XCTAssertGreaterThan(change, 0.05)
    }
}
