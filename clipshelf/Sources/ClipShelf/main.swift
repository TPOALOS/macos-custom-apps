import AppKit
import Carbon.HIToolbox
import ClipShelfCore
import ServiceManagement

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let board = NSPasteboard.general
    private var seen = NSPasteboard.general.changeCount      // what was copied before the start is left alone
    private var shelf = Shelf()
    private var paused = false
    private var item: NSStatusItem!
    private var timer: Timer?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "ClipShelf")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        hotKey = HotKey(id: 1, key: kVK_ANSI_V, modifiers: controlKey | optionKey) { [weak self] in self?.popUp() }
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer?.tolerance = 0.2
    }

    private var denied: Bool {
        if #available(macOS 15.4, *) { return board.accessBehavior == .alwaysDeny }
        return false
    }

    private func look() {
        guard board.changeCount != seen else { return }
        seen = board.changeCount
        guard !paused, !denied, let types = board.types, types.contains(.string), Shelf.mayKeep(types: types.map(\.rawValue)) else { return }
        if let s = board.string(forType: .string) { shelf.add(s) }
    }

    private func popUp() {
        let menu = NSMenu()
        menuNeedsUpdate(menu)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if denied { menu.addItem(NSMenuItem(title: "Allow pasting from other apps in System Settings, Privacy", action: nil, keyEquivalent: "")) }
        if shelf.items.isEmpty { menu.addItem(NSMenuItem(title: "Nothing copied yet", action: nil, keyEquivalent: "")) }
        for (n, text) in shelf.items.enumerated() {
            let i = NSMenuItem(title: Shelf.title(text), action: #selector(copyBack(_:)), keyEquivalent: n < 9 ? String(n + 1) : "")
            i.keyEquivalentModifierMask = []
            i.target = self
            i.representedObject = text
            menu.addItem(i)
        }
        menu.addItem(.separator())
        let p = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
        p.target = self
        p.state = paused ? .on : .off
        menu.addItem(p)
        let c = NSMenuItem(title: "Clear", action: #selector(clear), keyEquivalent: "")
        c.target = self
        menu.addItem(c)
        menu.addItem(loginItem())
        menu.addItem(.separator())
        if hotKey == nil { menu.addItem(NSMenuItem(title: "The shortcut \u{2303}\u{2325}V is used by another app", action: nil, keyEquivalent: "")) }
        menu.addItem(NSMenuItem(title: "Quit ClipShelf", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func copyBack(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        board.clearContents()
        board.setString(text, forType: .string)
        seen = board.changeCount
        shelf.add(text)
    }

    @objc private func togglePause() { paused.toggle() }
    @objc private func clear() { shelf.clear() }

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
