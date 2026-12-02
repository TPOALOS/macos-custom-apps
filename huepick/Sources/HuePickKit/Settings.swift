import Common
import HuePickCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["format": "hex", "lowercase": false, "bare": false, "capacity": 12, "contrast": true, "message": true, "place": "bottom"]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var format: Format {
        get { d.string(forKey: "format").flatMap(Format.init) ?? .hex }
        set { d.set(newValue.rawValue, forKey: "format") }
    }
    static var lowercase: Bool { d.bool(forKey: "lowercase") }
    static var bare: Bool { d.bool(forKey: "bare") }
    static var capacity: Int { Palette.capacities.contains(d.integer(forKey: "capacity")) ? d.integer(forKey: "capacity") : 12 }
    static var contrast: Bool { d.bool(forKey: "contrast") }
    static var message: Bool { d.bool(forKey: "message") }
    static var place: HUD.Place { HUD.Place(rawValue: d.string(forKey: "place") ?? "") ?? .bottom }
    static func text(_ h: Hue) -> String { format.text(h, lowercase: lowercase, bare: bare) }
}

struct SettingsView: View {
    let hotKey: HotKey
    @AppStorage("format") private var format = "hex"
    @AppStorage("lowercase") private var lowercase = false
    @AppStorage("bare") private var bare = false
    @AppStorage("capacity") private var capacity = 12
    @AppStorage("contrast") private var contrast = true
    @AppStorage("message") private var message = true
    @AppStorage("place") private var place = "bottom"

    var body: some View {
        Section("Colour") {
            ShortcutRow("Shortcut", hotKey)
            Picker("Copy as", selection: $format) { ForEach(Format.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) } }
            if format == "hex" {
                Toggle("Small letters", isOn: $lowercase)
                Toggle("Without the #", isOn: $bare)
            }
            LabeledContent("Example", value: (Format(rawValue: format) ?? .hex).text(Hue(r: 255, g: 122, b: 89), lowercase: lowercase, bare: bare))
        }
        Section("Menu") {
            Picker("Keep the last", selection: $capacity) { ForEach(Palette.capacities, id: \.self) { Text("\($0) colours").tag($0) } }
            Toggle("Show the contrast on white and black", isOn: $contrast)
        }
        Section("Display") {
            Toggle("Show the colour that was picked", isOn: $message)
            Picker("Place", selection: $place) { Text("Bottom of the screen").tag("bottom"); Text("Top of the screen").tag("top") }
            LoginRow()
        }
    }
}
