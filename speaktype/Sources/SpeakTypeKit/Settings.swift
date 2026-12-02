import Common
import SpeakTypeCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["mode": "toggle", "type": true, "space": false, "lowercase": false, "punctuation": true, "panel": true, "place": "bottom", "minutes": 5]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var hold: Bool { d.string(forKey: "mode") == "hold" }
    static var type: Bool { d.bool(forKey: "type") }
    static var space: Bool { d.bool(forKey: "space") }
    static var lowercase: Bool { d.bool(forKey: "lowercase") }
    static var punctuation: Bool { d.bool(forKey: "punctuation") }
    static var panel: Bool { d.bool(forKey: "panel") }
    static var place: HUD.Place { HUD.Place(rawValue: d.string(forKey: "place") ?? "") ?? .bottom }
    static var seconds: TimeInterval { Limits.seconds(d.integer(forKey: "minutes")) }
}

struct SettingsView: View {
    let hotKey: HotKey
    let languages: [String]
    @AppStorage("language") private var language = ""
    @AppStorage("mode") private var mode = "toggle"
    @AppStorage("type") private var type = true
    @AppStorage("space") private var space = false
    @AppStorage("lowercase") private var lowercase = false
    @AppStorage("punctuation") private var punctuation = true
    @AppStorage("panel") private var panel = true
    @AppStorage("place") private var place = "bottom"
    @AppStorage("minutes") private var minutes = 5
    @State private var trusted = Paste.trusted

    var body: some View {
        Section("Dictation") {
            ShortcutRow("Shortcut", hotKey)
            Picker("How it works", selection: $mode) { Text("Starts and stops").tag("toggle"); Text("Is held while speaking").tag("hold") }
            if languages.isEmpty {
                LabeledContent("Language", value: "None on this Mac")
            } else {
                Picker("Language", selection: Binding(get: { languages.contains(language) ? language : languages[0] }, set: { language = $0 })) {
                    ForEach(languages, id: \.self) { Text(Locale.current.localizedString(forIdentifier: $0) ?? $0).tag($0) }
                }
            }
            Picker("Stop by itself after", selection: $minutes) { ForEach(Limits.minutes, id: \.self) { Text($0 == 1 ? "1 minute" : "\($0) minutes").tag($0) } }
        }
        Section("Text") {
            Picker("When it is done", selection: $type) { Text("Type it at the cursor").tag(true); Text("Copy it").tag(false) }
            if type, !trusted {
                LabeledContent("Typing needs the Accessibility permission") { Button("Allow \u{2026}") { Paste.askForTrust() } }
            }
            Toggle("Punctuation", isOn: $punctuation)
            Toggle("Begin with a small letter", isOn: $lowercase)
            Toggle("Add a space at the end", isOn: $space)
        }
        Section("Display") {
            Toggle("Show the words while speaking", isOn: $panel)
            Picker("Place", selection: $place) { Text("Bottom of the screen").tag("bottom"); Text("Top of the screen").tag("top") }
            LoginRow()
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in trusted = Paste.trusted }
    }
}
