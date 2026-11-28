import SwiftUI
import CoreImage
import UIKit

/// Renders `BeautyFilter` off the main thread with one shared `CIContext`.
/// Slider changes are coalesced: at most one render runs at a time, and when it
/// finishes only the most recent request is rendered next.
@MainActor
@Observable
final class BeautyRenderer {
    /// The edited image, or nil when no edit is active / not rendered yet.
    private(set) var output: UIImage?

    @ObservationIgnored private var source: UIImage?
    @ObservationIgnored private var faces: [DetectedFace] = []
    @ObservationIgnored private var settings = BeautySettings()
    @ObservationIgnored private var isRendering = false
    @ObservationIgnored private var generation = 0

    nonisolated static let context = CIContext(options: [.cacheIntermediates: false])

    func update(source: UIImage?, faces: [DetectedFace], settings: BeautySettings) {
        self.source = source
        self.faces = faces
        self.settings = settings
        generation += 1
        guard source != nil, !faces.isEmpty, !settings.isIdentity else {
            output = nil
            return
        }
        if !isRendering { startRender() }
    }

    private func startRender() {
        guard let source, let cg = source.cgImage else { return }
        isRendering = true
        let gen = generation
        let faces = faces, settings = settings
        Task { [weak self] in
            // Small delay lets a fast drag collapse into the latest value.
            try? await Task.sleep(nanoseconds: 30_000_000)
            let result = await Task.detached(priority: .userInitiated) {
                Self.render(cg, faces: faces, settings: settings)
            }.value
            guard let self else { return }
            self.isRendering = false
            if gen == self.generation {
                self.output = result
            } else if self.source != nil, !self.faces.isEmpty, !self.settings.isIdentity {
                self.startRender()
            }
        }
    }

    private nonisolated static func render(_ cg: CGImage, faces: [DetectedFace], settings: BeautySettings) -> UIImage? {
        let input = CIImage(cgImage: cg)
        let edited = BeautyFilter.apply(settings, to: input, faces: faces)
        guard let out = context.createCGImage(edited, from: input.extent) else { return nil }
        return UIImage(cgImage: out, scale: 1, orientation: .up)
    }
}
