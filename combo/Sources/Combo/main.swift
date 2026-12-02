import AppKit
import ComboCore
import Common
import SwiftUI

/// The comb in the menu bar. Its middle is filled while the Mac is kept awake.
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
    private var submenus: [NSMenu: String] = [:]
    private lazy var window = SettingsWindow("Combo Settings") { [unowned self] in AnyView(SettingsView(parts: parts)) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        show(awake: false)
        parts.onAwake = { [weak self] in self?.show(awake: $0) }
        parts.startAll()
        if Choice(.standard).isFirstStart() { window.show() }
    }

    func applicationWillTerminate(_ notification: Notification) { parts.stopAll() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show()
        return false
    }

    private func show(awake: Bool) {
        let i = comb(filled: awake)
        i.accessibilityDescription = awake ? "Combo, the Mac is kept awake" : "Combo"
        item.button?.image = i
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let id = submenus[menu] {
            parts.running[id]?.fill(menu)
            return
        }
        submenus = [:]
        for p in Part.all where parts.running[p.id] != nil {
            let i = Agent.item(p.name, nil, nil)
            let icon = p.icon
            icon?.size = NSSize(width: 20, height: 20)
            i.image = icon
            let sub = NSMenu()
            sub.delegate = self
            submenus[sub] = p.id
            i.submenu = sub
            menu.addItem(i)
        }
        if submenus.isEmpty { menu.addItem(Agent.item("All apps are off", nil, nil)) }
        Agent.addFooter(to: menu, name: "Combo") { [weak self] in self?.window.show() }
    }
}

MainActor.assumeIsolated { Agent.run(App()) }
