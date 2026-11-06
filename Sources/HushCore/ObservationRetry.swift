// Paces new attempts to observe an app that was too busy to answer.
public struct ObservationRetry {
    public static let delays: [Double] = [0.5, 1, 2, 4]
    private var pid: Int32 = 0
    private var attempts = 0
    public init() {}
    // Seconds until the next attempt, or nil when there should be no other: it worked,
    // the failure won't change by asking again, or the attempts are spent.
    public mutating func delay(afterRegistering pid: Int32, busy: Bool) -> Double? {
        if pid != self.pid { self.pid = pid; attempts = 0 }
        guard busy else { attempts = 0; return nil }
        guard attempts < Self.delays.count else { return nil }
        attempts += 1
        return Self.delays[attempts - 1]
    }
}
