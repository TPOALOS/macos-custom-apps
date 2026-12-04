import AppKit
import ComboCore
import Common
import SwiftUI

/// The icon in the menu bar. It is filled while the Mac is kept awake.
enum MenuIcon: String, CaseIterable, Identifiable {
    case comb, hexagon, dots, circle
    var id: String { rawValue }
    static var chosen: MenuIcon { MenuIcon(rawValue: UserDefaults.standard.string(forKey: "menuIcon") ?? "") ?? .comb }

    func image(filled: Bool) -> NSImage {
        let name: String
        switch self {
        case .comb: return Combo.comb(filled: filled)
        case .hexagon: name = filled ? "hexagon.fill" : "hexagon"
        case .dots: name = filled ? "circle.grid.2x2.fill" : "circle.grid.2x2"
        case .circle: name = filled ? "circle.circle.fill" : "circle.circle"
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? Combo.comb(filled: filled)
    }
}

func comb(filled: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { r in
        NSColor.black.setFill()
        NSColor.black.setStroke()
        for (i, c) in Comb.centres(distance: 0.31).enumerated() {
            let p = NSBezierPath(), size = r.width * 0.14
            for k in 0..<6 {
                let a = Double(k) * .pi / 3 + .pi / 2
                let at = NSPoint(x: r.width * c.x + size * cos(a), y: r.height * c.y + size * sin(a))
                if k == 0 { p.move(to: at) } else { p.line(to: at) }
            }
            p.close()
            p.lineJoinStyle = .round
            if i == 0, !filled {
                p.lineWidth = 1
                p.stroke()
            } else {
                p.lineWidth = 0.5
                p.fill()
                p.stroke()
            }
        }
        return true
    }
    image.isTemplate = true
    return image
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let parts = Parts()
    private var item: NSStatusItem!
    enum Place: Equatable { case group(Category), part(String) }
    private var submenus: [NSMenu: Place] = [:]

    private func item(_ q: Quick) -> NSMenuItem {
        let i = ActionItem(q.title, symbol: q.symbol, action: q.action)
        q.shortcut?.show(in: i)
        i.state = q.on ? .on : .off
        return i
    }

    private func sub(_ title: String, _ symbol: String, _ place: Place) -> NSMenuItem {
        let i = Agent.item(title, nil, nil)
        i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        let m = NSMenu()
        m.delegate = self
        submenus[m] = place
        i.submenu = m
        return i
    }
    private var awake = false
    private var shown = MenuIcon.comb
    private let observers = Observers()
    private lazy var window = SettingsWindow("Combo Settings") { [unowned self] in AnyView(SettingsView(parts: parts)) }
    private var palette: Palette!
    private var welcomeWindow: NSWindow?

    /// Opens the settings at a page: "general", "shortcuts" or the id of an app.
    func open(_ page: String?) {
        window.show()
        DispatchQueue.main.async { NotificationCenter.default.post(name: .comboPage, object: page) }
    }

    func welcome() {
        if let w = welcomeWindow { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let w = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(parts: parts) { [weak self] in
            self?.welcomeWindow?.close()
            self?.welcomeWindow = nil
        }.modifier(Themed())))
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.title = "Welcome to Combo"
        w.backgroundColor = Theme.background
        w.isReleasedWhenClosed = false
        Theme.apply(to: w)
        w.center()
        welcomeWindow = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        show(awake: false)
        parts.onAwake = { [weak self] in self?.show(awake: $0) }
        observers.settings { [weak self] in
            guard let self, self.shown != MenuIcon.chosen else { return }
            self.show(awake: self.awake)
        }
        parts.startAll()
        palette = Palette(parts: parts, open: { [weak self] in self?.open($0) }, welcome: { [weak self] in self?.welcome() })
        SettingsView.palette = palette.shortcut
        SettingsView.welcome = { [weak self] in self?.welcome() }
        if Choice(.standard).isFirstStart() { welcome() }
        Updates.shared.check()
    }

    func applicationWillTerminate(_ notification: Notification) { parts.stopAll() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show()
        return false
    }

    private func show(awake: Bool) {
        self.awake = awake
        shown = MenuIcon.chosen
        let i = shown.image(filled: awake)
        i.accessibilityDescription = awake ? "Combo, the Mac is kept awake" : "Combo"
        item.button?.image = i
    }

    /// The menu is short: one line for each kind of app. All the rest is in the settings.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        switch submenus[menu] {
        case .part(let id)?:
            parts.running[id]?.fill(menu)
            return
        case .group(let g)?:
            let running = Part.of(g).filter { parts.running[$0.id] != nil }
            for q in running.flatMap({ parts.running[$0.id]?.quick ?? [] }) { menu.addItem(item(q)) }
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            for p in running { menu.addItem(sub(p.name, p.symbol, .part(p.id))) }
            return
        case nil: break
        }
        submenus = [:]
        if UserDefaults.standard.bool(forKey: "menuQuick") {
            let quick = Part.all.compactMap { parts.running[$0.id] }.flatMap(\.quick)
            quick.forEach { menu.addItem(item($0)) }
            if !quick.isEmpty { menu.addItem(.separator()) }
        }
        for g in Category.allCases where Part.of(g).contains(where: { parts.running[$0.id] != nil }) { menu.addItem(sub(g.title, g.symbol, .group(g))) }
        if menu.items.isEmpty { menu.addItem(Agent.item("All apps are off", nil, nil)) }
        if let f = Updates.shared.found {
            menu.addItem(.separator())
            menu.addItem(ActionItem("Combo \(f.version) Is Out\u{2026}", symbol: "arrow.down.circle", action: { Updates.shared.openPage() }))
        }
        menu.addItem(.separator())
        let find = ActionItem("Find Anything\u{2026}", symbol: "magnifyingglass", action: { [weak self] in self?.palette.toggle() })
        palette.shortcut.shortcut?.show(in: find)
        menu.addItem(find)
        Agent.addFooter(to: menu, name: "Combo") { [weak self] in self?.window.show() }
    }
}

MainActor.assumeIsolated { Agent.run(App()) }
