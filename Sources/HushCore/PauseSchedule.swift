import Foundation

public enum PauseSchedule {
    public static func hasEnded(until: Date?, now: Date) -> Bool {
        until.map { $0 <= now } ?? false
    }
}
