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

struct Part: Identifiable {
    let id: String
    let name: String
    let summary: String
    let symbol: String
    /// On until it is turned off.
    var standard = true
    let make: @MainActor (UserDefaults) -> Feature

    @MainActor var icon: NSImage? { Part.icon(id) }
    @MainActor static func icon(_ id: String) -> NSImage? {
        Bundle.main.resourceURL.flatMap { NSImage(contentsOf: $0.appendingPathComponent("icons/\(id).png")) }
    }

    /// The same app, running by itself.
    var alone: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.tpoalos.\(id)").isEmpty }
    var store: UserDefaults { UserDefaults(suiteName: "io.github.tpoalos.combo.\(id)") ?? .standard }

    static let all = [
        Part(id: "notchplay", name: "NotchPlay", summary: "The playing song around the notch", symbol: "music.note") { NotchPlayFeature(store: $0, embedded: true) },
        Part(id: "speaktype", name: "SpeakType", summary: "Dictate into any app", symbol: "mic") { SpeakTypeFeature(store: $0, embedded: true) },
        Part(id: "clipshelf", name: "ClipShelf", summary: "The last things you copied", symbol: "list.clipboard") { ClipShelfFeature(store: $0, embedded: true) },
        Part(id: "stayup", name: "StayUp", summary: "Keep the Mac awake for a while", symbol: "cup.and.saucer") { StayUpFeature(store: $0, embedded: true) },
        Part(id: "grabtext", name: "GrabText", summary: "Copy text from anything on the screen", symbol: "text.viewfinder") { GrabTextFeature(store: $0, embedded: true) },
        Part(id: "huepick", name: "HuePick", summary: "Pick a colour and its contrast", symbol: "eyedropper") { HuePickFeature(store: $0, embedded: true) },
        Part(id: "netmeter", name: "NetMeter", summary: "The network speed in the menu bar", symbol: "arrow.up.arrow.down") { NetMeterFeature(store: $0, embedded: true) },
        Part(id: "finetune", name: "FineTune", summary: "Settings of macOS that are hard to find", symbol: "slider.horizontal.3") { FineTuneFeature(store: $0, embedded: true) },
        Part(id: "snapside", name: "SnapSide", summary: "Put windows in their place", symbol: "rectangle.split.2x1") { SnapSideFeature(store: $0) },
        Part(id: "jotpad", name: "JotPad", summary: "A note that is always at hand", symbol: "note.text") { JotPadFeature(store: $0) },
        Part(id: "studypal", name: "StudyPal", summary: "A small friend that keeps time while you study", symbol: "face.smiling") { StudyPalFeature(store: $0) },
        Part(id: "mathpad", name: "MathPad", summary: "A calculator for maths and physics", symbol: "function") { MathPadFeature(store: $0) },
        Part(id: "cardbox", name: "CardBox", summary: "Cards to learn, again and again", symbol: "rectangle.on.rectangle") { CardBoxFeature(store: $0) },
        Part(id: "breaktime", name: "BreakTime", summary: "Reminds of breaks, without a sound", symbol: "eyes", standard: false) { BreakTimeFeature(store: $0) },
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
