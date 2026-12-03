import AppKit
import AVFoundation
import Carbon.HIToolbox
import Common
import Speech
import SpeakTypeCore
import SwiftUI

@MainActor
public final class SpeakTypeFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "SpeakType"
    private let embedded: Bool
    private let observers = Observers()

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        Prefs.d = Store(store, Prefs.standard)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView(hotKey: hotKey, languages: languages).defaultAppStorage(Prefs.d.defaults).environment(\.embedded, embedded)) }

    private let recogniser = Recogniser()
    private let hud = HUD()
    private var phase = Phase.idle
    private var run = 0                                     // late answers of an earlier dictation are ignored
    private var text = Transcript()
    private var item: NSStatusItem?
    private var hotKey: HotKey!
    private var limit: Timer?
    private var languages: [String] = []
    private var language: String? {
        get { Prefs.d.defaults.string(forKey: "language").flatMap { languages.contains($0) ? $0 : nil } ?? languages.first }
        set { Prefs.d.defaults.set(newValue, forKey: "language") }
    }

    public func start() {
        item = embedded ? nil : NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item?.menu = menu
        hotKey = HotKey(in: Prefs.d.defaults, standard: Shortcut(key: kVK_ANSI_D, modifiers: controlKey | optionKey), press: { [weak self] in self?.press() }, release: { [weak self] in self?.released() })
        show()
        let preferred = Locale.preferredLanguages
        Task {
            languages = await Task.detached { Language.offer(preferred: preferred, onDevice: Recogniser.onDeviceLanguages()) }.value
            loaded = true
        }
    }

    private var loaded = false

    private func show() {
        item?.button?.image = NSImage(systemSymbolName: phase == .idle ? "mic" : "mic.fill", accessibilityDescription: phase == .idle ? "SpeakType" : "SpeakType, listening")
    }

    private func press() { act(Prefs.hold && phase == .listening ? .ignore : Press.next(phase)) }
    private func released() { if Prefs.hold { act(Press.released(phase)) } }

    private func act(_ p: Press) {
        switch p {
        case .start: begin()
        case .stop: finish()
        case .cancel: reset()
        case .ignore: break
        }
    }

    private func say(_ message: String, symbol: String, for seconds: TimeInterval = 3) { hud.show(message, icon: .symbol(symbol), place: Prefs.place, for: seconds) }

    private func reset() {
        run += 1
        recogniser.cancel()
        limit?.invalidate()
        phase = .idle
        text = Transcript()
        hud.hide()
        show()
    }

    private func begin() {
        guard let language else {
            say(loaded ? "No language can be recognised on this Mac" : "Still looking for languages, try again in a moment", symbol: "globe")
            return
        }
        run += 1
        let mine = run
        phase = .preparing
        text = Transcript()
        show()
        Task { @MainActor in
            let speech = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { @Sendable s in c.resume(returning: s) } }
            let mic = await AVCaptureDevice.requestAccess(for: .audio)
            guard mine == run, phase == .preparing else { return }
            guard speech == .authorized, mic else {
                reset()
                say("Allow the microphone and speech recognition in System Settings, Privacy", symbol: "mic.slash", for: 4)
                return
            }
            phase = .listening
            show()
            if Prefs.panel { hud.show("Listening \u{2026}", icon: .level, place: Prefs.place) }
            limit = Timer.scheduledTimer(withTimeInterval: Prefs.seconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.finish() } }
            recogniser.start(language: language, punctuation: Prefs.punctuation) { [weak self] t, final in
                self?.heard(t, final, mine)
            } level: { [weak self] l in
                if mine == self?.run, self?.phase == .listening { self?.hud.level(l) }
            } interrupted: { [weak self] in
                if mine == self?.run { self?.finish() }
            } failed: { [weak self] m in
                guard mine == self?.run else { return }
                self?.reset()
                self?.say(m, symbol: "exclamationmark.triangle")
            }
        }
    }

    private func heard(_ t: String, _ final: Bool, _ mine: Int) {
        guard mine == run, phase == .listening || phase == .finishing else { return }
        text.hear(t)
        if final { deliver() } else if Prefs.panel, !text.text.isEmpty { hud.show(Text.tail(text.text), icon: .level, place: Prefs.place) }
    }

    private func finish() {
        guard phase == .listening else { return }
        phase = .finishing
        limit?.invalidate()
        recogniser.stop()
        hud.level(0)
        let mine = run
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if mine == self?.run, self?.phase == .finishing { self?.deliver() } }
    }

    private func deliver() {
        let result = Text.output(text.text, space: Prefs.space, lowercase: Prefs.lowercase)
        reset()
        guard !result.isEmpty else { say("Nothing heard", symbol: "ear", for: 1.5); return }
        let type = Prefs.type
        switch Paster.deliver(result, type: type) {
        case .pasted: break
        case .copied: say(type ? "Copied. Press \u{2318}V. To type by itself, allow Accessibility" : "Copied", symbol: "doc.on.clipboard", for: type ? 4 : 1.5)
        case .refused: say("Not typed: a password field is active", symbol: "lock", for: 4)
        }
    }

    public func stop() {
        observers.removeAll()
        reset()
        hotKey.remove()
        hud.hide()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) { Agent.fillSolo(menu, self) }

    public var quick: [Quick] {
        [Quick(phase == .idle ? "Dictate" : "Stop Dictating", symbol: "mic", shortcut: hotKey.shortcut) { [weak self] in self?.menuPress() }]
    }

    public var shortcuts: [(String, HotKey)] { [("Dictate", hotKey)] }

    public func fill(_ menu: NSMenu) {
        let d = Agent.item(phase == .idle ? "Dictate" : "Stop", self, #selector(menuPress))
        hotKey.shortcut?.show(in: d)
        menu.addItem(d)
        menu.addItem(.separator())
        let sub = NSMenu()
        for l in languages {
            let i = Agent.item(Locale.current.localizedString(forIdentifier: l) ?? l, self, #selector(choose(_:)))
            i.representedObject = l
            i.state = l == language ? .on : .off
            sub.addItem(i)
        }
        let top = Agent.item(language.flatMap { Locale.current.localizedString(forIdentifier: $0) } ?? "No language", nil, nil)
        if !languages.isEmpty { top.submenu = sub }
        menu.addItem(top)
        if Prefs.type, !Paste.trusted { menu.addItem(Agent.item("Allow Typing \u{2026}", self, #selector(trust))) }
    }

    @objc private func menuPress() { act(Press.next(phase)) }
    @objc private func choose(_ sender: NSMenuItem) { language = sender.representedObject as? String }
    @objc private func trust() { Paste.askForTrust() }
}
