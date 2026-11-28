import Foundation

/// Runs async work one job at a time and drops stale requests.
///
/// While a job runs, newer submissions replace each other so only the most recent one runs
/// next. A caller whose request was replaced gets `nil`. Use it for slider drags and camera
/// frames, where only the newest input matters.
public actor LatestOnlyQueue<Input: Sendable, Output: Sendable> {

    private struct Pending {
        let input: Input
        let continuation: CheckedContinuation<Output?, Never>
    }

    private let debounceNanoseconds: UInt64
    private let work: @Sendable (Input) async -> Output
    private var isRunning = false
    private var pending: Pending?

    /// - Parameters:
    ///   - debounce: a short wait before each job so a fast drag collapses into its latest value.
    ///   - work: the job. It runs off the actor, one at a time.
    public init(debounce: Duration = .zero, work: @escaping @Sendable (Input) async -> Output) {
        let c = debounce.components
        debounceNanoseconds = UInt64(max(0, c.seconds)) * 1_000_000_000 + UInt64(max(0, c.attoseconds) / 1_000_000_000)
        self.work = work
    }

    /// Submits `input` and waits for its result.
    /// - Returns: the result, or nil if a newer submission replaced this one.
    public func submit(_ input: Input) async -> Output? {
        if isRunning {
            return await withCheckedContinuation { (cont: CheckedContinuation<Output?, Never>) in
                pending?.continuation.resume(returning: nil)
                pending = Pending(input: input, continuation: cont)
            }
        }
        isRunning = true
        var current = input
        var currentContinuation: CheckedContinuation<Output?, Never>?   // nil = the driving caller
        var driverOutput: Output?
        while true {
            if debounceNanoseconds > 0 { try? await Task.sleep(nanoseconds: debounceNanoseconds) }
            var output: Output?
            if pending == nil { output = await work(current) }
            if let next = pending {
                pending = nil
                currentContinuation?.resume(returning: nil)   // superseded
                current = next.input
                currentContinuation = next.continuation
                continue
            }
            if let c = currentContinuation { c.resume(returning: output) } else { driverOutput = output }
            break
        }
        isRunning = false
        return driverOutput
    }
}
