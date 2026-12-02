import Foundation

/// Which apps are on. All of them, until one is turned off.
public struct Choice {
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }

    private func key(_ id: String) -> String { "on.\(id)" }
    public func isOn(_ id: String) -> Bool { defaults.object(forKey: key(id)) == nil || defaults.bool(forKey: key(id)) }
    public func set(_ on: Bool, _ id: String) { defaults.set(on, forKey: key(id)) }

    /// True once.
    public func isFirstStart() -> Bool {
        defer { defaults.set(true, forKey: "started") }
        return !defaults.bool(forKey: "started")
    }
}

/// Where the cells of the icon are, in a square of 1: the middle one first.
public enum Comb {
    public static func centres(distance: Double) -> [(x: Double, y: Double)] {
        [(0.5, 0.5)] + (0..<6).map { i in
            let a = Double(i) * .pi / 3
            return (0.5 + distance * cos(a), 0.5 + distance * sin(a))
        }
    }
}
