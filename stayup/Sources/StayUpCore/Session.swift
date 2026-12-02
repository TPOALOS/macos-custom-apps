import Foundation

/// One period of staying awake.
public struct Session: Equatable, Sendable {
    public let start: Date
    public let end: Date?
    public init(start: Date, minutes: Int?) {
        self.start = start
        end = minutes.map { start.addingTimeInterval(TimeInterval(max(1, $0) * 60)) }
    }

    public func isOver(at now: Date) -> Bool { end.map { now >= $0 } ?? false }

    public func remaining(at now: Date) -> String? {
        guard let end else { return nil }
        let m = Int((max(0, end.timeIntervalSince(now)) / 60).rounded(.up))
        return m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }
}

public struct Power: Equatable, Sendable {
    public let onBattery: Bool
    public let percent: Int?
    public init(onBattery: Bool, percent: Int?) {
        self.onBattery = onBattery
        self.percent = percent
    }
}

public enum Rules {
    public static let lowBattery = 20
    /// Staying awake must not empty the battery.
    public static func mustStop(_ p: Power) -> Bool { p.onBattery && (p.percent ?? 100) < lowBattery }
}
