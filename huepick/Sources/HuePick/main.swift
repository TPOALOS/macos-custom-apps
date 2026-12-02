import AppKit
import Carbon.HIToolbox
import Common
import HuePickCore

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var hotKey: HotKey!
    private let hud = HUD()
    private lazy var settings = SettingsWindow("HuePick Settings") { [unowned self] in SettingsView(hotKey: hotKey) }
    private var sampler: NSColorSampler?
    private var palette = Palette()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: Prefs.standard)
        palette = Palette(capacity: Prefs.capacity)
        if let d = UserDefaults.standard.data(forKey: "palette"), let c = try? JSONDecoder().decode([Hue].self, from: d) { palette = Palette(c, capacity: Prefs.capacity) }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "HuePick")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        hotKey = HotKey(standard: Shortcut(key: kVK_ANSI_C, modifiers: controlKey | optionKey), press: { [weak self] in self?.pick() })
        Agent.onSettingsChange { [weak self] in self?.apply() }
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

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(palette.colours), forKey: "palette") }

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

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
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
        Agent.addFooter(to: menu, name: "HuePick", target: self, settings: #selector(openSettings))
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

    @objc private func openSettings() { settings.show() }
}

MainActor.assumeIsolated { Agent.run(App()) }
