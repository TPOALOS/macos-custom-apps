import Foundation

/// Rounds of focus and breaks, as in the Pomodoro technique.
public struct Focus: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable { case focus, short, long }
    public enum State: Equatable, Sendable {
        case idle
        case running(Kind, until: Date)
        case paused(Kind, left: TimeInterval)
        /// A round is over; the next one waits to be started.
        case waiting(Kind)
    }

    public var minutes: [Kind: Double]
    /// A long break after this many rounds of focus.
    public var longAfter: Int
    public private(set) var state = State.idle
    /// Rounds of focus finished on `day`.
    public private(set) var done = 0
    public private(set) var day: String
    /// Rounds of focus by day, for the last weeks.
    public private(set) var history: [String: Int] = [:]
    /// Rounds by day and by subject.
    public private(set) var log: [String: [String: Int]] = [:]
    /// What the rounds are for; empty for nothing in particular.
    public var subject = ""

    public init(focus: Double = 25, short: Double = 5, long: Double = 15, longAfter: Int = 4, now: Date) {
        minutes = [.focus: focus, .short: short, .long: long]
        self.longAfter = max(1, longAfter)
        day = Self.day(now)
    }

    public static func day(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }

    public mutating func restore(done: Int, day: String, now: Date, history: [String: Int] = [:], log: [String: [String: Int]] = [:]) {
        self.history = history.filter { $0.value > 0 }
        self.log = log.mapValues { $0.filter { $0.value > 0 } }.filter { !$0.value.isEmpty }
        if day == Self.day(now) { (self.done, self.day) = (max(0, done), day) }
    }

    /// Rounds of the last seven days, the oldest first.
    public func week(now: Date) -> [(day: Date, rounds: Int)] {
        (0..<7).reversed().map { back in
            let d = Calendar.current.date(byAdding: .day, value: -back, to: now)!
            return (d, history[Self.day(d)] ?? 0)
        }
    }

    private func length(_ k: Kind) -> TimeInterval { max(1, minutes[k] ?? 1) * 60 }

    public mutating func start(_ k: Kind = .focus, now: Date) { state = .running(k, until: now.addingTimeInterval(length(k))) }

    public mutating func pause(now: Date) {
        if case .running(let k, let until) = state { state = .paused(k, left: max(0, until.timeIntervalSince(now))) }
    }

    public mutating func resume(now: Date) {
        if case .paused(let k, let left) = state { state = .running(k, until: now.addingTimeInterval(left)) }
    }

    public mutating func stop() { state = .idle }

    /// What comes after the round that is running or waiting.
    public var following: Kind {
        switch state {
        case .running(let k, _), .paused(let k, _): return k == .focus ? (done + 1) % longAfter == 0 ? .long : .short : .focus
        case .waiting(let k): return k
        case .idle: return .focus
        }
    }

    /// Ends the round now, as if its time were over.
    @discardableResult
    public mutating func skip(now: Date) -> Kind? {
        guard case .running(let k, _) = state else { if case .paused(let k, _) = state { return finish(k, now: now) }; return nil }
        return finish(k, now: now)
    }

    /// Called about once a second. Returns the kind of round that has just ended.
    public mutating func tick(now: Date, continuing: Bool) -> Kind? {
        if Self.day(now) != day { (day, done) = (Self.day(now), 0) }
        guard case .running(let k, let until) = state, now >= until else { return nil }
        let ended = finish(k, now: now)
        if continuing, case .waiting(let n) = state { start(n, now: now) }
        return ended
    }

    private mutating func finish(_ k: Kind, now: Date) -> Kind {
        let n = following
        if k == .focus {
            done += 1
            history[day, default: 0] += 1
            let s = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { log[day, default: [:]][s, default: 0] += 1 }
            if history.count > 75 { history = history.filter { Self.age($0.key, now) < 75 } }        // ten weeks are enough
            if log.count > 75 { log = log.filter { Self.age($0.key, now) < 75 } }
        }
        state = .waiting(n)
        return k
    }

    static func age(_ day: String, _ now: Date) -> Int {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return .max }
        return Calendar.current.dateComponents([.day], from: d, to: now).day ?? .max
    }

    public func left(now: Date) -> TimeInterval? {
        switch state {
        case .running(_, let until): max(0, until.timeIntervalSince(now))
        case .paused(_, let left): left
        default: nil
        }
    }

    public func progress(now: Date) -> Double {
        switch state {
        case .running(let k, _), .paused(let k, _): 1 - (left(now: now) ?? 0) / length(k)
        default: 0
        }
    }

    public static func clock(_ s: TimeInterval) -> String {
        let t = Int(s.rounded(.up))
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}
