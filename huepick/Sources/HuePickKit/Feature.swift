import AppKit
import SwiftUI
import Carbon.HIToolbox
import Common
import HuePickCore

@MainActor
public final class HuePickFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "HuePick"
    private let embedded: Bool
    private let observers = Observers()

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        Prefs.d = Store(store, Prefs.standard)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView(hotKey: hotKey).defaultAppStorage(Prefs.d.defaults).environment(\.embedded, embedded)) }

    private var item: NSStatusItem?
    private var hotKey: HotKey!
    private let hud = HUD()
    private var sampler: NSColorSampler?
    private var palette = Palette()

    public func start() {
        palette = Palette(capacity: Prefs.capacity)
        if let d = Prefs.d.defaults.data(forKey: "palette"), let c = try? JSONDecoder().decode([Hue].self, from: d) { palette = Palette(c, capacity: Prefs.capacity) }
        item = embedded ? nil : NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item?.button?.image = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "HuePick")
        let menu = NSMenu()
        menu.delegate = self
        item?.menu = menu
        hotKey = HotKey(in: Prefs.d.defaults, standard: Shortcut(key: kVK_ANSI_C, modifiers: controlKey | optionKey), press: { [weak self] in self?.pick() })
        observers.settings { [weak self] in self?.apply() }
    }

    private func apply() {
        guard palette.capacity != Prefs.capacity else { return }
        palette.capacity = Prefs.capacity
        save()
    }

    @objc private func pick() {
        guard sampler == nil else { return }
        let s = NSColorSampler()             // the system's own loupe: it needs no screen recording permission
        sampler = s
        s.show { [weak self] colour in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.sampler = nil
                guard let c = colour?.usingColorSpace(.sRGB) else { return }
                let h = Hue(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
                self.palette.add(h)
                self.save()
                self.copy(h)
            }
        }
    }

    private func save() { Prefs.d.defaults.set(try? JSONEncoder().encode(palette.colours), forKey: "palette") }

    private func copy(_ h: Hue) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Prefs.text(h), forType: .string)
        if Prefs.message { hud.show(Prefs.text(h), icon: .colour(Double(h.r) / 255, Double(h.g) / 255, Double(h.b) / 255), place: Prefs.place, for: 1.6) }
    }

    private func swatch(_ h: Hue) -> NSImage {
        NSImage(size: NSSize(width: 16, height: 16), flipped: false) { r in
            let path = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
            NSColor(srgbRed: CGFloat(h.r) / 255, green: CGFloat(h.g) / 255, blue: CGFloat(h.b) / 255, alpha: 1).setFill()
            path.fill()
            NSColor.gray.withAlphaComponent(0.5).setStroke()
            path.stroke()
            return true
        }
    }

    public func stop() {
        observers.removeAll()
        hotKey.remove()
        hud.hide()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) { Agent.fillSolo(menu, self) }

    public var quick: [Quick] { [Quick("Pick a Colour", symbol: "eyedropper", shortcut: hotKey.shortcut) { [weak self] in self?.pick() }] }

    public var shortcuts: [(String, HotKey)] { [("Pick a colour", hotKey)] }

    public func fill(_ menu: NSMenu) {
        let p = Agent.item("Pick a Colour", self, #selector(pick))
        hotKey.shortcut?.show(in: p)
        menu.addItem(p)
        if let h = palette.colours.first {
            menu.addItem(.separator())
            if Prefs.contrast { menu.addItem(Agent.item("Contrast: \(h.contrastText(with: .white)) on white, \(h.contrastText(with: .black)) on black", nil, nil)) }
        }
        for (n, h) in palette.colours.enumerated() {
            let i = NSMenuItem(title: Prefs.text(h), action: #selector(copyAgain(_:)), keyEquivalent: "")
            i.image = swatch(h)
            i.tag = n
            i.target = self
            menu.addItem(i)
        }
        menu.addItem(.separator())
        for f in Format.allCases {
            let i = NSMenuItem(title: "Copy as \(f.title)", action: #selector(choose(_:)), keyEquivalent: "")
            i.representedObject = f.rawValue
            i.state = f == Prefs.format ? .on : .off
            i.target = self
            menu.addItem(i)
        }
        menu.addItem(.separator())
        if !palette.colours.isEmpty { menu.addItem(Agent.item("Clear", self, #selector(clear))) }
    }

    @objc private func copyAgain(_ sender: NSMenuItem) {
        guard palette.colours.indices.contains(sender.tag) else { return }
        copy(palette.colours[sender.tag])
    }

    @objc private func choose(_ sender: NSMenuItem) {
        if let f = (sender.representedObject as? String).flatMap(Format.init) { Prefs.format = f }
    }

    @objc private func clear() {
        palette = Palette(capacity: Prefs.capacity)
        save()
    }

}
