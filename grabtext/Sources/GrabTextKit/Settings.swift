import Common
import GrabTextCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["keepBreaks": true, "language": "auto", "fast": false, "message": true, "place": "bottom"]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var keepBreaks: Bool { d.bool(forKey: "keepBreaks") }
    static var language: String? { d.string(forKey: "language").flatMap { $0 == "auto" || $0.isEmpty ? nil : $0 } }
    static var fast: Bool { d.bool(forKey: "fast") }
    static var message: Bool { d.bool(forKey: "message") }
    static var place: HUD.Place { HUD.Place(rawValue: d.string(forKey: "place") ?? "") ?? .bottom }
}

struct SettingsView: View {
    let hotKey: HotKey
    let languages: [String]
    @AppStorage("keepBreaks") private var keepBreaks = true
    @AppStorage("language") private var language = "auto"
    @AppStorage("fast") private var fast = false
    @AppStorage("message") private var message = true
    @AppStorage("place") private var place = "bottom"

    var body: some View {
        Section("Text") {
            ShortcutRow("Shortcut", hotKey)
            Picker("Language", selection: $language) {
                Text("Found by itself").tag("auto")
                Divider()
                ForEach(languages, id: \.self) { Text(Locale.current.localizedString(forIdentifier: $0) ?? $0).tag($0) }
            }
            Picker("Recognition", selection: $fast) { Text("Accurate").tag(false); Text("Fast").tag(true) }
            Toggle("Keep line breaks", isOn: $keepBreaks)
        }
        Section("Display") {
            Toggle("Show what was copied", isOn: $message)
            Picker("Place", selection: $place) { Text("Bottom of the screen").tag("bottom"); Text("Top of the screen").tag("top") }
            LoginRow()
        }
    }
}
