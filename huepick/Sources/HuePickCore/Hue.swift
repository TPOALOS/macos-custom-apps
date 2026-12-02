import Foundation

/// A colour in sRGB, 0 to 255.
public struct Hue: Equatable, Hashable, Codable, Sendable {
    public let r: Int, g: Int, b: Int
    public init(r: Int, g: Int, b: Int) {
        (self.r, self.g, self.b) = (min(255, max(0, r)), min(255, max(0, g)), min(255, max(0, b)))
    }

    /// From 0...1, as colour pickers give it. Values outside sRGB are cut.
    public init(red: Double, green: Double, blue: Double) {
        func f(_ v: Double) -> Int { v.isFinite ? Int((min(1, max(0, v)) * 255).rounded()) : 0 }
        self.init(r: f(red), g: f(green), b: f(blue))
    }

    public var hex: String { String(format: "#%02X%02X%02X", r, g, b) }
    public var rgb: String { "rgb(\(r), \(g), \(b))" }

    public var hsl: String {
        let (x, y, z) = (Double(r) / 255, Double(g) / 255, Double(b) / 255)
        let hi = max(x, y, z), lo = min(x, y, z), d = hi - lo, l = (hi + lo) / 2
        var h = 0.0, s = 0.0
        if d > 0 {
            s = d / (1 - abs(2 * l - 1))
            h = hi == x ? (y - z) / d : hi == y ? (z - x) / d + 2 : (x - y) / d + 4
            h = (h * 60 + 360).truncatingRemainder(dividingBy: 360)
        }
        return "hsl(\(Int(h.rounded()) % 360), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
    }

    public var swiftUI: String {
        func f(_ v: Int) -> String { String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), Double(v) / 255) }
        return "Color(red: \(f(r)), green: \(f(g)), blue: \(f(b)))"
    }

    /// Relative luminance as WCAG 2 defines it.
    public var luminance: Double {
        func f(_ v: Int) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    public func contrast(with o: Hue) -> Double {
        (max(luminance, o.luminance) + 0.05) / (min(luminance, o.luminance) + 0.05)
    }

    /// The ratio is cut, not rounded, so that 4.49 never reads as a pass.
    public func contrastText(with o: Hue) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), (contrast(with: o) * 10 + 1e-9).rounded(.down) / 10)
    }

    public static let white = Hue(r: 255, g: 255, b: 255)
    public static let black = Hue(r: 0, g: 0, b: 0)
}

public enum Format: String, CaseIterable, Sendable {
    case hex, rgb, hsl, swiftUI
    public var title: String { ["hex": "Hex", "rgb": "RGB", "hsl": "HSL", "swiftUI": "SwiftUI"][rawValue]! }
    /// A hex colour can be written in small letters, or bare, without the #.
    public func text(_ h: Hue, lowercase: Bool = false, bare: Bool = false) -> String {
        switch self {
        case .hex: String((lowercase ? h.hex.lowercased() : h.hex).dropFirst(bare ? 1 : 0))
        case .rgb: h.rgb
        case .hsl: h.hsl
        case .swiftUI: h.swiftUI
        }
    }
}

/// The last colours that were picked, the newest first.
public struct Palette: Equatable, Sendable {
    public static let capacities = [6, 12, 24]
    public private(set) var colours: [Hue]
    public var capacity: Int { didSet { colours = Array(colours.prefix(capacity)) } }
    public init(_ colours: [Hue] = [], capacity: Int = 12) {
        self.capacity = max(1, capacity)
        self.colours = Array(colours.prefix(self.capacity))
    }
    public mutating func add(_ h: Hue) {
        colours.removeAll { $0 == h }
        colours = Array(([h] + colours).prefix(capacity))
    }
}
