import Common
import StayUpCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["display": true, "durations": "30, 60, 120", "battery": 20, "time": false, "icon": "cup", "click": "menu", "quick": 60, "notify": true]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var display: Bool { d.bool(forKey: "display") }
    static var durations: [Int] { Durations.parse(d.string(forKey: "durations") ?? "") }
    static var battery: Int { Rules.limits.contains(d.integer(forKey: "battery")) ? d.integer(forKey: "battery") : 20 }
    static var time: Bool { d.bool(forKey: "time") }
    static var toggles: Bool { d.string(forKey: "click") == "toggle" }
    /// Minutes for the shortcut and the click, nil for no end.
    static var quick: Int? { d.integer(forKey: "quick") > 0 ? d.integer(forKey: "quick") : nil }
    static var notify: Bool { d.bool(forKey: "notify") }
    static let icons = ["cup": ("cup.and.saucer", "cup.and.saucer.fill"), "sun": ("sun.max", "sun.max.fill"), "bolt": ("bolt", "bolt.fill"), "eye": ("eye", "eye.fill")]
    static var icon: (off: String, on: String) { icons[d.string(forKey: "icon") ?? ""] ?? icons["cup"]! }
}

struct SettingsView: View {
    let hotKey: HotKey
    @AppStorage("display") private var display = true
    @AppStorage("durations") private var durations = "30, 60, 120"
    @AppStorage("battery") private var battery = 20
    @AppStorage("time") private var time = false
    @AppStorage("icon") private var icon = "cup"
    @AppStorage("click") private var click = "menu"
    @AppStorage("quick") private var quick = 60
    @AppStorage("notify") private var notify = true
    @Environment(\.embedded) private var embedded

    var body: some View {
        if !embedded {
            Section("Menu bar") {
                Picker("Icon", selection: $icon) {
                    ForEach(["cup", "sun", "bolt", "eye"], id: \.self) { k in Image(systemName: Prefs.icons[k]!.1).accessibilityLabel(k).tag(k) }
                }
                .pickerStyle(.segmented)
                Toggle("Show the time that is left", isOn: $time)
                Picker("A click", selection: $click) { Text("Opens the menu").tag("menu"); Text("Turns it on and off").tag("toggle") }
                if click == "toggle" { Text("The menu is then on the right button").font(.callout).foregroundStyle(.secondary) }
            }
        }
        Section("Staying awake") {
            ShortcutRow("Turn on and off", hotKey)
            Picker(embedded ? "The shortcut lasts" : "Shortcut and click last", selection: $quick) {
                ForEach(Array(Set(Durations.parse(durations) + (quick > 0 ? [quick] : []))).sorted(), id: \.self) { Text(Durations.title($0)).tag($0) }
                Text("Until I turn it off").tag(0)
            }
            TextField("Times in the menu, in minutes", text: $durations)
            Toggle("Keep the display on too", isOn: $display)
            Picker("On battery, stop below", selection: $battery) { ForEach(Rules.limits, id: \.self) { Text($0 == 0 ? "Never" : "\($0) %").tag($0) } }
        }
        Section {
            Toggle("Show a message when it turns on or off", isOn: $notify)
            LoginRow()
        }
    }
}
