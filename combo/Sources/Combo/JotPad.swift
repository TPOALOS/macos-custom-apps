import AppKit
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

final class JotPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// One note that is always at hand.
@MainActor
final class JotPadFeature: NSObject, Feature, NSTextViewDelegate, NSWindowDelegate {
    let name = "JotPad"
    static let standard: [String: Any] = ["size": 14, "mono": false, "top": true]
    private let store: Store
    private let observers = Observers()
    private var hotKey: HotKey!
    private var panel: JotPanel?
    private var view: NSTextView?
    private var saving: DispatchWorkItem?

    init(store: UserDefaults) { self.store = Store(store, Self.standard) }

    func start() {
        hotKey = HotKey(in: store.defaults, standard: Shortcut(key: kVK_ANSI_N, modifiers: controlKey | optionKey), press: { [weak self] in self?.toggle() })
        observers.settings { [weak self] in self?.style() }
    }

    func stop() {
        save()
        observers.removeAll()
        hotKey.remove()
        panel?.delegate = nil
        panel?.close()
        (panel, view) = (nil, nil)
    }

    var quick: [Quick] { [Quick("Note", symbol: "note.text", shortcut: hotKey.shortcut, on: panel?.isVisible ?? false) { [weak self] in DispatchQueue.main.async { self?.toggle() } }] }

    func fill(_ menu: NSMenu) {
        let i = ActionItem(panel?.isVisible == true ? "Hide the Note" : "Show the Note") { [weak self] in DispatchQueue.main.async { self?.toggle() } }
        hotKey.shortcut?.show(in: i)
        menu.addItem(i)
        menu.addItem(Agent.item(Jot.count(text), nil, nil))
        if !text.isEmpty {
            menu.addItem(ActionItem("Copy All") { [weak self] in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(self?.text ?? "", forType: .string)
            })
        }
    }

    var settings: AnyView { AnyView(JotPadSettings(hotKey: hotKey).defaultAppStorage(store.defaults)) }

    private var text: String { view?.string ?? store.string(forKey: "text") ?? "" }

    func toggle() {
        if let panel, panel.isVisible { hide() } else { show() }
    }

    private func hide() {
        save()
        panel?.orderOut(nil)
    }

    private func show() {
        let p = panel ?? make()
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(p.frame) }) { p.center() }     // its screen is gone
        p.makeKeyAndOrderFront(nil)
        p.makeFirstResponder(view)
    }

    private func make() -> JotPanel {
        // it takes the keyboard without bringing Combo to the front: closing it leaves everything as it was
        let p = JotPanel(contentRect: NSRect(x: 0, y: 0, width: 380, height: 300), styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = "JotPad"
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.minSize = NSSize(width: 240, height: 160)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.delegate = self
        p.onEscape = { [weak self] in self?.hide() }
        let scroll = NSTextView.scrollableTextView()
        let t = scroll.documentView as! NSTextView
        t.isRichText = false
        t.importsGraphics = false
        t.allowsUndo = true
        t.drawsBackground = false
        t.textContainerInset = NSSize(width: 12, height: 6)
        t.string = store.string(forKey: "text") ?? ""
        t.delegate = self
        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let box = NSView()
        box.addSubview(scroll)
        p.contentView = box
        NSLayoutConstraint.activate([scroll.topAnchor.constraint(equalTo: box.topAnchor, constant: 28), scroll.bottomAnchor.constraint(equalTo: box.bottomAnchor),
                                     scroll.leadingAnchor.constraint(equalTo: box.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: box.trailingAnchor)])
        p.center()
        p.setFrameAutosaveName("JotPad")
        Theme.paint(p)
        observers.add(Theme.changed) { [weak p] in if let p { Theme.paint(p) } }
        (panel, view) = (p, t)
        style()
        return p
    }

    private func style() {
        guard let t = view, let p = panel else { return }
        let size = CGFloat(min(28, max(10, store.integer(forKey: "size"))))
        let font = store.bool(forKey: "mono") ? NSFont.monospacedSystemFont(ofSize: size, weight: .regular) : NSFont.systemFont(ofSize: size)
        if t.font != font { t.font = font }
        if t.textColor != .labelColor { t.textColor = .labelColor }
        let level: NSWindow.Level = store.bool(forKey: "top") ? .floating : .normal
        if p.level != level { p.level = level }
    }

    func textDidChange(_ notification: Notification) {
        saving?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        saving = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    private func save() {
        saving?.cancel()
        guard let view else { return }
        let t = Jot.kept(view.string)
        if t != store.string(forKey: "text") ?? "" { store.set(t, forKey: "text") }
    }

    func windowWillClose(_ notification: Notification) { save() }
}

struct JotPadSettings: View {
    let hotKey: HotKey
    @AppStorage("size") private var size = 14
    @AppStorage("mono") private var mono = false
    @AppStorage("top") private var top = true

    var body: some View {
        Section("Note") {
            ShortcutRow("Show and hide", hotKey)
            Picker("Size of the text", selection: $size) { Text("Small").tag(12); Text("Medium").tag(14); Text("Large").tag(17); Text("Very large").tag(21) }
            Toggle("Letters of the same width", isOn: $mono)
            Toggle("Stay above other windows", isOn: $top)
            Text("Saved by itself, on this Mac only and not encrypted: no place for passwords").font(.callout).foregroundStyle(.secondary)
        }
    }
}
