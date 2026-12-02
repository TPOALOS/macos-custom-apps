import Common
import NotchPlayCore
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["size": "regular", "opens": "hover", "hoverDelay": 0.12, "paused": "keep", "screen": "notch", "tint": "cover", "bars": true, "cover": true, "title": true,
                                          "menuIcon": true, "spotify": true, "music": true]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var size: IslandSize { IslandSize(rawValue: d.string(forKey: "size") ?? "") ?? .regular }
    static var opensOnClick: Bool { d.string(forKey: "opens") == "click" }
    static var hoverDelay: Double { min(1, max(0.05, d.double(forKey: "hoverDelay"))) }
    /// Seconds after which a paused song is hidden.
    static var hideAfter: Double? { ["now": 0.5, "10": 10, "60": 60][d.string(forKey: "paused") ?? ""] }
    static var mainScreen: Bool { d.string(forKey: "screen") == "main" }
    static var menuIcon: Bool { d.bool(forKey: "menuIcon") }
    static var players: Set<Player> { Set(Player.allCases.filter { d.bool(forKey: $0.rawValue) }) }
}

struct SettingsView: View {
    @AppStorage("size") private var size = "regular"
    @AppStorage("opens") private var opens = "hover"
    @AppStorage("hoverDelay") private var hoverDelay = 0.12
    @AppStorage("paused") private var paused = "keep"
    @AppStorage("screen") private var screen = "notch"
    @AppStorage("tint") private var tint = "cover"
    @AppStorage("bars") private var bars = true
    @AppStorage("cover") private var cover = true
    @AppStorage("title") private var title = true
    @AppStorage("menuIcon") private var menuIcon = true
    @AppStorage("spotify") private var spotify = true
    @AppStorage("music") private var music = true
    @Environment(\.embedded) private var embedded

    var body: some View {
        Section("Look") {
            Picker("Size when open", selection: $size) { Text("Small").tag("small"); Text("Regular").tag("regular"); Text("Large").tag("large") }
            Picker("Colour of the bars", selection: $tint) { Text("From the cover").tag("cover"); Text("White").tag("white") }
            Toggle("Show the cover beside the notch", isOn: $cover)
            Toggle("Show the moving bars", isOn: $bars)
            Toggle(isOn: $title) { Text("Show the title when there is no notch") }
        }
        Section("Behaviour") {
            Picker("Open", selection: $opens) { Text("When the pointer is over it").tag("hover"); Text("With a click").tag("click") }
            if opens == "hover" {
                Picker("Wait before opening", selection: $hoverDelay) { Text("Short").tag(0.12); Text("Medium").tag(0.3); Text("Long").tag(0.6) }
            }
            Picker("While paused", selection: $paused) { Text("Stay").tag("keep"); Text("Hide").tag("now"); Text("Hide after 10 seconds").tag("10"); Text("Hide after a minute").tag("60") }
            Picker("Screen", selection: $screen) { Text("The one with the notch").tag("notch"); Text("The one with the menu bar").tag("main") }
        }
        Section("Players") {
            Toggle("Spotify", isOn: $spotify)
            Toggle("Music", isOn: $music)
        }
        if !embedded {
            Section {
                LoginRow()
                Toggle(isOn: $menuIcon) {
                    Text("Show the icon in the menu bar")
                    if !menuIcon { Text("Open NotchPlay again to get back here") }
                }
            }
        }
    }
}
