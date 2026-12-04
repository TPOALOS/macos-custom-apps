import AppKit
import SwiftUI

/// Quiet colours, the same in every app. Graphite until another one is chosen.
public enum Theme {
    public struct Accent: Identifiable, Sendable {
        public let id: String
        public let name: String
        let light: UInt32, dark: UInt32
    }

    public static let accents = [Accent(id: "graphite", name: "Graphite", light: 0x4A4D52, dark: 0xB9BDC4), Accent(id: "slate", name: "Slate", light: 0x4C6A8C, dark: 0x8FB0D4),
                                 Accent(id: "sage", name: "Sage", light: 0x54795F, dark: 0x9CC4A7), Accent(id: "clay", name: "Clay", light: 0xA0614A, dark: 0xDCA38D),
                                 Accent(id: "plum", name: "Plum", light: 0x74567F, dark: 0xBFA0CB)]
    public static let changed = Notification.Name("TPOALOS.theme")

    /// "look": a colour an app chose for itself, kept as "theme.custom" (0xRRGGBB), for example the accent of a look for the whole Mac.
    static func accent(_ id: String?) -> Accent {
        if id == "look", let hex = UserDefaults.standard.object(forKey: "theme.custom") as? Int {
            return Accent(id: "look", name: "From the look", light: UInt32(hex), dark: UInt32(hex))
        }
        return accents.first { $0.id == id } ?? accents[0]
    }
    static var chosen: Accent { accent(UserDefaults.standard.string(forKey: "theme.accent")) }

    static func rgb(_ hex: UInt32) -> Color { Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static func colour(_ a: Accent, dark: Bool) -> Color { rgb(dark ? a.dark : a.light) }
    static func colour(dark: Bool) -> Color { colour(chosen, dark: dark) }

    /// A little warmer than the grey of the system.
    public static let background = NSColor(name: nil) { a in
        a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(srgbRed: 0.118, green: 0.118, blue: 0.122, alpha: 1) : NSColor(srgbRed: 0.965, green: 0.963, blue: 0.957, alpha: 1)
    }

    /// For a window without SwiftUI.
    @MainActor public static func paint(_ w: NSWindow) {
        w.backgroundColor = background
        apply(to: w)
    }

    @MainActor public static func apply(to w: NSWindow) {
        switch UserDefaults.standard.string(forKey: "theme.look") {
        case "light": w.appearance = NSAppearance(named: .aqua)
        case "dark": w.appearance = NSAppearance(named: .darkAqua)
        default: w.appearance = nil
        }
    }
}

/// Gives a view the chosen colour.
public struct Themed: ViewModifier {
    @AppStorage("theme.accent", store: .standard) private var accent = "graphite"
    @Environment(\.colorScheme) private var scheme
    public init() {}
    public func body(content: Content) -> some View {
        content.tint(Theme.colour(Theme.accent(accent), dark: scheme == .dark)).background(Color(nsColor: Theme.background))
    }
}

/// The settings of the theme.
public struct ThemeSection: View {
    @AppStorage("theme.accent", store: .standard) private var accent = "graphite"
    @AppStorage("theme.look", store: .standard) private var look = "system"
    @Environment(\.colorScheme) private var scheme
    public init() {}

    public var body: some View {
        Section("Appearance") {
            Picker("Look", selection: $look) { Text("As the Mac").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark") }
                .onChange(of: look) { NotificationCenter.default.post(name: Theme.changed, object: nil) }
            LabeledContent("Colour") {
                HStack(spacing: 10) {
                    ForEach(Theme.accents) { a in
                        Button { accent = a.id } label: {
                            Circle().fill(Theme.colour(a, dark: scheme == .dark)).frame(width: 18, height: 18)
                                .padding(3)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(accent == a.id ? 0.7 : 0), lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .help(a.name)
                        .accessibilityLabel(a.name)
                        .accessibilityAddTraits(accent == a.id ? .isSelected : [])
                    }
                }
            }
        }
    }
}
