import MoriKit
import SwiftUI

/// "Reveal" screen: a before/after wipe with the distortion mesh and moved landmarks on top,
/// plus one card of numbers per face.
///
/// Text follows the SwiftUI environment locale (English and Japanese are provided). Force a language with
/// `.environment(\.locale, Locale(identifier: "ja"))`.
///
/// The cards list every effect of `recipe` that has a non-zero strength. Eye and face-width cards
/// show the measured area change; other effects show their strength.
public struct RevealView: View {
    public var original: CGImage
    public var edited: CGImage?
    public var faces: [Face]
    public var recipe: BeautyRecipe
    public var model: RevealModel

    @State private var showMesh = true
    @State private var showMoved = true
    @Environment(\.locale) private var locale
    private var strings: MoriStrings { MoriStrings(locale: locale) }

    /// - Parameters:
    ///   - original: the unedited upright image.
    ///   - edited: the same image with `recipe` applied, or nil to show the original on both sides.
    ///   - model: supplies the analysis; call `model.update(...)` whenever inputs change.
    public init(original: CGImage, edited: CGImage?, faces: [Face], recipe: BeautyRecipe, model: RevealModel) {
        self.original = original
        self.edited = edited
        self.faces = faces
        self.recipe = recipe
        self.model = model
    }

    private var imageSize: CGSize { CGSize(width: original.width, height: original.height) }

    public var body: some View {
        VStack(spacing: 8) {
            wipe.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                Toggle(strings.mesh, isOn: $showMesh)
                Toggle(strings.landmarks, isOn: $showMoved)
            }
            .padding(.horizontal)
            cards
        }
        .padding(.top, 4)
    }

    private var wipe: some View {
        BeforeAfterView(imageSize: imageSize) {
            fitted(original)
        } after: {
            ZStack {
                fitted(edited ?? original)
                if showMesh, let mesh = model.report?.mesh { fitted(mesh) }
            }
        } overlay: {
            ZStack {
                if showMoved, let r = model.report {
                    MovedLandmarkOverlay(faces: faces, moved: r.movedLandmarks, imageSize: imageSize)
                }
                if model.isBusy {
                    ProgressView(strings.computing).padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func fitted(_ image: CGImage) -> some View {
        Image(decorative: image, scale: 1).resizable().scaledToFit()
    }

    // MARK: Cards

    /// Effects with a non-zero strength, one per id, in recipe order.
    private var activeEffectIDs: [String] {
        var seen = Set<String>()
        return recipe.entries.compactMap { e in
            guard e.strength > 0, seen.insert(e.effect.id).inserted else { return nil }
            return e.effect.id
        }
    }

    private var cards: some View {
        VStack(spacing: 6) {
            if recipe.isIdentity {
                Text(strings.moveSliders).font(.footnote).foregroundStyle(.secondary)
            } else if let r = model.report {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(r.faces.enumerated()), id: \.element.id) { i, f in card(i + 1, f) }
                    }.padding(.horizontal)
                }
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(explanations, id: \.self) { Text($0) }
                }
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
            }
        }
    }

    private func card(_ n: Int, _ f: FaceRevealMetrics) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(strings.face(n)).font(.caption.bold())
            ForEach(activeEffectIDs, id: \.self) { id in
                switch id {
                case "eyeEnlarge": row(strings.eyeSize, strings.signedPercent(f.eyeAreaChange))
                case "faceSlim": row(strings.faceWidth, strings.signedPercent(f.faceAreaChange))
                case "skinSmooth": row(strings.skinSmoothing, strings.percent(f.effectStrengths[id] ?? 0))
                case "blush": row(strings.blush, strings.percent(f.effectStrengths[id] ?? 0))
                default: row(id, strings.percent(f.effectStrengths[id] ?? 0))
                }
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).font(.caption); Spacer(minLength: 12); Text(v).font(.subheadline.bold().monospacedDigit()) }
            .frame(minWidth: 150)
    }

    private var explanations: [String] {
        activeEffectIDs.compactMap {
            switch $0 {
            case "eyeEnlarge": return strings.explainEye
            case "faceSlim": return strings.explainSlim
            case "skinSmooth": return strings.explainSkin
            case "blush": return strings.explainBlush
            default: return nil
            }
        }
    }
}
