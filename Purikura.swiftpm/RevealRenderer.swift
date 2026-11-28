import SwiftUI

/// Computes the reveal data (warped mesh, moved landmarks, numbers) off the main thread.
/// Same coalescing as `BeautyRenderer`: one job at a time, then only the latest request.
@MainActor
@Observable
final class RevealRenderer {
    private(set) var result: RevealResult?
    private(set) var meshImage: UIImage?
    private(set) var isBusy = false

    @ObservationIgnored private var size: CGSize = .zero
    @ObservationIgnored private var faces: [DetectedFace] = []
    @ObservationIgnored private var settings = BeautySettings()
    @ObservationIgnored private var running = false
    @ObservationIgnored private var generation = 0

    func update(imageSize: CGSize?, faces: [DetectedFace], settings: BeautySettings) {
        self.size = imageSize ?? .zero
        self.faces = faces
        self.settings = settings
        generation += 1
        guard size.width > 0, !faces.isEmpty else {
            result = nil; meshImage = nil; isBusy = false
            return
        }
        isBusy = true
        if !running { start() }
    }

    private func start() {
        running = true
        let gen = generation
        let size = size, faces = faces, settings = settings
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 50_000_000)
            let r = await Task.detached(priority: .userInitiated) {
                RevealAnalysis.analyze(imageSize: size, faces: faces, settings: settings,
                                       context: BeautyRenderer.context)
            }.value
            guard let self else { return }
            self.running = false
            if gen == self.generation {
                self.result = r
                self.meshImage = r.mesh.map { UIImage(cgImage: $0, scale: 1, orientation: .up) }
                self.isBusy = false
            } else if self.size.width > 0, !self.faces.isEmpty {
                self.start()
            }
        }
    }
}
