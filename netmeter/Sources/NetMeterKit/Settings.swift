import Common
import NetMeterCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["style": "lines", "show": "both", "bits": false, "interval": 2.0, "arrows": true]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var twoLines: Bool { d.string(forKey: "style") != "line" }
    static var down: Bool { d.string(forKey: "show") != "up" }
    static var up: Bool { d.string(forKey: "show") != "down" }
    static var bits: Bool { d.bool(forKey: "bits") }
    static var arrows: Bool { d.bool(forKey: "arrows") }
    static var interval: Double { min(10, max(1, d.double(forKey: "interval"))) }
}

struct SettingsView: View {
    @AppStorage("style") private var style = "lines"
    @AppStorage("show") private var show = "both"
    @AppStorage("bits") private var bits = false
    @AppStorage("interval") private var interval = 2.0
    @AppStorage("arrows") private var arrows = true
    @Environment(\.embedded) private var embedded

    var body: some View {
        Section("Menu bar") {
            Picker("Show", selection: $show) { Text("Down and up").tag("both"); Text("Down").tag("down"); Text("Up").tag("up") }
            if show == "both" { Picker("Style", selection: $style) { Text("Two small lines").tag("lines"); Text("One line").tag("line") } }
            Picker("Unit", selection: $bits) { Text("Bytes (MB/s)").tag(false); Text("Bits (Mb/s)").tag(true) }
            Toggle("Show arrows", isOn: $arrows)
            Picker("Update every", selection: $interval) { Text("Second").tag(1.0); Text("2 seconds").tag(2.0); Text("5 seconds").tag(5.0) }
        }
        if !embedded { Section { LoginRow() } }
    }
}
