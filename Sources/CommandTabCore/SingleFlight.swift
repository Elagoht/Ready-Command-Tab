/// Lets one request run at a time and keeps only the newest one waiting behind it.
/// A request that runs longer than `timeout` counts as stuck and no longer holds back a new one.
public struct SingleFlight<Request> {
    public struct Run {
        public let id: Int
        public let request: Request
    }

    private let timeout: Double
    private var running: (id: Int, since: Double)?
    private var waiting: Request?
    private var lastID = 0

    public init(timeout: Double) {
        self.timeout = timeout
    }

    /// Returns the run to start now, or nil if the request has to wait.
    public mutating func submit(_ request: Request, at now: Double) -> Run? {
        if let running, now - running.since < timeout {
            waiting = request
            return nil
        }
        return start(request, at: now)
    }

    /// Returns the waiting request, if it can start now. The end of a run given up as stuck changes nothing.
    public mutating func finish(_ id: Int, at now: Double) -> Run? {
        guard running?.id == id else { return nil }
        running = nil
        return waiting.map { start($0, at: now) }
    }

    public mutating func dropWaiting() {
        waiting = nil
    }

    private mutating func start(_ request: Request, at now: Double) -> Run {
        lastID += 1
        running = (lastID, now)
        waiting = nil
        return Run(id: lastID, request: request)
    }
}

extension SingleFlight.Run: Sendable where Request: Sendable {}
