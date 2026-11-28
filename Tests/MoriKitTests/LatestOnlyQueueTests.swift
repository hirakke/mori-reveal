import XCTest
@testable import MoriKit

final class LatestOnlyQueueTests: XCTestCase {
    func testSupersededRequestsGetNilAndOnlyNewestRuns() async {
        let log = LogBox()
        let queue = LatestOnlyQueue<Int, Int> { input in
            log.append("run \(input)")
            try? await Task.sleep(nanoseconds: 80_000_000)
            return input * 10
        }
        async let first = queue.submit(1)
        try? await Task.sleep(nanoseconds: 20_000_000)     // let job 1 start
        async let second = queue.submit(2)
        try? await Task.sleep(nanoseconds: 10_000_000)     // make sure 3 is queued after 2
        async let third = queue.submit(3)
        let results = await [first, second, third]
        XCTAssertEqual(results[1], nil)
        XCTAssertEqual(results[2], 30)
        XCTAssertEqual(log.values, ["run 1", "run 3"])
        XCTAssertEqual(results[0], nil, "job 1 finished after a newer request was waiting")
    }

    func testSequentialRequestsAllRun() async {
        let queue = LatestOnlyQueue<Int, Int> { $0 + 1 }
        let a = await queue.submit(1)
        let b = await queue.submit(2)
        XCTAssertEqual(a, 2)
        XCTAssertEqual(b, 3)
    }
}
