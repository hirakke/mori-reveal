import SwiftUI
import PhotosUI

struct ContentView: View {
    @State private var image: UIImage?
    @State private var faces: [DetectedFace] = []
    @State private var isDetecting = false
    @State private var showLandmarks = true
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var detectionTask: Task<Void, Never>?
    @State private var settings = BeautySettings()
    @State private var showOriginal = false
    @State private var renderer = BeautyRenderer()
    @State private var reveal = RevealRenderer()
    @State private var mode = Mode.edit

    enum Mode: CaseIterable { case edit, reveal
        var title: String { self == .edit ? L.modeEdit : L.modeReveal }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L.modePickerLabel, selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal).padding(.vertical, 8)
            if mode == .reveal, let image {
                RevealView(image: image, edited: renderer.output, faces: faces,
                           settings: settings, reveal: reveal)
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
        .onChange(of: settings) { _, _ in refreshRender() }
        .onChange(of: mode) { _, _ in refreshRender() }
        .onChange(of: faces.count) { _, _ in refreshRender() }
        .onChange(of: image) { _, _ in refreshRender() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let img = await item.loadNormalizedImage() { setImage(img) }
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { setImage($0) }.ignoresSafeArea()
        }
    }

    private var photoArea: some View {
        ZStack {
            if let image {
                GeometryReader { _ in
                    ZStack {
                        Image(uiImage: displayedImage ?? image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        if showLandmarks && !faces.isEmpty {
                            LandmarkOverlay(faces: faces, imageSize: image.size)
                        }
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
            }
            sliders
            Toggle(L.showLandmarks, isOn: $showLandmarks)
        }
        .padding()
        .background(.bar)
    }

    private var displayedImage: UIImage? {
        showOriginal ? nil : renderer.output
    }

    private var sliders: some View {
        VStack(spacing: 6) {
            slider(L.sliderEye, value: $settings.eyeEnlarge)
            slider(L.sliderSlim, value: $settings.faceSlim)
            slider(L.sliderSkin, value: $settings.skinSmooth)
            slider(L.sliderBlush, value: $settings.blush)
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
        renderer.update(source: image, faces: faces, settings: settings)
        reveal.update(imageSize: mode == .reveal ? image?.size : nil, faces: faces, settings: settings)
    }

    private func setImage(_ img: UIImage, precomputed: [DetectedFace]? = nil) {
        image = img
        detectionTask?.cancel()
        if let precomputed {
            faces = precomputed
            isDetecting = false
            return
        }
        faces = []
        isDetecting = true
        detectionTask = Task {
            var result: [DetectedFace] = []
            do { result = try await FaceDetector.detect(in: img) }
            catch { print("FaceDetector error:", error) }
            guard !Task.isCancelled else { return }
            faces = result
            isDetecting = false
        }
    }

    /// Bundled demo photo. If a precomputed landmarks JSON ships with it, Vision is skipped.
    private static func loadSample() -> (image: UIImage, faces: [DetectedFace]?)? {
        guard let url = Bundle.main.url(forResource: "sample_face", withExtension: "jpg"),
              let data = try? Data(contentsOf: url),
              let img = UIImage(data: data) else { return nil }
        var faces: [DetectedFace]?
        if let jsonURL = Bundle.main.url(forResource: "sample_face_landmarks", withExtension: "json"),
           let json = try? Data(contentsOf: jsonURL) {
            faces = try? JSONDecoder().decode([DetectedFace].self, from: json)
        }
        return (img.normalized(), faces)
    }
}
