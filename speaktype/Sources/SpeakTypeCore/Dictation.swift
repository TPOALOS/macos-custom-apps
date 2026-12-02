import Foundation

public enum Phase: Equatable, Sendable {
    case idle, preparing, listening, finishing
}

/// What the shortcut does in each phase.
public enum Press: Equatable, Sendable {
    case start, stop, cancel, ignore
    public static func next(_ p: Phase) -> Press {
        switch p {
        case .idle: return .start
        case .preparing: return .cancel
        case .listening: return .stop
        case .finishing: return .ignore
        }
    }

    /// When the shortcut is held down while speaking, letting go ends it.
    public static func released(_ p: Phase) -> Press {
        switch p {
        case .preparing: return .cancel
        case .listening: return .stop
        case .idle, .finishing: return .ignore
        }
    }
}

public enum Language {
    /// The languages to offer: the user's own first, each once, only those the Mac can recognise by itself.
    public static func offer(preferred: [String], onDevice: [String]) -> [String] {
        let all = Set(onDevice.map(normal))
        var out: [String] = []
        for p in preferred.map(normal) {
            if all.contains(p), !out.contains(p) { out.append(p); continue }
            let base = p.split(separator: "-").first.map(String.init) ?? p
            if let m = all.sorted().first(where: { $0.hasPrefix(base + "-") }), !out.contains(m) { out.append(m) }
        }
        return out + all.subtracting(out).sorted()
    }

    public static func normal(_ id: String) -> String { id.replacingOccurrences(of: "_", with: "-") }
}

public enum Text {
    /// Recognition may restart after a pause; the finished part and the running part become one text.
    public static func join(_ done: String, _ running: String) -> String {
        let a = done.trimmingCharacters(in: .whitespacesAndNewlines), b = running.trimmingCharacters(in: .whitespacesAndNewlines)
        return a.isEmpty ? b : b.isEmpty ? a : a + " " + b
    }

    /// What goes into the other app.
    public static func output(_ s: String, space: Bool, lowercase: Bool) -> String {
        guard !s.isEmpty else { return s }
        var t = s
        if lowercase, let first = t.first, first.isUppercase, !t.dropFirst().prefix(1).contains(where: \.isUppercase) { t = first.lowercased() + t.dropFirst() }
        return space ? t + " " : t
    }

    /// The end of a long text, for the small panel.
    public static func tail(_ s: String, limit: Int = 120) -> String { s.count > limit ? "\u{2026}" + s.suffix(limit - 1) : s }
}

/// Collects what the recogniser reports. After a long pause it may begin again with an empty text; what was said before is kept.
public struct Transcript: Equatable, Sendable {
    private var done = ""
    private var running = ""
    public init() {}

    public var text: String { Text.join(done, running) }

    public mutating func hear(_ new: String) {
        let t = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let words = { (s: String) in s.split(whereSeparator: \.isWhitespace) }
        let old = words(running), now = words(t)
        // corrections change a few words; a restart is much shorter and begins differently
        if old.count >= 4, now.count * 2 <= old.count, now.first?.lowercased() != old.first?.lowercased() {
            done = Text.join(done, running)
        }
        running = t
    }
}

public enum Limits {
    public static let minutes = [1, 2, 5, 10]
    public static func seconds(_ minutes: Int) -> TimeInterval { TimeInterval(min(10, max(1, minutes)) * 60) }
}

public enum Loudness {
    /// 0 to 1 for the bars, from the mean square of the samples. Quiet speech is about -50 dB.
    public static func level(meanSquare m: Float) -> Double {
        guard m.isFinite, m > 0 else { return 0 }
        let db = 10 * log10(Double(m))
        return min(1, max(0, (db + 55) / 40))
    }
}
