import Foundation

/// A colour in sRGB, 0 to 1.
public struct RGB: Codable, Hashable, Sendable {
    public let r: Double, g: Double, b: Double
    public init(_ r: Double, _ g: Double, _ b: Double) {
        (self.r, self.g, self.b) = (min(1, max(0, r)), min(1, max(0, g)), min(1, max(0, b)))
    }

    public init(hex: UInt32) {
        self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255)
    }

    public var hex: String { String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }

    /// Relative luminance as WCAG 2 defines it.
    public var luminance: Double {
        func f(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
    }

    public func contrast(_ o: RGB) -> Double { (max(luminance, o.luminance) + 0.05) / (min(luminance, o.luminance) + 0.05) }

    public func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t) }

    // HSL, for colours that keep their hue while their lightness changes
    public var hsl: (h: Double, s: Double, l: Double) {
        let hi = max(r, g, b), lo = min(r, g, b), l = (hi + lo) / 2, d = hi - lo
        guard d > 0 else { return (0, 0, l) }
        let s = d / (1 - abs(2 * l - 1))
        var h = hi == r ? (g - b) / d : hi == g ? (b - r) / d + 2 : (r - g) / d + 4
        h = (h * 60 + 360).truncatingRemainder(dividingBy: 360)
        return (h, s, l)
    }

    public init(h: Double, s: Double, l: Double) {
        let c = (1 - abs(2 * l - 1)) * s, x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1)), m = l - c / 2
        let (r, g, b): (Double, Double, Double)
        switch Int(h / 60) % 6 {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        self.init(r + m, g + m, b + m)
    }

    public static let white = RGB(1, 1, 1), black = RGB(0, 0, 0)
}

/// The letters of the widgets.
public enum Typeface: String, Sendable { case rounded, plain, serif, mono }

/// The card behind each widget.
public enum CardStyle: String, CaseIterable, Sendable {
    case glass, tinted, outline, clear
    public var title: String { ["glass": "Glass", "tinted": "Tinted", "outline": "Outline", "clear": "No card"][rawValue]! }
}

/// A look for the whole Mac: wallpaper colours, light or dark, the accent of macOS, the colours of the Terminal and the
/// design of the widgets. One colour leads; a second one, often of a neighbouring hue, gives depth.
public struct Look: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let dark: Bool
    /// From the top of the wallpaper to its bottom.
    public let sky: [RGB]
    /// The leading colour: the light on the wallpaper, highlights of the widgets, the cursor.
    public let accent: RGB
    /// The second colour; the same as the first for a look of one colour.
    public let accent2: RGB
    /// The accent of macOS: -1 graphite, 0 red, 1 orange, 2 yellow, 3 green, 4 blue, 5 purple, 6 pink.
    public let systemAccent: Int
    public let typeface: Typeface
    public let card: CardStyle
    /// The weight of the clock: 0 thin, 1 light, 2 regular, 3 medium.
    public let weight: Int
    public let backdrop: Backdrop
    /// Where the widgets go when they are lined up by the look.
    public let spot: Spot

    public init(_ id: String, _ name: String, dark: Bool, sky: [UInt32], accent: UInt32, second: UInt32? = nil, systemAccent: Int,
                type: Typeface = .rounded, card: CardStyle = .glass, weight: Int = 1, backdrop: Backdrop = .glow, spot: Spot = .left) {
        (self.id, self.name, self.dark, self.sky, self.accent, self.systemAccent) = (id, name, dark, sky.map { RGB(hex: $0) }, RGB(hex: accent), systemAccent)
        accent2 = RGB(hex: second ?? accent)
        (self.typeface, self.card, self.weight, self.backdrop, self.spot) = (type, card, weight, backdrop, spot)
    }

    public var oneColour: Bool { accent == accent2 }

    /// The background of the Terminal: the darkest colour of a dark look, the lightest of a light one.
    public var background: RGB { dark ? sky.min { $0.luminance < $1.luminance }! : sky.max { $0.luminance < $1.luminance }! }

    /// The text: nearly white or nearly black, tinted with the look, and always very easy to read (7:1 or more).
    public var text: RGB {
        var t = (dark ? RGB(0.92, 0.92, 0.92) : RGB(0.13, 0.13, 0.13)).mix(accent, 0.08)
        while t.contrast(background) < 7 { t = t.mix(dark ? .white : .black, 0.2) }
        return t
    }

    /// The 16 colours of a terminal: black, red, green, yellow, blue, magenta, cyan, white, then the bright ones.
    /// Each keeps its usual hue, is tinted a little towards the look, and stays readable on the background (3.5:1 or more).
    public var ansi: [RGB] {
        let hues: [Double] = [0, 140, 45, 215, 300, 185]
        let tint = accent
        func readable(_ c: RGB, _ min: Double) -> RGB {
            var c = c
            var steps = 0
            while c.contrast(background) < min && steps < 40 {
                var (h, s, l) = c.hsl
                l = dark ? Swift.min(0.97, l + 0.02) : Swift.max(0.03, l - 0.02)
                s = Swift.max(0, s - 0.005)
                c = RGB(h: h, s: s, l: l)
                steps += 1
            }
            return c
        }
        let normal = hues.map { h in readable(RGB(h: h, s: dark ? 0.55 : 0.62, l: dark ? 0.66 : 0.40).mix(tint, 0.12), 3.5) }
        let bright = hues.map { h in readable(RGB(h: h, s: dark ? 0.62 : 0.68, l: dark ? 0.76 : 0.32).mix(tint, 0.10), 4.5) }
        let black = background.mix(dark ? .white : .black, dark ? 0.18 : 0.75)
        let grey = readable(background.mix(dark ? .white : .black, 0.45), 3.0)
        let white = text.mix(background, 0.18)
        return [black] + normal + [white, grey] + bright + [text]
    }

    public static let all = [
        // dark
        Look("midnight", "Midnight", dark: true, sky: [0x1B2340, 0x0B1020], accent: 0x7AA2F7, second: 0xBB9AF7, systemAccent: 4, type: .rounded, card: .glass, weight: 0, backdrop: .glow),
        Look("graphite", "Graphite", dark: true, sky: [0x2A2A2D, 0x121214], accent: 0xB9BDC4, systemAccent: -1, type: .plain, card: .tinted, weight: 1, backdrop: .plain, spot: .centre),
        Look("mono", "Mono", dark: true, sky: [0x1C1C1C, 0x050505], accent: 0xEDEDED, systemAccent: -1, type: .mono, card: .outline, weight: 2, backdrop: .lines, spot: .centre),
        Look("forest", "Forest", dark: true, sky: [0x1F3A2C, 0x0D1A13], accent: 0x8FD19E, second: 0xE6D3A3, systemAccent: 3, type: .serif, card: .tinted, weight: 1, backdrop: .lines),
        Look("ocean", "Ocean", dark: true, sky: [0x0F3A4A, 0x061820], accent: 0x6FD3E0, second: 0x7AA2F7, systemAccent: 4, type: .rounded, card: .glass, weight: 0, backdrop: .waves),
        Look("aurora", "Aurora", dark: true, sky: [0x10202A, 0x06090F], accent: 0x5EEAD4, second: 0xA78BFA, systemAccent: 5, type: .rounded, card: .glass, weight: 0, backdrop: .orbs, spot: .bottom),
        Look("fjord", "Fjord", dark: true, sky: [0x2B3440, 0x151A21], accent: 0xA3BFD9, second: 0xD8DEE9, systemAccent: 4, type: .plain, card: .outline, weight: 1, backdrop: .waves, spot: .centre),
        Look("rose", "Ros\u{e9}", dark: true, sky: [0x3A1E3A, 0x170E19], accent: 0xF2A7C3, second: 0xC9A7F2, systemAccent: 6, type: .rounded, card: .glass, weight: 1, backdrop: .orbs, spot: .bottom),
        Look("sunset", "Sunset", dark: true, sky: [0x2D1B3D, 0x120A1C], accent: 0xFF9E64, second: 0xF7768E, systemAccent: 1, type: .rounded, card: .glass, weight: 1, backdrop: .glow),
        Look("ember", "Ember", dark: true, sky: [0x3A2218, 0x140C09], accent: 0xF0A868, second: 0xE86F5C, systemAccent: 1, type: .plain, card: .tinted, weight: 2, backdrop: .glow),
        Look("espresso", "Espresso", dark: true, sky: [0x2B1D16, 0x120C09], accent: 0xD9B38C, second: 0xF2E6D8, systemAccent: 1, type: .serif, card: .tinted, weight: 1, backdrop: .plain),
        // light
        Look("paper", "Paper", dark: false, sky: [0xF7F7F5, 0xE4E4E0], accent: 0x55595F, systemAccent: -1, type: .plain, card: .outline, weight: 1, backdrop: .plain, spot: .centre),
        Look("dune", "Dune", dark: false, sky: [0xF3E9DC, 0xDCC6A8], accent: 0x9A5F2B, second: 0x5E7045, systemAccent: 1, type: .serif, card: .tinted, weight: 1, backdrop: .waves),
        Look("sakura", "Sakura", dark: false, sky: [0xFBEFF2, 0xF2D5DD], accent: 0xB8476E, second: 0x4F7A4A, systemAccent: 6, type: .rounded, card: .tinted, weight: 1, backdrop: .orbs, spot: .bottom),
        Look("matcha", "Matcha", dark: false, sky: [0xEEF3E6, 0xD5E2C3], accent: 0x4A7339, second: 0x8A5A2B, systemAccent: 3, type: .serif, card: .tinted, weight: 2, backdrop: .lines),
        Look("arctic", "Arctic", dark: false, sky: [0xEEF4F8, 0xD6E3EC], accent: 0x2F6BA8, second: 0x2F7F78, systemAccent: 4, type: .plain, card: .glass, weight: 0, backdrop: .glow, spot: .centre),
        Look("lavender", "Lavender", dark: false, sky: [0xF2EEF9, 0xDCD3EE], accent: 0x6A4BAE, second: 0xA04A78, systemAccent: 5, type: .rounded, card: .tinted, weight: 1, backdrop: .orbs, spot: .bottom),
    ]

    public static func find(_ id: String) -> Look? { all.first { $0.id == id } }
}

/// Wallpaper patterns.
/// Where the widgets are lined up: a column at the top left, a row across the upper middle, or a row above the Dock.
/// Never the right side, where macOS puts the icons of the desktop.
public enum Spot: String, CaseIterable, Sendable {
    case left, centre, bottom
    public var title: String { ["left": "Left", "centre": "Middle", "bottom": "Bottom"][rawValue]! }
}

/// The widgets on a grid of square units, so they are always in proportion to each other and to the screen.
public enum WidgetLayout {
    /// Width and height in units.
    public static let units: [String: (w: Int, h: Int)] = ["clock": (2, 1), "calendar": (2, 2), "battery": (1, 1), "system": (1, 1)]
    public static let order = ["clock", "calendar", "battery", "system"]

    /// One unit: about an eighth of the screen, larger or smaller as chosen.
    public static func unit(_ screen: CGRect, size: Double = 1) -> CGFloat {
        (min(210, max(110, min(screen.width, screen.height) * 0.13)) * size).rounded()
    }
    public static func gap(_ u: CGFloat) -> CGFloat { (u * 0.1).rounded() }
    public static func size(_ kind: String, _ u: CGFloat) -> CGSize {
        let (w, h) = units[kind] ?? (1, 1), g = gap(u)
        return CGSize(width: CGFloat(w) * u + CGFloat(w - 1) * g, height: CGFloat(h) * u + CGFloat(h - 1) * g)
    }

    /// Frames in screen points (y grows upwards, as AppKit counts) for the widgets that are on.
    public static func frames(_ kinds: [String], in screen: CGRect, spot: Spot, unit u: CGFloat) -> [String: CGRect] {
        let g = gap(u), margin = (u * 0.28).rounded()
        let on = order.filter(kinds.contains)
        let wide = on.filter { units[$0]!.w == 2 }, small = on.filter { units[$0]!.w == 1 }
        var out: [String: CGRect] = [:]
        switch spot {
        case .left:
            // one column two units wide; the small ones side by side
            var top = screen.maxY - margin
            let x = screen.minX + margin
            for k in wide {
                let s = size(k, u)
                out[k] = CGRect(x: x, y: top - s.height, width: s.width, height: s.height)
                top -= s.height + g
            }
            for (i, k) in small.enumerated() {
                if i % 2 == 0, i > 0 { top -= u + g }
                out[k] = CGRect(x: x + CGFloat(i % 2) * (u + g), y: top - u, width: u, height: u)
            }
        case .centre, .bottom:
            // one row, the small ones stacked; centred, at the top third or just above the Dock
            var blocks: [(keys: [String], w: CGFloat, h: CGFloat)] = wide.map { ([$0], size($0, u).width, size($0, u).height) }
            if !small.isEmpty { blocks.append((small, u, CGFloat(small.count) * u + CGFloat(small.count - 1) * g)) }
            let width = blocks.reduce(0) { $0 + $1.w } + CGFloat(max(0, blocks.count - 1)) * g
            let tallest = blocks.map(\.h).max() ?? 0
            var x = (screen.midX - width / 2).rounded()
            let top = spot == .centre ? screen.maxY - screen.height * 0.16 : screen.minY + margin + tallest
            for b in blocks {
                // the middle row hangs from one line; the bottom row stands on one
                var y = spot == .centre ? top - b.h : top - tallest
                for k in b.keys {
                    let s = size(k, u)
                    out[k] = CGRect(x: x, y: y + (b.keys.count > 1 ? b.h - s.height : 0), width: s.width, height: s.height)
                    y -= s.height + g
                    if b.keys.count > 1 { out[k]!.origin.y = (spot == .centre ? top : top - tallest + b.h) - CGFloat(b.keys.firstIndex(of: k)! + 1) * u - CGFloat(b.keys.firstIndex(of: k)!) * g }
                }
                x += b.w + g
            }
        }
        return out
    }
}

public enum Backdrop: String, CaseIterable, Sendable {
    case glow, waves, lines, orbs, plain
    public var title: String { ["glow": "Glow", "waves": "Waves", "lines": "Lines", "orbs": "Orbs", "plain": "Plain"][rawValue]! }
}

/// A small, repeatable random number generator, so that a wallpaper looks the same every time it is made.
public struct Seeded: RandomNumberGenerator {
    private var state: UInt64
    public init(_ seed: String) { state = seed.utf8.reduce(1_469_598_103_934_665_603) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 } | 1 }
    public mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// How the Mac looked before the first look was applied, so that Undo can bring it back.
public struct Before: Codable, Equatable, Sendable {
    public struct Wallpaper: Codable, Equatable, Sendable {
        public let screen: String
        public let url: String
        public init(screen: String, url: String) { (self.screen, self.url) = (screen, url) }
    }

    public var wallpapers: [Wallpaper]?
    public var dark: Bool?
    /// A value that may have been unset: JSON cannot keep "set to nothing" apart from "not saved" otherwise.
    public struct Saved: Codable, Equatable, Sendable {
        public let value: Int?
        public init(_ value: Int?) { self.value = value }
    }

    /// value nil: the accent was not set, which macOS shows as multicolour.
    public var accent: Saved?
    public var terminal: [String]?
    public var dock: [String: Bool?]?
    /// Folders that were given the colour of a look: their own icon comes back on Undo.
    public var folders: [String]?
    public init() {}

    /// Kept only once: a second look must not forget how the Mac was before the first.
    public func merged(with newer: Before) -> Before {
        var b = self
        b.wallpapers = wallpapers ?? newer.wallpapers
        b.dark = dark ?? newer.dark
        b.accent = accent ?? newer.accent
        b.terminal = terminal ?? newer.terminal
        b.dock = dock ?? newer.dock
        if folders != nil || newer.folders != nil { b.folders = Array(Set((folders ?? []) + (newer.folders ?? []))).sorted() }
        return b
    }
}
