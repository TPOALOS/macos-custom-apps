import Foundation

/// Bytes an interface has received and sent.
public struct Counter: Equatable, Sendable {
    public var down: UInt64, up: UInt64
    public init(down: UInt64, up: UInt64) {
        self.down = down
        self.up = up
    }
}

public enum Traffic {
    /// Ethernet and Wi-Fi only: what goes through a VPN tunnel also goes through one of these and would count twice.
    public static func counts(_ name: String) -> Bool {
        name.hasPrefix("en") && name.count > 2 && name.dropFirst(2).allSatisfy(\.isNumber)
    }

    /// Recent versions of macOS give apps only the lower 32 bits, so a counter starts again at 4 GiB. Any other step back is a reset.
    static func step(_ old: UInt64, _ new: UInt64) -> UInt64 {
        if new >= old { return new - old }
        let wrap = UInt64(1) << 32
        guard old < wrap, old - new > wrap / 2 else { return 0 }
        return new + wrap - old
    }

    /// Interfaces that were not there before do not count: their old total is not traffic of now.
    public static func between(_ old: [String: Counter], _ new: [String: Counter]) -> Counter {
        var sum = Counter(down: 0, up: 0)
        for (name, n) in new {
            guard let o = old[name] else { continue }
            sum.down += step(o.down, n.down)
            sum.up += step(o.up, n.up)
        }
        return sum
    }

    public static func rate(_ bytes: UInt64, over seconds: Double) -> Double { seconds > 0 ? Double(bytes) / seconds : 0 }

    /// 1000 bytes are a KB, as in Finder and Activity Monitor. As bits: Kb, Mb and Gb, as internet providers count.
    public static func text(_ bytes: Double, bits: Bool = false) -> String {
        var v = max(0, bytes) * (bits ? 8 : 1) / 1000
        for unit in bits ? ["Kb", "Mb", "Gb"] : ["KB", "MB", "GB"] {
            if v < 999.5 || unit.hasPrefix("G") {
                let digits = unit.hasPrefix("K") || v >= 99.95 ? 0 : 1
                return String(format: "%.\(digits)f %@", locale: Locale(identifier: "en_US_POSIX"), v, unit)
            }
            v /= 1000
        }
        return ""
    }

    /// The longest text there can be: the place in the menu bar is made for it, so that nothing moves.
    public static func widest(bits: Bool) -> [String] { (bits ? ["Kb", "Mb", "Gb"] : ["KB", "MB", "GB"]).flatMap { ["888 \($0)", "88.8 \($0)"] } }
}
