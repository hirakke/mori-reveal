import CoreGraphics
import MoriKit
import Observation

/// Renders the editor's recipe off the main thread. Slider drags are coalesced by
/// `LatestOnlyQueue`, so only the newest value is rendered.
@MainActor
@Observable
final class BeautyModel {
    /// The edited image, or nil when no edit is active / not rendered yet.
    private(set) var output: CGImage?

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let queue: LatestOnlyQueue<Job, CGImage?>

    private struct Job: @unchecked Sendable {
        var image: CGImage
        var faces: [Face]
        var recipe: BeautyRecipe
    }

    init(renderer: MoriRenderer = .shared) {
        queue = LatestOnlyQueue(debounce: .milliseconds(30)) { job in
            let input = MoriInput.upright(from: job.image)
            return renderer.render(input, recipe: job.recipe, faces: job.faces)
        }
    }

    func update(source: CGImage?, faces: [Face], recipe: BeautyRecipe) {
        generation += 1
        guard let source, !faces.isEmpty, !recipe.isIdentity else {
            output = nil
            return
        }
        let gen = generation
        let job = Job(image: source, faces: faces, recipe: recipe)
        Task { [queue] in
            guard let result = await queue.submit(job), gen == generation else { return }
            output = result
        }
    }
}
