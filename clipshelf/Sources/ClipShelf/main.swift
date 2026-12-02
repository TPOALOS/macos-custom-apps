import AppKit
import Carbon.HIToolbox
import ClipShelfCore
import Common

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let board = NSPasteboard.general
    private var seen = NSPasteboard.general.changeCount      // what was copied before the start is left alone
    private var shelf = Shelf()
    private var paused = false
    private var item: NSStatusItem!
    private var timer: Timer?
    private var hotKey: HotKey!
    private lazy var settings = SettingsWindow("ClipShelf Settings") { [unowned self] in SettingsView(hotKey: hotKey) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: Prefs.standard)
        shelf.capacity = Prefs.capacity
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        show()
        hotKey = HotKey(standard: Shortcut(key: kVK_ANSI_V, modifiers: controlKey | optionKey), press: { [weak self] in self?.popUp() })
        Agent.onSettingsChange { [weak self] in self?.shelf.capacity = Prefs.capacity }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func show() {
        item.button?.image = NSImage(systemSymbolName: paused ? "pause.circle" : "list.clipboard", accessibilityDescription: paused ? "ClipShelf, paused" : "ClipShelf")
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
        look()
        let menu = NSMenu()
        menuNeedsUpdate(menu)
        var at = NSEvent.mouseLocation
        if Prefs.centred, let f = (NSScreen.screens.first { NSMouseInRect(at, $0.frame, false) } ?? NSScreen.main)?.visibleFrame {
            at = NSPoint(x: f.midX - menu.size.width / 2, y: min(f.maxY, f.midY + menu.size.height / 2))
        }
        menu.popUp(positioning: nil, at: at, in: nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if denied { menu.addItem(Agent.item("Allow pasting from other apps in System Settings, Privacy", nil, nil)) }
        if shelf.items.isEmpty, shelf.pinned.isEmpty { menu.addItem(Agent.item(paused ? "Paused" : "Nothing copied yet", nil, nil)) }
        var n = 0
        for (texts, symbol) in [(shelf.pinned, "pin.fill"), (shelf.items, nil)] as [([String], String?)] {
            for text in texts {
                n += 1
                add(text, symbol: symbol, key: n <= 9 ? String(n) : "", to: menu)
            }
            if symbol != nil, !texts.isEmpty, !shelf.items.isEmpty { menu.addItem(.separator()) }
        }
        menu.addItem(.separator())
        if n > 0 { menu.addItem(Agent.item("Hold \u{2325} to pin, \u{21E7} to remove", nil, nil)) }
        let p = Agent.item("Pause", self, #selector(togglePause))
        p.state = paused ? .on : .off
        menu.addItem(p)
        if !shelf.items.isEmpty { menu.addItem(Agent.item("Clear", self, #selector(clear))) }
        Agent.addFooter(to: menu, name: "ClipShelf", target: self, settings: #selector(openSettings))
    }

    /// One line, with two more that take its place while Option or Shift is held.
    private func add(_ text: String, symbol: String?, key: String, to menu: NSMenu) {
        let title = Shelf.title(text, limit: Prefs.width)
        for (prefix, action, mask, image) in [("", #selector(choose(_:)), NSEvent.ModifierFlags(), symbol),
                                              (symbol == nil ? "Pin: " : "Unpin: ", #selector(pin(_:)), .option, "pin"),
                                              ("Remove: ", #selector(remove(_:)), .shift, "trash")] {
            let i = Agent.item(prefix + title, self, action, key: key)
            i.keyEquivalentModifierMask = mask
            i.isAlternate = !mask.isEmpty
            i.representedObject = text
            i.image = image.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            if text.count > title.count { i.toolTip = String(text.prefix(600)) }
            menu.addItem(i)
        }
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        board.clearContents()
        board.setString(text, forType: .string)
        seen = board.changeCount
        shelf.add(text)
        if Prefs.pasteDirectly, Paste.trusted, !Paste.blocked {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { Paste.press() }     // once the menu has gone
        }
    }

    @objc private func pin(_ sender: NSMenuItem) { if let t = sender.representedObject as? String { shelf.togglePin(t) } }
    @objc private func remove(_ sender: NSMenuItem) { if let t = sender.representedObject as? String { shelf.remove(t) } }
    @objc private func clear() { shelf.clear() }
    @objc private func openSettings() { settings.show() }

    @objc private func togglePause() {
        paused.toggle()
        show()
    }
}

MainActor.assumeIsolated { Agent.run(App()) }
