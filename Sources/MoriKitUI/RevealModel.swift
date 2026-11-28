import CoreGraphics
import MoriKit
import Observation

/// Computes a `RevealReport` off the main thread for `RevealView`.
///
/// Requests are coalesced with a `LatestOnlyQueue`, so dragging a slider only analyzes the
/// newest value.
@MainActor
@Observable
public final class RevealModel {
    /// The latest report, or nil when there is nothing to show.
    public private(set) var report: RevealReport?
    /// True while a report is being computed.
    public private(set) var isBusy = false

    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let queue: LatestOnlyQueue<Job, RevealReport>

    private struct Job: Sendable {
        var imageSize: CGSize
        var faces: [Face]
        var recipe: BeautyRecipe
    }

    public init(analyzer: RevealAnalyzer = RevealAnalyzer()) {
        queue = LatestOnlyQueue(debounce: .milliseconds(50)) { job in
            analyzer.analyze(recipe: job.recipe, faces: job.faces, imageSize: job.imageSize)
        }
    }

    /// Requests a new report. Pass `nil` for `imageSize` (or no faces) to clear it.
    public func update(imageSize: CGSize?, faces: [Face], recipe: BeautyRecipe) {
        generation += 1
        guard let imageSize, imageSize.width > 0, imageSize.height > 0, !faces.isEmpty else {
            report = nil
            isBusy = false
            return
        }
        isBusy = true
        let gen = generation
        let job = Job(imageSize: imageSize, faces: faces, recipe: recipe)
        Task { [queue] in
            let result = await queue.submit(job)
            guard let result, gen == generation else { return }
            report = result
            isBusy = false
        }
    }
}
