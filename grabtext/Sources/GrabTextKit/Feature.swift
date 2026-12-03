import AppKit
import SwiftUI
import Carbon.HIToolbox
import Common
import GrabTextCore

@MainActor
public final class GrabTextFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "GrabText"
    private let embedded: Bool
    private let observers = Observers()

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        Prefs.d = Store(store, Prefs.standard)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView(hotKey: hotKey, languages: Reader.languages()).defaultAppStorage(Prefs.d.defaults).environment(\.embedded, embedded)) }

    private let hud = HUD()
    private var item: NSStatusItem?
    private var hotKey: HotKey!
    private var busy = false

    public func start() {
        item = embedded ? nil : NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item?.button?.image = NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: "GrabText")
        let menu = NSMenu()
        menu.delegate = self
        item?.menu = menu
        hotKey = HotKey(in: Prefs.d.defaults, standard: Shortcut(key: kVK_ANSI_G, modifiers: controlKey | optionKey), press: { [weak self] in self?.grab() })
    }

    @objc private func grab() {
        guard !busy else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            say("Allow GrabText in System Settings, Privacy, Screen Recording, then open it again", symbol: "lock.rectangle", for: 5)
            return
        }
        busy = true
        Task {
            defer { busy = false }
            guard let image = await Reader.capture() else { return }
            let keep = Prefs.keepBreaks, language = Prefs.language, fast = Prefs.fast
            finish(await Task.detached { Result { Lines.text(try Reader.read(image, language: language, fast: fast), keepBreaks: keep) } }.value)
        }
    }

    private func finish(_ result: Result<String, Error>) {
        switch result {
        case .success(let text) where !text.isEmpty:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            if Prefs.message { say(Lines.preview(text), symbol: "checkmark.circle.fill", for: 1.8) }
        case .success: say("No text found", symbol: "text.magnifyingglass", for: 1.8)
        case .failure(let error): say(error.localizedDescription, symbol: "exclamationmark.triangle", for: 3)
        }
    }

    private func say(_ text: String, symbol: String, for seconds: TimeInterval) { hud.show(text, icon: .symbol(symbol), place: Prefs.place, for: seconds) }

    public func stop() {
        observers.removeAll()
        hotKey.remove()
        hud.hide()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) { Agent.fillSolo(menu, self) }

    public var quick: [Quick] { [Quick("Grab Text", symbol: "text.viewfinder", shortcut: hotKey.shortcut) { [weak self] in self?.grab() }] }

    public var shortcuts: [(String, HotKey)] { [("Grab text", hotKey)] }

    public func fill(_ menu: NSMenu) {
        let g = Agent.item("Grab Text", self, #selector(grab))
        hotKey.shortcut?.show(in: g)
        menu.addItem(g)
        let k = Agent.item("Keep Line Breaks", self, #selector(toggleBreaks))
        k.state = Prefs.keepBreaks ? .on : .off
        menu.addItem(k)
    }

    @objc private func toggleBreaks() { Prefs.d.defaults.set(!Prefs.keepBreaks, forKey: "keepBreaks") }
}
