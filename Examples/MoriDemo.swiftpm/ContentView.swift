import MoriKit
import MoriKitUI
import PhotosUI
import SwiftUI
import UIKit

/// The four slider values. `recipe` turns them into a MoriKit recipe; presets read their
/// strengths back out of MoriKit's presets.
struct Sliders: Equatable {
    var eye = 0.0
    var slim = 0.0
    var skin = 0.0
    var blush = 0.0

    init() {}

    init(_ recipe: BeautyRecipe) {
        eye = recipe.strength(of: "eyeEnlarge")
        slim = recipe.strength(of: "faceSlim")
        skin = recipe.strength(of: "skinSmooth")
        blush = recipe.strength(of: "blush")
    }

    var recipe: BeautyRecipe {
        .standard(eyeEnlarge: eye, faceSlim: slim, skinSmooth: skin, blush: blush)
    }
}

struct ContentView: View {
    @State private var image: CGImage?
    @State private var faces: [Face] = []
    @State private var isDetecting = false
    @State private var showLandmarks = true
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showBooth = false
    @State private var detectionTask: Task<Void, Never>?
    @State private var sliders = Sliders()
    @State private var showOriginal = false
    @State private var model = BeautyModel()
    @State private var reveal = RevealModel()
    @State private var mode = Mode.edit

    private let detector = VisionFaceDetector()

    enum Mode: CaseIterable { case edit, reveal
        var title: String { self == .edit ? L.modeEdit : L.modeReveal }
    }

    private var recipe: BeautyRecipe { sliders.recipe }
    private var imageSize: CGSize { CGSize(width: image?.width ?? 0, height: image?.height ?? 0) }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L.modePickerLabel, selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal).padding(.vertical, 8)
            if mode == .reveal, let image {
                RevealView(original: image, edited: model.output, faces: faces, recipe: recipe, model: reveal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
            } else {
                photoArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
            }
            toolbar
        }
        .onAppear {
            if image == nil, let sample = Self.loadSample() { setImage(sample.image, precomputed: sample.faces) }
        }
        .onChange(of: sliders) { _, _ in refreshRender() }
        .onChange(of: mode) { _, _ in refreshRender() }
        .onChange(of: faces) { _, _ in refreshRender() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let img = await Self.loadImage(from: item) { setImage(img) }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { if let cg = $0.cgImage { setImage(cg) } }.ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showBooth) {
            BoothView(recipe: recipe) { cg, faces in
                showBooth = false
                setImage(cg, precomputed: faces)
            }
        }
    }

    private var photoArea: some View {
        ZStack {
            if let image {
                ZStack {
                    Image(decorative: showOriginal ? image : (model.output ?? image), scale: 1)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if showLandmarks && !faces.isEmpty {
                        LandmarkOverlay(faces: faces, imageSize: imageSize)
                    }
                }
                if faces.contains(where: \.isEstimated) {
                    Text(L.simulatorMode)
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.regularMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(8)
                }
                if isDetecting {
                    ProgressView(L.detecting)
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                } else if faces.isEmpty {
                    Text(L.noFace)
                        .font(.headline)
                        .padding(10)
                        .background(.regularMaterial, in: Capsule())
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "face.smiling").font(.system(size: 60))
                    Text(L.pickOrShoot)
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    private var toolbar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label(L.pickPhoto, systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        Label(L.shoot, systemImage: "camera")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                // The booth needs a real camera; in the Simulator the button is simply absent.
                if CameraSession.isAvailable {
                    Button {
                        showBooth = true
                    } label: {
                        Label(L.booth, systemImage: "person.crop.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            presets
            slidersView
            Toggle(L.showLandmarks, isOn: $showLandmarks)
        }
        .padding()
        .background(.bar)
    }

    private var presets: some View {
        HStack(spacing: 8) {
            presetButton(L.presetNatural, .natural)
            presetButton(L.presetMori, .mori)
            presetButton(L.presetGekimori, .gekimori)
        }
    }

    private func presetButton(_ title: String, _ preset: BeautyRecipe) -> some View {
        Button { sliders = Sliders(preset) } label: { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.bordered)
    }

    private var slidersView: some View {
        VStack(spacing: 6) {
            slider(L.sliderEye, value: $sliders.eye)
            slider(L.sliderSlim, value: $sliders.slim)
            slider(L.sliderSkin, value: $sliders.skin)
            slider(L.sliderBlush, value: $sliders.blush)
            Text(L.holdOriginal)
                .font(.subheadline.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(showOriginal ? Color.accentColor : Color.accentColor.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(showOriginal ? Color.white : Color.accentColor)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in showOriginal = true }
                    .onEnded { _ in showOriginal = false })
                .accessibilityLabel(L.originalA11y)
                .accessibilityAddTraits(.isButton)
        }
    }

    private func slider(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title).frame(width: 56, alignment: .leading)
            Slider(value: value, in: 0...1)
        }
    }

    private func refreshRender() {
        model.update(source: image, faces: faces, recipe: recipe)
        reveal.update(imageSize: mode == .reveal && image != nil ? imageSize : nil, faces: faces, recipe: recipe)
    }

    /// Shows `img`. With `precomputed` faces Vision is skipped (bundled sample, booth photos).
    private func setImage(_ img: CGImage, precomputed: [Face]? = nil) {
        image = img
        detectionTask?.cancel()
        if let precomputed {
            faces = precomputed
            isDetecting = false
            refreshRender()
            return
        }
        faces = []
        isDetecting = true
        refreshRender()
        let detector = detector
        detectionTask = Task {
            var result: [Face] = []
            do { result = try await detector.detectFaces(in: MoriInput.upright(from: img)) }
            catch { print("Face detection error:", error) }
            guard !Task.isCancelled else { return }
            faces = result
            isDetecting = false
        }
    }

    /// Loads, orients and downscales (max 2048px) a picked photo.
    private static func loadImage(from item: PhotosPickerItem) async -> CGImage? {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return nil }
        return image.normalized().cgImage
    }

    /// Bundled demo photo. If a precomputed landmarks JSON ships with it, Vision is skipped.
    private static func loadSample() -> (image: CGImage, faces: [Face]?)? {
        func url(_ name: String, _ ext: String) -> URL? {
            Bundle.main.url(forResource: name, withExtension: ext)
        }
        guard let imageURL = url("sample_face", "jpg"),
              let data = try? Data(contentsOf: imageURL),
              let img = UIImage(data: data)?.normalized().cgImage else { return nil }
        let faces = url("sample_face_landmarks", "json").flatMap { try? [Face].load(from: $0) }
        return (img, faces)
    }
}
