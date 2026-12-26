import Testing
@testable import CommandTabCore

@Suite struct SingleFlightTests {
    @Test func secondRequestWaitsForTheFirst() throws {
        var flight = SingleFlight<String>(timeout: 10)
        let firstRun = flight.submit("a", at: 0)
        let first = try #require(firstRun)
        #expect(first.request == "a")
        do { let run = flight.submit("b", at: 1); #expect(run == nil) }
        do { let run = flight.finish(first.id, at: 2); #expect(run?.request == "b") }
    }

    @Test func onlyTheNewestWaitingRequestIsKept() throws {
        var flight = SingleFlight<String>(timeout: 10)
        let firstRun = flight.submit("a", at: 0)
        let first = try #require(firstRun)
        _ = flight.submit("b", at: 1)
        _ = flight.submit("c", at: 2)
        let nextRun = flight.finish(first.id, at: 3)
        let next = try #require(nextRun)
        #expect(next.request == "c")
        do { let run = flight.finish(next.id, at: 4); #expect(run == nil) }
        do { let run = flight.submit("d", at: 5); #expect(run?.request == "d") }
    }

    @Test func droppedRequestNeverStarts() throws {
        var flight = SingleFlight<String>(timeout: 10)
        let firstRun = flight.submit("a", at: 0)
        let first = try #require(firstRun)
        _ = flight.submit("b", at: 1)
        flight.dropWaiting()
        do { let run = flight.finish(first.id, at: 2); #expect(run == nil) }
    }

    @Test func stuckRequestStopsBlockingAfterTheTimeout() {
        var flight = SingleFlight<String>(timeout: 10)
        _ = flight.submit("a", at: 0)
        do { let run = flight.submit("b", at: 9.9); #expect(run == nil) }
        do { let run = flight.submit("c", at: 10); #expect(run?.request == "c") }
    }

    @Test func lateEndOfAStuckRequestDoesNotReleaseTheNextOne() throws {
        var flight = SingleFlight<String>(timeout: 10)
        let stuckRun = flight.submit("a", at: 0)
        let stuck = try #require(stuckRun)
        let secondRun = flight.submit("b", at: 10)
        let second = try #require(secondRun)
        do { let run = flight.submit("c", at: 11); #expect(run == nil) }
        do { let run = flight.finish(stuck.id, at: 12); #expect(run == nil) }
        do { let run = flight.submit("d", at: 13); #expect(run == nil) }
        do { let run = flight.finish(second.id, at: 14); #expect(run?.request == "d") }
    }
}
