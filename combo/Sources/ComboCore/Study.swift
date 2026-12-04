import Foundation

/// One lesson a week: a day, a start and an end.
public struct Lesson: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var name: String
    /// 1 Sunday to 7 Saturday, as Calendar counts.
    public var weekday: Int
    /// Minutes after midnight.
    public var start: Int
    public var end: Int

    public init(_ name: String, weekday: Int, start: Int, end: Int) {
        (self.name, self.weekday, self.start, self.end) = (name, weekday, start, end)
    }

    public static func time(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }
}

/// The lessons of a week.
public struct Timetable: Codable, Equatable, Sendable {
    public private(set) var lessons: [Lesson] = []
    public init(_ lessons: [Lesson] = []) { lessons.forEach { add($0) } }

    /// A lesson needs a name and must end after it starts.
    @discardableResult
    public mutating func add(_ l: Lesson) -> Bool {
        var l = l
        l.name = l.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !l.name.isEmpty, (1...7).contains(l.weekday), l.start >= 0, l.end <= 24 * 60, l.start < l.end, lessons.count < 300,
              !overlaps(l.weekday, l.start, l.end) else { return false }
        lessons.append(l)
        lessons.sort { ($0.weekday, $0.start) < ($1.weekday, $1.start) }
        return true
    }

    public mutating func remove(_ id: UUID) { lessons.removeAll { $0.id == id } }

    /// Whether another lesson of that day takes any of this time.
    public func overlaps(_ weekday: Int, _ start: Int, _ end: Int, except: UUID? = nil) -> Bool {
        lessons.contains { $0.id != except && $0.weekday == weekday && $0.start < end && start < $0.end }
    }

    /// The longest a lesson starting then can last before the next one of that day.
    public func room(_ weekday: Int, from start: Int, except: UUID? = nil) -> Int {
        let next = lessons.filter { $0.id != except && $0.weekday == weekday && $0.start >= start }.map(\.start).min() ?? 24 * 60
        return next - start
    }

    /// A new name or time; refused when it would overlap another lesson.
    @discardableResult
    public mutating func update(_ id: UUID, name: String, start: Int, end: Int) -> Bool {
        guard let i = lessons.firstIndex(where: { $0.id == id }) else { return false }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, start >= 0, end <= 24 * 60, start < end, !overlaps(lessons[i].weekday, start, end, except: id) else { return false }
        (lessons[i].name, lessons[i].start, lessons[i].end) = (n, start, end)
        lessons.sort { ($0.weekday, $0.start) < ($1.weekday, $1.start) }
        return true
    }

    /// The lessons of one day, again on another; what would overlap is left out. -> how many were copied.
    @discardableResult
    public mutating func copy(day from: Int, to: Int) -> Int {
        guard from != to else { return 0 }
        return day(from).filter { add(Lesson($0.name, weekday: to, start: $0.start, end: $0.end)) }.count
    }

    public mutating func clear(day weekday: Int) { lessons.removeAll { $0.weekday == weekday } }

    public func day(_ weekday: Int) -> [Lesson] { lessons.filter { $0.weekday == weekday } }

    /// Every name, once, for choosing what to study.
    public var subjects: [String] {
        var seen = Set<String>()
        return lessons.map(\.name).filter { seen.insert($0.lowercased()).inserted }
    }

    private static func parts(_ d: Date, _ cal: Calendar) -> (weekday: Int, minute: Int) {
        let c = cal.dateComponents([.weekday, .hour, .minute], from: d)
        return (c.weekday!, c.hour! * 60 + c.minute!)
    }

    /// The lesson going on at this moment.
    public func now(_ d: Date, _ cal: Calendar = .current) -> Lesson? {
        let p = Self.parts(d, cal)
        return day(p.weekday).first { $0.start <= p.minute && p.minute < $0.end }
    }

    /// The next lesson to begin, within a week, and when it begins.
    public func next(_ d: Date, _ cal: Calendar = .current) -> (lesson: Lesson, at: Date)? {
        let p = Self.parts(d, cal)
        let today = cal.startOfDay(for: d)
        for ahead in 0...7 {
            let wd = (p.weekday - 1 + ahead) % 7 + 1
            if let l = day(wd).first(where: { ahead > 0 || $0.start > p.minute }) {
                let start = cal.date(byAdding: .minute, value: l.start, to: cal.date(byAdding: .day, value: ahead, to: today)!)!
                return (l, start)
            }
        }
        return nil
    }

    /// One lesson a line, such as "Mon 9:00-9:40 Physics" or "Pazartesi 09.00 - 09.40 Fizik". English and Turkish day names.
    public static func lines(_ text: String) -> [Lesson] {
        let days: [(Int, [String])] = [(2, ["mon", "monday", "pzt", "pazartesi"]), (3, ["tue", "tues", "tuesday", "sal", "salı", "sali"]),
                                       (4, ["wed", "wednesday", "çar", "car", "çarşamba", "carsamba"]), (5, ["thu", "thur", "thurs", "thursday", "per", "perşembe", "persembe"]),
                                       (6, ["fri", "friday", "cum", "cuma"]), (7, ["sat", "saturday", "cmt", "cumartesi"]), (1, ["sun", "sunday", "paz", "pazar"])]
        func minutes(_ s: Substring) -> Int? {
            let p = s.split(whereSeparator: { $0 == ":" || $0 == "." })
            guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]), (0...24).contains(h), (0..<60).contains(m) else { return nil }
            return h * 60 + m
        }
        let pattern = try! NSRegularExpression(pattern: #"^\s*(\S+)\s+(\d{1,2}[:.]\d{2})\s*[-–—]\s*(\d{1,2}[:.]\d{2})\s+(.+?)\s*$"#)
        return text.split(whereSeparator: \.isNewline).compactMap { line in
            let s = String(line)
            guard let m = pattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            func g(_ i: Int) -> Substring { s[Range(m.range(at: i), in: s)!] }
            let name = g(1).lowercased(with: Locale(identifier: "tr")).trimmingCharacters(in: .punctuationCharacters)
            guard let wd = days.first(where: { $0.1.contains(name) })?.0, let a = minutes(g(2)), let b = minutes(g(3)), a < b else { return nil }
            return Lesson(String(g(4)), weekday: wd, start: a, end: b)
        }
    }
}

/// What the rounds of focus add up to.
public struct StudyStats: Equatable, Sendable {
    /// Days in a row with at least one round, up to today (or yesterday, while today has none yet).
    public var streak: Int
    /// The longest such run in what is kept.
    public var best: Int
    public var week: Int
    public var today: Int
    /// The last 28 days, the oldest first.
    public var month: [Int]
    /// Rounds of the last seven days by subject, the most first.
    public var subjects: [(name: String, rounds: Int)]

    public static func == (a: Self, b: Self) -> Bool {
        (a.streak, a.best, a.week, a.today, a.month) == (b.streak, b.best, b.week, b.today, b.month) && a.subjects.map(\.name) == b.subjects.map(\.name) && a.subjects.map(\.rounds) == b.subjects.map(\.rounds)
    }

    public init(history: [String: Int], log: [String: [String: Int]], now: Date, _ cal: Calendar = .current) {
        func key(_ back: Int) -> String { Focus.day(cal.date(byAdding: .day, value: -back, to: now)!) }
        month = (0..<28).reversed().map { history[key($0)] ?? 0 }
        today = history[key(0)] ?? 0
        week = (0..<7).reduce(0) { $0 + (history[key($1)] ?? 0) }
        var run = 0, back = today > 0 ? 0 : 1
        while (history[key(back)] ?? 0) > 0 { run += 1; back += 1 }
        streak = run
        var longest = 0, current = 0
        for b in (0..<70).reversed() {
            current = (history[key(b)] ?? 0) > 0 ? current + 1 : 0
            longest = max(longest, current)
        }
        best = max(longest, run)
        var by: [String: Int] = [:]
        for b in 0..<7 { for (s, n) in log[key(b)] ?? [:] { by[s, default: 0] += n } }
        subjects = by.map { ($0.key, $0.value) }.sorted { ($0.rounds, $1.name) > ($1.rounds, $0.name) }
    }
}
