import AppKit
import Carbon.HIToolbox
import HuePickCore
import ServiceManagement

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var hotKey: HotKey?
    private var sampler: NSColorSampler?
    private var palette = Palette()
    private var format: Format {
        get { UserDefaults.standard.string(forKey: "format").flatMap(Format.init) ?? .hex }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "format") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let d = UserDefaults.standard.data(forKey: "palette"), let c = try? JSONDecoder().decode([Hue].self, from: d) { palette = Palette(c) }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "eyedropper", accessibilityDescription: "HuePick")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        hotKey = HotKey(id: 1, key: kVK_ANSI_C, modifiers: controlKey | optionKey) { [weak self] in self?.pick() }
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
        NSPasteboard.general.setString(format.text(h), forType: .string)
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
        let p = NSMenuItem(title: "Pick a Colour", action: #selector(pick), keyEquivalent: "c")
        p.keyEquivalentModifierMask = [.control, .option]
        p.target = self
        menu.addItem(p)
        if hotKey == nil { menu.addItem(NSMenuItem(title: "The shortcut \u{2303}\u{2325}C is used by another app", action: nil, keyEquivalent: "")) }
        if let h = palette.colours.first {
            menu.addItem(NSMenuItem(title: "Contrast: \(h.contrastText(with: .white)) on white, \(h.contrastText(with: .black)) on black", action: nil, keyEquivalent: ""))
            menu.addItem(.separator())
        }
        for (n, h) in palette.colours.enumerated() {
            let i = NSMenuItem(title: format.text(h), action: #selector(copyAgain(_:)), keyEquivalent: "")
            i.image = swatch(h)
            i.tag = n
            i.target = self
            menu.addItem(i)
        }
        menu.addItem(.separator())
        for f in Format.allCases {
            let i = NSMenuItem(title: "Copy as \(f.title)", action: #selector(choose(_:)), keyEquivalent: "")
            i.representedObject = f.rawValue
            i.state = f == format ? .on : .off
            i.target = self
            menu.addItem(i)
        }
        menu.addItem(.separator())
        if !palette.colours.isEmpty {
            let c = NSMenuItem(title: "Clear", action: #selector(clear), keyEquivalent: "")
            c.target = self
            menu.addItem(c)
        }
        menu.addItem(loginItem())
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit HuePick", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func copyAgain(_ sender: NSMenuItem) {
        guard palette.colours.indices.contains(sender.tag) else { return }
        copy(palette.colours[sender.tag])
    }

    @objc private func choose(_ sender: NSMenuItem) {
        if let f = (sender.representedObject as? String).flatMap(Format.init) { format = f }
    }

    @objc private func clear() {
        palette = Palette()
        save()
    }

    private func loginItem() -> NSMenuItem {
        let i = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        i.target = self
        i.state = SMAppService.mainApp.status == .enabled ? .on : .off
        return i
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch { NSAlert(error: error).runModal() }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
