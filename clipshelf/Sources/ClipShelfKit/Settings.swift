import ClipShelfCore
import Common
import SwiftUI

enum Prefs {
    nonisolated(unsafe) static let standard: [String: Any] = ["capacity": 30, "width": 60, "pasteDirectly": false, "popUpAt": "pointer"]
    nonisolated(unsafe) static var d = Store(.standard, standard)
    static var capacity: Int { Shelf.capacities.contains(d.integer(forKey: "capacity")) ? d.integer(forKey: "capacity") : 30 }
    static var width: Int { min(120, max(20, d.integer(forKey: "width"))) }
    static var pasteDirectly: Bool { d.bool(forKey: "pasteDirectly") }
    static var centred: Bool { d.string(forKey: "popUpAt") == "centre" }
}

struct SettingsView: View {
    let hotKey: HotKey
    @AppStorage("capacity") private var capacity = 30
    @AppStorage("width") private var width = 60
    @AppStorage("pasteDirectly") private var pasteDirectly = false
    @AppStorage("popUpAt") private var popUpAt = "pointer"
    @State private var trusted = Paste.trusted

    var body: some View {
        Section("List") {
            ShortcutRow("Shortcut", hotKey)
            Picker("Open the list", selection: $popUpAt) { Text("At the pointer").tag("pointer"); Text("In the middle of the screen").tag("centre") }
            Picker("Keep the last", selection: $capacity) { ForEach(Shelf.capacities, id: \.self) { Text("\($0) texts").tag($0) } }
            Picker("Length of a line", selection: $width) { Text("Short").tag(40); Text("Medium").tag(60); Text("Long").tag(90) }
        }
        Section("Choosing") {
            Picker("A chosen text is", selection: $pasteDirectly) { Text("Copied").tag(false); Text("Copied and pasted").tag(true) }
            if pasteDirectly, !trusted {
                LabeledContent("Pasting needs the Accessibility permission") { Button("Allow \u{2026}") { Paste.askForTrust() } }
            }
            LoginRow()
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in trusted = Paste.trusted }
    }
}
