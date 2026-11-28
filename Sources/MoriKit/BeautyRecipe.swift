import CoreGraphics
import CoreImage

/// An ordered list of effects, each with a strength in 0...1.
///
/// `applying(to:faces:)` runs every `.color` effect first (in list order) and then every
/// `.warp` effect (in list order), so landmarks always match the pixels colour effects see.
/// Append your own `FaceEffect` to extend a recipe.
public struct BeautyRecipe: Sendable {

    /// One effect together with its strength.
    public struct Entry: Sendable {
        public var effect: any FaceEffect
        /// 0...1. Values outside the range are clamped when applied.
        public var strength: Double

        public init(effect: any FaceEffect, strength: Double) {
            self.effect = effect
            self.strength = strength
        }
    }

    public var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    /// The four built-in effects with the given strengths, in the order eye, slim, skin, blush.
    public static func standard(eyeEnlarge: Double = 0, faceSlim: Double = 0,
                                skinSmooth: Double = 0, blush: Double = 0) -> BeautyRecipe {
        BeautyRecipe(entries: [
            Entry(effect: EyeEnlargeEffect(), strength: eyeEnlarge),
            Entry(effect: FaceSlimEffect(), strength: faceSlim),
            Entry(effect: SkinSmoothEffect(), strength: skinSmooth),
            Entry(effect: BlushEffect(), strength: blush),
        ])
    }

    // MARK: Presets

    /// Subtle: barely noticeable touch-ups.
    public static let natural = standard(eyeEnlarge: 0.25, faceSlim: 0.20, skinSmooth: 0.30, blush: 0.20)
    /// The classic purikura look.
    public static let mori = standard(eyeEnlarge: 0.50, faceSlim: 0.50, skinSmooth: 0.55, blush: 0.50)
    /// Everything pushed to the limit (eyes capped at 0.7 to stay on the right side of uncanny).
    public static let gekimori = standard(eyeEnlarge: 0.70, faceSlim: 1.0, skinSmooth: 1.0, blush: 0.80)

    // MARK: Editing

    /// Appends an effect.
    public mutating func append(_ effect: any FaceEffect, strength: Double) {
        entries.append(Entry(effect: effect, strength: strength))
    }

    /// A copy with an effect appended.
    public func appending(_ effect: any FaceEffect, strength: Double) -> BeautyRecipe {
        var copy = self
        copy.append(effect, strength: strength)
        return copy
    }

    /// Strength of the first entry whose effect has `id`, or 0 if there is none.
    public func strength(of id: String) -> Double {
        entries.first { $0.effect.id == id }?.strength ?? 0
    }

    /// Sets the strength of every entry whose effect has `id`. Does nothing if there is none.
    public mutating func setStrength(_ strength: Double, of id: String) {
        for i in entries.indices where entries[i].effect.id == id { entries[i].strength = strength }
    }

    /// A copy with the strength of `id` changed.
    public func settingStrength(_ strength: Double, of id: String) -> BeautyRecipe {
        var copy = self
        copy.setStrength(strength, of: id)
        return copy
    }

    /// True when no entry would change the image.
    public var isIdentity: Bool {
        entries.allSatisfy { $0.strength <= 0 }
    }

    /// The recipe reduced to its `.warp` effects.
    public var warpsOnly: BeautyRecipe {
        BeautyRecipe(entries: entries.filter { $0.effect.stage == .warp })
    }

    // MARK: Applying

    /// Applies the whole recipe. `faces` are in Vision-normalized coordinates of `image`.
    public func applying(to image: CIImage, faces: [Face]) -> CIImage {
        guard !isIdentity, !faces.isEmpty else { return image }
        var out = image
        for stage in [EffectStage.color, .warp] {
            for e in entries where e.effect.stage == stage && e.strength > 0 {
                out = e.effect.apply(to: out, faces: faces, strength: min(e.strength, 1))
            }
        }
        return out
    }

    /// Applies only the warp effects. Used to push any image (grid, masks, coordinate maps)
    /// through exactly the same distortion as the photo. The output has the same extent as `image`.
    public func applyingWarpsOnly(to image: CIImage, faces: [Face]) -> CIImage {
        warpsOnly.applying(to: image, faces: faces)
    }
}
