import CoreImage
import MoriKit
import MoriKitUI
import SwiftUI
import UIKit

/// Runs the live-preview pipeline: upright (<= 720px) -> Vision -> smoothing -> recipe -> CGImage.
/// `LatestOnlyQueue` guarantees only the newest camera frame is processed.
private final class PreviewPipeline: @unchecked Sendable {
    private let detector = VisionFaceDetector()
    private let renderer = MoriRenderer.shared
    private let lock = NSLock()
    private var smoother = LandmarkSmoother(alpha: 0.5)
    private var _recipe = BeautyRecipe()

    var recipe: BeautyRecipe {
        get { lock.lock(); defer { lock.unlock() }; return _recipe }
        set { lock.lock(); _recipe = newValue; lock.unlock() }
    }

    func process(_ frame: CameraSession.Frame) async -> CGImage? {
        let image = MoriInput.upright(from: frame.pixelBuffer, orientation: frame.orientation, maxLongSide: 720)
        let faces = (try? await detector.detectFaces(in: image)) ?? []
        return finish(image, faces: faces)
    }

    private func finish(_ image: CIImage, faces: [Face]) -> CGImage? {
        lock.lock()
        let smoothed = smoother.smooth(faces)
        let recipe = _recipe
        lock.unlock()
        return renderer.render(image, recipe: recipe, faces: smoothed)
    }
}

@MainActor
@Observable
final class BoothModel {
    enum Phase: Equatable { case starting, ready, counting(Int), processing, denied }

    private(set) var frame: CGImage?
    private(set) var phase = Phase.starting

    @ObservationIgnored private let camera = CameraSession()
    @ObservationIgnored private let pipeline: PreviewPipeline
    @ObservationIgnored private let queue: LatestOnlyQueue<CameraSession.Frame, CGImage?>
    @ObservationIgnored private var countdown: Task<Void, Never>?
    @ObservationIgnored private let onCapture: (CGImage, [Face]) -> Void

    init(recipe: BeautyRecipe, onCapture: @escaping (CGImage, [Face]) -> Void) {
        let pipeline = PreviewPipeline()
        pipeline.recipe = recipe
        self.pipeline = pipeline
        queue = LatestOnlyQueue { await pipeline.process($0) }
        self.onCapture = onCapture
    }

    func start() async {
        let queue = queue
        camera.onFrame = { [weak self] frame in
            Task { [weak self] in
                guard let result = await queue.submit(frame), let image = result else { return }
                await self?.show(image)
            }
        }
        phase = await camera.start() ? .ready : .denied
    }

    private func show(_ image: CGImage) { frame = image }

    func stop() {
        countdown?.cancel()
        camera.onFrame = nil
        camera.stop()
    }

    func updateRecipe(_ recipe: BeautyRecipe) { pipeline.recipe = recipe }
    func updateOrientation(_ o: UIDeviceOrientation) { camera.updateOrientation(o) }

    /// 3-2-1, then capture a full-resolution photo, detect faces on it and hand it to the editor.
    func startCountdown() {
        guard phase == .ready else { return }
        countdown = Task {
            for n in stride(from: 3, through: 1, by: -1) {
                phase = .counting(n)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
            }
            phase = .processing
            let data = await camera.capturePhoto()
            let result = await Task.detached(priority: .userInitiated) { await Self.process(photo: data) }.value
            if let result { onCapture(result.image, result.faces) } else { phase = .ready }
        }
    }

    private nonisolated static func process(photo data: Data?) async -> (image: CGImage, faces: [Face])? {
        guard let data, let upright = MoriInput.upright(from: data, maxLongSide: 2048) else { return nil }
        // The preview is mirrored like a selfie, so the saved photo is too.
        let mirrored = MoriInput.upright(from: upright, orientation: .upMirrored)
        guard let cg = MoriRenderer.shared.render(mirrored, recipe: BeautyRecipe(), faces: []) else { return nil }
        let faces = (try? await VisionFaceDetector().detectFaces(in: mirrored)) ?? []
        return (cg, faces)
    }
}

/// Camera "booth": live preview with the current recipe applied, a 3-2-1 countdown, then the
/// full-resolution photo is handed back to the editor.
struct BoothView: View {
    let recipe: BeautyRecipe
    let onCapture: (CGImage, [Face]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var model: BoothModel

    init(recipe: BeautyRecipe, onCapture: @escaping (CGImage, [Face]) -> Void) {
        self.recipe = recipe
        self.onCapture = onCapture
        _model = State(initialValue: BoothModel(recipe: recipe, onCapture: onCapture))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let frame = model.frame {
                Image(decorative: frame, scale: 1).resizable().scaledToFit()
            }
            overlay
        }
        .overlay(alignment: .topTrailing) {
            Button(L.close) { dismiss() }
                .buttonStyle(.borderedProminent).tint(.gray).padding()
        }
        .overlay(alignment: .bottom) {
            if model.phase == .ready {
                Button { model.startCountdown() } label: {
                    Label(L.capture, systemImage: "camera.circle.fill").font(.title2.bold())
                }
                .buttonStyle(.borderedProminent).padding(.bottom, 24)
            }
        }
        .task {
            model.updateOrientation(UIDevice.current.orientation)
            await model.start()
        }
        .onDisappear { model.stop() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            model.updateOrientation(UIDevice.current.orientation)
        }
        .onChange(of: recipe.entries.map(\.strength)) { _, _ in model.updateRecipe(recipe) }
    }

    @ViewBuilder private var overlay: some View {
        switch model.phase {
        case .starting:
            ProgressView().tint(.white)
        case .counting(let n):
            Text("\(n)").font(.system(size: 160, weight: .heavy, design: .rounded))
                .foregroundStyle(.white).shadow(radius: 8)
        case .processing:
            ProgressView(L.processing).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        case .denied:
            Text(L.cameraDenied).foregroundStyle(.white).multilineTextAlignment(.center).padding()
        case .ready:
            EmptyView()
        }
    }
}
