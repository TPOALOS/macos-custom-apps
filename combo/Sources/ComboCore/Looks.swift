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

    /// The nearest of the 256 colours every terminal knows: Terminal draws no others.
    public var xterm256: Int {
        let steps: [Double] = [0, 95, 135, 175, 215, 255].map { $0 / 255 }
        func near(_ v: Double) -> Int { steps.indices.min { abs(steps[$0] - v) < abs(steps[$1] - v) }! }
        let (ri, gi, bi) = (near(r), near(g), near(b))
        let cube = RGB(steps[ri], steps[gi], steps[bi])
        let level = Swift.max(0, Swift.min(23, Int((((r + g + b) / 3 * 255) - 8) / 10 + 0.5)))
        let grey = RGB(Double(8 + level * 10) / 255, Double(8 + level * 10) / 255, Double(8 + level * 10) / 255)
        func distance(_ o: RGB) -> Double { pow(o.r - r, 2) + pow(o.g - g, 2) + pow(o.b - b, 2) }
        return distance(grey) < distance(cube) ? 232 + level : 16 + 36 * ri + 6 * gi + bi
    }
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
        Look("midnight", "Midnight", dark: true, sky: [0x1E2A55, 0x111734, 0x080B18], accent: 0x7AA2F7, second: 0xBB9AF7, systemAccent: 4, type: .rounded, card: .glass, weight: 0, backdrop: .glow),
        Look("nebula", "Nebula", dark: true, sky: [0x26154A, 0x140B2C, 0x070414], accent: 0xE27CFF, second: 0x6C8CFF, systemAccent: 5, type: .rounded, card: .glass, weight: 0, backdrop: .silk, spot: .bottom),
        Look("abyss", "Abyss", dark: true, sky: [0x07343F, 0x041D26, 0x020A0F], accent: 0x3FE0C5, second: 0x2E8BFF, systemAccent: 4, type: .plain, card: .glass, weight: 0, backdrop: .silk, spot: .centre),
        Look("aurora", "Aurora", dark: true, sky: [0x0E2A33, 0x0A1520, 0x05070D], accent: 0x5EEAD4, second: 0xA78BFA, systemAccent: 5, type: .rounded, card: .glass, weight: 0, backdrop: .orbs, spot: .bottom),
        Look("canyon", "Canyon", dark: true, sky: [0x3D2030, 0x22121C, 0x0E080C], accent: 0xFF8A5B, second: 0xFFC46B, systemAccent: 1, type: .rounded, card: .glass, weight: 1, backdrop: .dunes, spot: .left),
        Look("sunset", "Sunset", dark: true, sky: [0x3A1E4A, 0x231236, 0x0F0819], accent: 0xFF9E64, second: 0xF7768E, systemAccent: 1, type: .rounded, card: .glass, weight: 1, backdrop: .glow),
        Look("noir", "Noir", dark: true, sky: [0x1A191C, 0x0C0B0D, 0x040405], accent: 0xD8B86A, systemAccent: 2, type: .serif, card: .outline, weight: 0, backdrop: .rings, spot: .centre),
        Look("graphite", "Graphite", dark: true, sky: [0x303135, 0x1A1B1E, 0x0E0E10], accent: 0xB9BDC4, systemAccent: -1, type: .plain, card: .tinted, weight: 1, backdrop: .plain, spot: .centre),
        Look("mono", "Mono", dark: true, sky: [0x1E1E1E, 0x0E0E0E, 0x050505], accent: 0xEDEDED, systemAccent: -1, type: .mono, card: .outline, weight: 2, backdrop: .lines, spot: .centre),
        Look("ocean", "Ocean", dark: true, sky: [0x0E4558, 0x082A38, 0x041219], accent: 0x6FD3E0, second: 0x7AA2F7, systemAccent: 4, type: .rounded, card: .glass, weight: 0, backdrop: .waves),
        Look("forest", "Forest", dark: true, sky: [0x234634, 0x12271C, 0x08120D], accent: 0x8FD19E, second: 0xE6D3A3, systemAccent: 3, type: .serif, card: .tinted, weight: 1, backdrop: .lines),
        Look("fjord", "Fjord", dark: true, sky: [0x36424F, 0x1E2530, 0x11151B], accent: 0xA3BFD9, second: 0xD8DEE9, systemAccent: 4, type: .plain, card: .outline, weight: 1, backdrop: .waves, spot: .centre),
        Look("rose", "Ros\u{e9}", dark: true, sky: [0x46223F, 0x241228, 0x110A14], accent: 0xF2A7C3, second: 0xC9A7F2, systemAccent: 6, type: .rounded, card: .glass, weight: 1, backdrop: .silk, spot: .bottom),
        Look("dusk", "Dusk", dark: true, sky: [0x2E2648, 0x19142C, 0x0B0915], accent: 0xD7B4FF, second: 0xFFC58F, systemAccent: 5, type: .rounded, card: .glass, weight: 0, backdrop: .mesh),
        Look("ember", "Ember", dark: true, sky: [0x40251A, 0x24140E, 0x110A07], accent: 0xF0A868, second: 0xE86F5C, systemAccent: 1, type: .plain, card: .tinted, weight: 2, backdrop: .dunes),
        Look("espresso", "Espresso", dark: true, sky: [0x2F2018, 0x1C130E, 0x0D0907], accent: 0xD9B38C, second: 0xF2E6D8, systemAccent: 1, type: .serif, card: .tinted, weight: 1, backdrop: .plain),
        Look("ink", "Ink", dark: true, sky: [0x122030, 0x0A121B, 0x04070B], accent: 0x9CC9FF, systemAccent: 4, type: .mono, card: .outline, weight: 1, backdrop: .rings, spot: .centre),
        Look("moss", "Moss", dark: true, sky: [0x283020, 0x161B11, 0x0A0C07], accent: 0xC5D86D, second: 0x8FB996, systemAccent: 3, type: .serif, card: .tinted, weight: 1, backdrop: .rings, spot: .bottom),
        // light
        Look("paper", "Paper", dark: false, sky: [0xFAFAF8, 0xEFEFEB, 0xE2E2DD], accent: 0x55595F, systemAccent: -1, type: .plain, card: .outline, weight: 1, backdrop: .plain, spot: .centre),
        Look("cloud", "Cloud", dark: false, sky: [0xF8FAFF, 0xEAF0FB, 0xD9E3F5], accent: 0x3366CC, second: 0x8A5CD6, systemAccent: 4, type: .plain, card: .glass, weight: 0, backdrop: .silk, spot: .centre),
        Look("breeze", "Breeze", dark: false, sky: [0xF3FAFF, 0xDDEFFC, 0xC6E2F6], accent: 0x1F6FB2, second: 0xA44E1C, systemAccent: 4, type: .rounded, card: .glass, weight: 0, backdrop: .glow, spot: .bottom),
        Look("peach", "Peach", dark: false, sky: [0xFFF5EE, 0xFDE3D2, 0xF5CBB2], accent: 0xC2562F, second: 0x8E4A9E, systemAccent: 1, type: .rounded, card: .tinted, weight: 1, backdrop: .dunes, spot: .left),
        Look("dune", "Dune", dark: false, sky: [0xF7EEE2, 0xEBDCC6, 0xDCC5A6], accent: 0x9A5F2B, second: 0x5E7045, systemAccent: 1, type: .serif, card: .tinted, weight: 1, backdrop: .waves),
        Look("sakura", "Sakura", dark: false, sky: [0xFFF3F6, 0xF8E1E8, 0xF0D0DA], accent: 0xB8476E, second: 0x4F7A4A, systemAccent: 6, type: .rounded, card: .tinted, weight: 1, backdrop: .orbs, spot: .bottom),
        Look("lavender", "Lavender", dark: false, sky: [0xF6F2FC, 0xE8E0F5, 0xD8CDEE], accent: 0x6A4BAE, second: 0xA04A78, systemAccent: 5, type: .rounded, card: .tinted, weight: 1, backdrop: .silk, spot: .bottom),
        Look("matcha", "Matcha", dark: false, sky: [0xF2F6EA, 0xE3ECD6, 0xD1DFBF], accent: 0x4A7339, second: 0x8A5A2B, systemAccent: 3, type: .serif, card: .tinted, weight: 2, backdrop: .lines),
        Look("sage", "Sage", dark: false, sky: [0xF4F6F0, 0xE4EADD, 0xCFD9C5], accent: 0x4E6B4A, second: 0x7A5A30, systemAccent: 3, type: .serif, card: .outline, weight: 1, backdrop: .dunes, spot: .centre),
        Look("arctic", "Arctic", dark: false, sky: [0xF2F7FA, 0xE2ECF2, 0xD0DFE9], accent: 0x2F6BA8, second: 0x2F7F78, systemAccent: 4, type: .plain, card: .glass, weight: 0, backdrop: .waves, spot: .centre),
        Look("ivory", "Ivory", dark: false, sky: [0xFCFAF4, 0xF3EDE1, 0xE7DECD], accent: 0x7A5C3E, systemAccent: 1, type: .serif, card: .outline, weight: 0, backdrop: .rings, spot: .centre),
        Look("coral", "Coral", dark: false, sky: [0xFFF4EF, 0xFCE3DA, 0xF4CFC3], accent: 0xB4473A, second: 0x2F6F73, systemAccent: 0, type: .rounded, card: .tinted, weight: 1, backdrop: .mesh),
        Look("mint", "Mint", dark: false, sky: [0xF1FAF6, 0xDFF2EA, 0xC9E6DA], accent: 0x1F7A5C, second: 0x3E5FA8, systemAccent: 3, type: .plain, card: .glass, weight: 0, backdrop: .mesh, spot: .bottom),
    ]

    public static func find(_ id: String) -> Look? { all.first { $0.id == id } }

    /// A zsh prompt in the colours of the look: the folder, the Git branch and an arrow.
    public var zshPrompt: String {
        let a = accent.xterm256, b = accent2.xterm256 == accent.xterm256 ? ansi[8].xterm256 : accent2.xterm256
        return """
        # The prompt of the look \(name), made by Combo. Undo the look in Combo, or delete this file, to go back.
        autoload -Uz vcs_info add-zsh-hook
        add-zsh-hook precmd vcs_info
        zstyle ':vcs_info:git:*' formats ' %F{\(b)}%b%f'
        setopt prompt_subst
        PROMPT='%F{\(a)}%1~%f${vcs_info_msg_0_} %F{\(b)}\u{276F}%f '

        """
    }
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
    public static let units: [String: (w: Int, h: Int)] = ["clock": (2, 1), "calendar": (2, 2), "lessons": (2, 1), "world": (2, 1), "note": (2, 1),
                                                          "battery": (1, 1), "system": (1, 1), "study": (1, 1), "countdown": (1, 1), "progress": (1, 1)]
    public static let order = ["clock", "calendar", "lessons", "world", "note", "study", "countdown", "battery", "system", "progress"]

    /// One unit: about an eighth of the screen, larger or smaller as chosen.
    public static func unit(_ screen: CGRect, size: Double = 1) -> CGFloat {
        (min(210, max(110, min(screen.width, screen.height) * 0.13)) * size).rounded()
    }
    public static func gap(_ u: CGFloat) -> CGFloat { (u * 0.1).rounded() }
    public static func size(_ kind: String, _ u: CGFloat) -> CGSize {
        let (w, h) = units[kind] ?? (1, 1), g = gap(u)
        return CGSize(width: CGFloat(w) * u + CGFloat(w - 1) * g, height: CGFloat(h) * u + CGFloat(h - 1) * g)
    }

    /// Widgets that move together: one wide widget, or two small ones side by side (in a column) or one above the other (in a row).
    struct Block {
        var members: [(key: String, x: CGFloat, y: CGFloat)]      // from the top left of the block, y downwards
        var w: CGFloat, h: CGFloat
    }

    static func blocks(_ kinds: [String], u: CGFloat, sideBySide: Bool) -> [Block] {
        let g = gap(u)
        let on = order.filter(kinds.contains)
        var out = on.filter { units[$0]!.w == 2 }.map { k in Block(members: [(k, 0, 0)], w: size(k, u).width, h: size(k, u).height) }
        let small = on.filter { units[$0]!.w == 1 }
        for i in stride(from: 0, to: small.count, by: 2) {
            let pair = Array(small[i..<min(i + 2, small.count)])
            if sideBySide {
                out.append(Block(members: pair.enumerated().map { ($1, CGFloat($0) * (u + g), 0) }, w: CGFloat(pair.count) * u + CGFloat(pair.count - 1) * g, h: u))
            } else {
                out.append(Block(members: pair.enumerated().map { ($1, 0, CGFloat($0) * (u + g)) }, w: u, h: CGFloat(pair.count) * u + CGFloat(pair.count - 1) * g))
            }
        }
        return out
    }

    /// Frames in screen points (y grows upwards, as AppKit counts) for the widgets that are on.
    public static func frames(_ kinds: [String], in screen: CGRect, spot: Spot, unit u: CGFloat) -> [String: CGRect] {
        let g = gap(u), margin = (u * 0.28).rounded()
        var out: [String: CGRect] = [:]
        func put(_ b: Block, left: CGFloat, top: CGFloat) {
            for m in b.members {
                let s = size(m.key, u)
                out[m.key] = CGRect(x: left + m.x, y: top - m.y - s.height, width: s.width, height: s.height)
            }
        }
        switch spot {
        case .left:
            // columns two units wide from the top left; a new column when the screen ends
            let start = screen.maxY - margin
            var x = screen.minX + margin, top = start
            for b in blocks(kinds, u: u, sideBySide: true) {
                if top - b.h < screen.minY + margin, top < start {
                    x += 2 * u + 2 * g
                    top = start
                }
                put(b, left: x, top: top)
                top -= b.h + g
            }
        case .centre, .bottom:
            // rows, centred, kept off the right side where the icons are; a new row when one is full
            let room = screen.width - 2 * (margin + u)
            var rows: [[Block]] = [[]]
            for b in blocks(kinds, u: u, sideBySide: false) {
                let used = rows[rows.count - 1].reduce(0) { $0 + $1.w + g }
                if !rows[rows.count - 1].isEmpty, used + b.w > room { rows.append([]) }
                rows[rows.count - 1].append(b)
            }
            // the rows together must fit: the middle ones move up, the bottom ones stay on the bottom
            let total = rows.filter { !$0.isEmpty }.map { $0.map(\.h).max()! }.reduce(0) { $0 + $1 + g } - g
            var line = spot == .centre ? min(screen.maxY - margin, max(screen.maxY - (screen.height * 0.16).rounded(), screen.minY + margin + total)) : screen.minY + margin
            for row in rows where !row.isEmpty {
                let width = row.reduce(0) { $0 + $1.w } + CGFloat(row.count - 1) * g
                let height = row.map(\.h).max()!
                var x = (screen.midX - width / 2).rounded()
                for b in row {
                    // the middle rows hang from a line; the bottom rows stand on one
                    put(b, left: x, top: spot == .centre ? line : line + b.h)
                    x += b.w + g
                }
                line += spot == .centre ? -(height + g) : height + g
            }
        }
        return out
    }
}

public enum Backdrop: String, CaseIterable, Sendable {
    case glow, silk, dunes, waves, lines, orbs, mesh, rings, plain
    public var title: String { ["glow": "Glow", "silk": "Silk", "dunes": "Dunes", "waves": "Waves", "lines": "Lines", "orbs": "Orbs", "mesh": "Mesh", "rings": "Rings", "plain": "Plain"][rawValue]! }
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
    /// The line that loads the prompt of the look was added to ~/.zshrc.
    public var prompt: Bool?
    public init() {}

    /// Kept only once: a second look must not forget how the Mac was before the first.
    public func merged(with newer: Before) -> Before {
        var b = self
        b.wallpapers = wallpapers ?? newer.wallpapers
        b.dark = dark ?? newer.dark
        b.accent = accent ?? newer.accent
        b.terminal = terminal ?? newer.terminal
        b.dock = dock ?? newer.dock
        b.prompt = prompt ?? newer.prompt
        if folders != nil || newer.folders != nil { b.folders = Array(Set((folders ?? []) + (newer.folders ?? []))).sorted() }
        return b
    }
}
