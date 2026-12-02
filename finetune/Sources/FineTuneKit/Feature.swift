import AppKit
import Common
import FineTuneCore
import SwiftUI

@MainActor
public final class FineTuneFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "FineTune"
    public let scrolls = true
    private let embedded: Bool
    private let model: Model
    private var item: NSStatusItem?

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        model = Model(store)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView(model: model).environment(\.embedded, embedded)) }

    public func start() {
        guard !embedded else { return }
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "FineTune")
        let menu = NSMenu()
        menu.delegate = self
        i.menu = menu
        item = i
    }

    /// What was changed stays changed: it belongs to macOS.
    public func stop() {
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) { Agent.fillSolo(menu, self) }

    public func fill(_ menu: NSMenu) {
        for id in ["dock.autohide", "finder.hidden", "finder.desktop", "finder.path"] {
            let t = Tweaks.find(id), on = model.tuner.isOn(t)
            let i = ActionItem(t.title) { [weak self] in self?.model.set(t, on: !on) }
            i.state = on ? .on : .off
            menu.addItem(i)
        }
        menu.addItem(.separator())
        for r in Restart.allCases where model.tuner.waiting.contains(r) {
            if let name = r.process { menu.addItem(ActionItem("Restart \(name) to Show the Changes") { [weak self] in self?.model.restart(r) }) }
        }
        if model.tuner.changed > 0 { menu.addItem(ActionItem("Undo All Changes") { [weak self] in self?.model.undo() }) }
    }
}
