import Foundation

public enum Value: Codable, Equatable, Hashable, Sendable {
    case bool(Bool), int(Int), double(Double), string(String)

    /// macOS writes switches as booleans and, now and then, as numbers.
    var truth: Bool? {
        switch self {
        case .bool(let b): b
        case .int(let i): i != 0
        case .double(let d): d != 0
        case .string(let s): ["1", "true", "yes"].contains(s.lowercased()) ? true : ["0", "false", "no"].contains(s.lowercased()) ? false : nil
        }
    }

    /// 1 and 1.0 and true are the same setting.
    func same(as o: Value) -> Bool {
        if self == o { return true }
        guard let a = number, let b = o.number else { return false }
        return abs(a - b) < 1e-6
    }

    private var number: Double? {
        switch self {
        case .bool(let b): b ? 1 : 0
        case .int(let i): Double(i)
        case .double(let d): d
        case .string: nil
        }
    }
}

public enum Domain: Hashable, Sendable {
    case app(String)
    /// Settings for all apps, and those for all apps on this Mac only.
    case global, thisMac
}

/// What has to start again before a change can be seen.
public enum Restart: String, CaseIterable, Sendable {
    case none, dock, finder, login
    public var process: String? { self == .dock ? "Dock" : self == .finder ? "Finder" : nil }
}

public struct Option: Hashable, Sendable {
    public let title: String
    /// nil: as macOS has it when nothing is set.
    public let value: Value?
    public init(_ title: String, _ value: Value?) {
        self.title = title
        self.value = value
    }
}

public struct Tweak: Identifiable, Sendable {
    public enum Kind: Sendable {
        /// `standard` is what macOS does when nothing is set.
        case toggle(standard: Bool)
        case choice([Option])
    }

    public let id: String
    public let title: String
    public let note: String?
    public let domain: Domain
    public let key: String
    public let kind: Kind
    public let restart: Restart

    init(_ id: String, _ title: String, _ domain: Domain, _ key: String, _ kind: Kind, _ restart: Restart = .none, note: String? = nil) {
        (self.id, self.title, self.domain, self.key, self.kind, self.restart, self.note) = (id, title, domain, key, kind, restart, note)
    }
}

/// Where the settings of macOS are. Another one is used in the tests.
public protocol Preferences: AnyObject {
    func read(_ domain: Domain, _ key: String) -> Value?
    /// nil removes the setting.
    func write(_ domain: Domain, _ key: String, _ value: Value?) -> Bool
}

/// Changes settings and remembers how they were before the first change.
public final class Tuner {
    struct Before: Codable, Equatable { let value: Value? }
    private let preferences: Preferences
    private let save: (Data) -> Void
    private var before: [String: Before]
    public private(set) var waiting: Set<Restart> = []

    public init(_ preferences: Preferences, saved: Data?, save: @escaping (Data) -> Void) {
        self.preferences = preferences
        self.save = save
        before = saved.flatMap { try? JSONDecoder().decode([String: Before].self, from: $0) } ?? [:]
    }

    /// How many settings are not as they were.
    public var changed: Int { before.count }

    public func isOn(_ t: Tweak) -> Bool {
        guard case .toggle(let standard) = t.kind else { return false }
        return preferences.read(t.domain, t.key)?.truth ?? standard
    }

    /// nil when the value is none of the offered ones.
    public func option(_ t: Tweak) -> Option? {
        guard case .choice(let all) = t.kind else { return nil }
        guard let now = preferences.read(t.domain, t.key) else { return all.first { $0.value == nil } }
        return all.first { $0.value?.same(as: now) ?? false }
    }

    @discardableResult public func set(_ t: Tweak, on: Bool) -> Bool { write(t, .bool(on)) }
    @discardableResult public func set(_ t: Tweak, _ o: Option) -> Bool { write(t, o.value) }

    private func write(_ t: Tweak, _ v: Value?) -> Bool {
        let old = preferences.read(t.domain, t.key)
        guard preferences.write(t.domain, t.key, v) else { return false }
        if before[t.id] == nil { before[t.id] = Before(value: old) }
        if same(before[t.id]!.value, v, t) { before[t.id] = nil }
        waiting.insert(t.restart)
        persist()
        return true
    }

    /// Nothing set and the standard value do the same.
    private func same(_ a: Value?, _ b: Value?, _ t: Tweak) -> Bool {
        if case .toggle(let standard) = t.kind { return (a?.truth ?? standard) == (b?.truth ?? standard) }
        guard let a, let b else { return a == nil && b == nil }
        return a.same(as: b)
    }

    /// Everything as it was before FineTune. What cannot be written stays remembered.
    public func undo(_ all: [Tweak] = Tweaks.all) {
        for t in all {
            guard let b = before[t.id], preferences.write(t.domain, t.key, b.value) else { continue }
            before[t.id] = nil
            waiting.insert(t.restart)
        }
        persist()
    }

    public func restarted(_ r: Restart) { waiting.remove(r) }
    private func persist() { if let d = try? JSONEncoder().encode(before) { save(d) } }
}
