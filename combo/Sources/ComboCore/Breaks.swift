import Foundation

/// When to take a break. Time away from the keyboard and the pointer counts as one.
public struct Breaks: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case working(since: Date), resting(until: Date), paused }
    public enum Event: Equatable, Sendable { case none, begin, end }

    public var work: TimeInterval
    public var rest: TimeInterval
    public private(set) var phase: Phase
    private var last: Date

    public init(work: TimeInterval, rest: TimeInterval, now: Date) {
        (self.work, self.rest) = (max(60, work), max(5, rest))
        phase = .working(since: now)
        last = now
    }

    /// Called about once a second. `idle`: seconds since the last key or movement.
    public mutating func tick(now: Date, idle: TimeInterval) -> Event {
        let slept = now.timeIntervalSince(last) > 60 || now < last       // the Mac was asleep, or the clock was changed
        last = now
        switch phase {
        case .paused: return .none
        case .working(let since):
            if slept || idle >= max(rest, 60) {
                phase = .working(since: now)
                return .none
            }
            guard now.timeIntervalSince(since) >= work else { return .none }
            phase = .resting(until: now.addingTimeInterval(rest))
            return .begin
        case .resting(let until):
            guard slept || now >= until else { return .none }
            phase = .working(since: now)
            return .end
        }
    }

    public mutating func startBreak(now: Date) { phase = .resting(until: now.addingTimeInterval(rest)) }
    /// Ends a break, or puts it off by a whole round.
    public mutating func skip(now: Date) { phase = .working(since: now) }
    public mutating func togglePause(now: Date) { phase = phase == .paused ? .working(since: now) : .paused }

    /// Seconds until the break begins, or until it is over.
    public func left(now: Date) -> TimeInterval? {
        switch phase {
        case .working(let since): max(0, work - now.timeIntervalSince(since))
        case .resting(let until): max(0, until.timeIntervalSince(now))
        case .paused: nil
        }
    }

    public static func text(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 90 ? "\(Int((Double(s) / 60).rounded(.up))) min" : "\(s) s"
    }
}

public enum Jot {
    public static let limit = 200_000
    /// What is kept. A text that is too long is cut, not lost.
    public static func kept(_ s: String) -> String { s.utf16.count <= limit ? s : String(s.prefix(limit / 2)) }
    public static func count(_ s: String) -> String {
        let n = s.split(whereSeparator: \.isWhitespace).count
        return n == 1 ? "1 word" : "\(n) words"
    }
}
