import AppKit
import ClipShelfKit
import ComboCore
import Common
import FineTuneKit
import GrabTextKit
import HuePickKit
import NetMeterKit
import NotchPlayKit
import SpeakTypeKit
import StayUpKit
import SwiftUI

/// The apps by what they are for.
enum Category: String, CaseIterable, Identifiable {
    case study, text, screen, desk, mac
    var id: String { rawValue }
    var title: String { ["study": "Study", "text": "Typing and Text", "screen": "Screen and Windows", "desk": "Desktop and Looks", "mac": "This Mac"][rawValue]! }
    var symbol: String { ["study": "book", "text": "character.cursor.ibeam", "screen": "macwindow", "desk": "paintpalette", "mac": "laptopcomputer"][rawValue]! }
}

struct Part: Identifiable {
    let id: String
    let name: String
    let summary: String
    let symbol: String
    let group: Category
    /// How to use it, in one or two sentences.
    let how: String
    /// On until it is turned off.
    var standard = true
    let make: @MainActor (UserDefaults) -> Feature

    @MainActor var icon: NSImage? { Part.icon(id) }
    @MainActor static func icon(_ id: String) -> NSImage? {
        Bundle.main.resourceURL.flatMap { NSImage(contentsOf: $0.appendingPathComponent("icons/\(id).png")) }
    }

    /// The same app, running by itself.
    var alone: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.tpoalos.\(id)").isEmpty }
    var suite: String { "io.github.tpoalos.combo.\(id)" }
    var store: UserDefaults { UserDefaults(suiteName: suite) ?? .standard }

    static func of(_ g: Category) -> [Part] { all.filter { $0.group == g } }

    static let all = [
        Part(id: "notchplay", name: "NotchPlay", summary: "The playing song around the notch", symbol: "music.note", group: .screen, how: "Shows the song from Spotify or Music around the notch. Move the pointer onto it for the buttons.") { NotchPlayFeature(store: $0, embedded: true) },
        Part(id: "speaktype", name: "SpeakType", summary: "Dictate into any app", symbol: "mic", group: .text, how: "Press \u{2303}\u{2325}D, speak, and press it again: the text appears where you type.") { SpeakTypeFeature(store: $0, embedded: true) },
        Part(id: "clipshelf", name: "ClipShelf", summary: "The last things you copied", symbol: "list.clipboard", group: .text, how: "Press \u{2303}\u{2325}V for the last things you copied, and choose one to copy it again.") { ClipShelfFeature(store: $0, embedded: true) },
        Part(id: "stayup", name: "StayUp", summary: "Keep the Mac awake for a while", symbol: "cup.and.saucer", group: .mac, how: "Press \u{2303}\u{2325}S, or choose a time in its menu, and the Mac does not fall asleep.") { StayUpFeature(store: $0, embedded: true) },
        Part(id: "grabtext", name: "GrabText", summary: "Copy text from anything on the screen", symbol: "text.viewfinder", group: .text, how: "Press \u{2303}\u{2325}G and draw a box around any text on the screen: the text is copied.") { GrabTextFeature(store: $0, embedded: true) },
        Part(id: "huepick", name: "HuePick", summary: "Pick a colour and its contrast", symbol: "eyedropper", group: .screen, how: "Press \u{2303}\u{2325}C and click anywhere: its colour is copied.") { HuePickFeature(store: $0, embedded: true) },
        Part(id: "netmeter", name: "NetMeter", summary: "The network speed in the menu bar", symbol: "arrow.up.arrow.down", group: .mac, how: "Shows in the menu bar how fast the network is.") { NetMeterFeature(store: $0, embedded: true) },
        Part(id: "finetune", name: "FineTune", summary: "Settings of macOS that are hard to find", symbol: "slider.horizontal.3", group: .mac, how: "Changes hidden settings of the Dock, the Finder and more. Undo All puts them back.") { FineTuneFeature(store: $0, embedded: true) },
        Part(id: "snapside", name: "SnapSide", summary: "Put windows in their place", symbol: "rectangle.split.2x1", group: .screen, how: "Press \u{2303}\u{2325} and an arrow to put the window in front on one half of the screen.") { SnapSideFeature(store: $0) },
        Part(id: "jotpad", name: "JotPad", summary: "A note that is always at hand", symbol: "note.text", group: .text, how: "Press \u{2303}\u{2325}N for a note that saves itself.") { JotPadFeature(store: $0) },
        Part(id: "studypal", name: "StudyPal", summary: "A study timer with a little friend on your screen", symbol: "face.smiling", group: .study, how: "Choose a friend, Pip, Mochi the cat or Hana, to sit on your screen. Press \u{2303}\u{2325}P to start studying; it tells you when to rest.") { StudyPalFeature(store: $0) },
        Part(id: "mathpad", name: "MathPad", summary: "A calculator for maths and physics", symbol: "function", group: .study, how: "Press \u{2303}\u{2325}M for a calculator with the functions of maths and the constants of physics.") { MathPadFeature(store: $0) },
        Part(id: "cardbox", name: "CardBox", summary: "Cards to learn, again and again", symbol: "rectangle.on.rectangle", group: .study, how: "Press \u{2303}\u{2325}F to learn with cards that come back just before you would forget them.") { CardBoxFeature(store: $0) },
        Part(id: "looks", name: "Looks", summary: "Ready-made looks for the whole Mac", symbol: "paintbrush", group: .desk,
             how: "Choose a look and press Apply: the wallpaper, dark or light mode, the accent of macOS, the Terminal and the folders on the desktop change together, and the widgets and Combo follow it. Undo brings everything back.") { LooksFeature(store: $0) },
        Part(id: "widgets", name: "Widgets", summary: "A clock, a calendar and more on the desktop", symbol: "square.grid.2x2", group: .desk,
             how: "Small cards on the wallpaper, under every window: a clock, a calendar, two other cities, a note, a countdown, the day, week and year, the battery and the load of the Mac. Turn on the ones you want; they line up by themselves in the style of the look.") { WidgetsFeature(store: $0) },
        Part(id: "timetable", name: "Timetable", summary: "Your lessons of the week", symbol: "calendar.day.timeline.left", group: .study, how: "Your week as a calendar: click a time and write what you do then, on one day or several. The menu and the Lessons widget show what is now and next.") { TimetableFeature(store: $0) },
        Part(id: "breaktime", name: "BreakTime", summary: "Reminds of breaks, without a sound", symbol: "eyes", group: .study, how: "Reminds you now and then to look away from the screen for a moment.", standard: false) { BreakTimeFeature(store: $0) },
    ]
}

@MainActor
final class Parts: ObservableObject {
    @Published private(set) var running: [String: Feature] = [:]
    /// Told when StayUp turns on or off.
    var onAwake: ((Bool) -> Void)?
    private let choice = Choice(.standard)

    func startAll() { for p in Part.all where choice.isOn(p.id, standard: p.standard) { start(p) } }

    func stopAll() {
        running.values.forEach { $0.stop() }
        running = [:]
    }

    func set(_ on: Bool, _ p: Part) {
        choice.set(on, p.id)
        if on { start(p) } else { stop(p) }
    }

    private func start(_ p: Part) {
        guard running[p.id] == nil else { return }
        let f = p.make(p.store)
        if let s = f as? StayUpFeature { s.onChange = { [weak self] in self?.onAwake?($0) } }
        f.start()
        running[p.id] = f
    }

    private func stop(_ p: Part) {
        running[p.id]?.stop()
        running[p.id] = nil
    }
}
