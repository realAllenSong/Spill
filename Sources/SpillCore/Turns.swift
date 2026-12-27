import Foundation

/// One at a time, in the order asked. Whatever the user does while Spill is moving items (which can take ten seconds on a
/// new display) waits for its turn instead of being dropped.
@MainActor
public final class Turns {
    public private(set) var isTaken = false
    private var line: [Int] = []
    private var next = 0

    public init() {}

    /// For work that can just as well be done later: only when nobody has the turn or waits for it.
    public func takeNow() -> Bool {
        guard !isTaken, line.isEmpty else { return false }
        isTaken = true
        return true
    }

    /// False when it did not get its turn in time; then there is nothing to give back.
    public func take(within limit: Duration) async -> Bool {
        let me = next, clock = ContinuousClock(), deadline = clock.now + limit
        next += 1
        line.append(me)
        defer { line.removeAll { $0 == me } }
        while isTaken || line.first != me {
            guard clock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(30))
        }
        isTaken = true
        return true
    }

    public func give() { isTaken = false }
}
