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

    /// For the menu bar: 1:05 or 42m.
    public func short(at now: Date) -> String? {
        guard let end else { return nil }
        let m = Int((max(0, end.timeIntervalSince(now)) / 60).rounded(.up))
        return m >= 60 ? "\(m / 60):" + (m % 60 < 10 ? "0" : "") + "\(m % 60)" : "\(m)m"
    }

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
    public static let limits = [0, 10, 20, 30, 50]
    /// Staying awake must not empty the battery. 0 turns the rule off.
    public static func mustStop(_ p: Power, below limit: Int = 20) -> Bool { limit > 0 && p.onBattery && (p.percent ?? 100) < limit }
}

public enum Durations {
    public static let standard = [30, 60, 120]
    public static let maxMinutes = 24 * 60

    /// Reads "15, 45, 90" as minutes. Anything that is not a number from 1 to a day is left out.
    public static func parse(_ text: String) -> [Int] {
        let all = text.split { !$0.isNumber }.compactMap { Int($0) }.filter { (1...maxMinutes).contains($0) }
        let unique = Array(Set(all).sorted().prefix(8))
        return unique.isEmpty ? standard : unique
    }

    public static func title(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        let hours = h == 1 ? "1 Hour" : "\(h) Hours", mins = m == 1 ? "1 Minute" : "\(m) Minutes"
        return h == 0 ? mins : m == 0 ? hours : hours + " " + mins
    }
}
