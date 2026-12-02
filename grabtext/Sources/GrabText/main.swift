import AppKit
import Carbon.HIToolbox
import GrabTextCore
import ServiceManagement

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var hotKey: HotKey?
    private var busy = false
    private var note: String?
    private var keepBreaks: Bool {
        get { UserDefaults.standard.object(forKey: "keepBreaks") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "keepBreaks") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        show("text.viewfinder")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        hotKey = HotKey(id: 1, key: kVK_ANSI_G, modifiers: controlKey | optionKey) { [weak self] in self?.grab() }
    }

    private func show(_ symbol: String) {
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "GrabText")
    }

    @objc private func grab() {
        guard !busy else { return }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            note = "Allow GrabText in System Settings, Privacy, Screen Recording"
            return
        }
        busy = true
        note = nil
        Task {
            let keep = keepBreaks
            if let image = await Reader.capture() {
                let result = await Task.detached { Result { Lines.text(try Reader.read(image), keepBreaks: keep) } }.value
                await finish(result)
            }
            busy = false
        }
    }

    private func finish(_ result: Result<String, Error>) async {
        switch result {
        case .success(let text) where !text.isEmpty:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            show("checkmark")
        case .success:
            note = "No text found"
            show("xmark")
        case .failure(let error):
            note = error.localizedDescription
            show("xmark")
        }
        try? await Task.sleep(for: .seconds(1.2))
        show("text.viewfinder")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let note { menu.addItem(NSMenuItem(title: note, action: nil, keyEquivalent: "")) }
        let g = NSMenuItem(title: "Grab Text", action: #selector(grab), keyEquivalent: "g")
        g.keyEquivalentModifierMask = [.control, .option]
        g.target = self
        menu.addItem(g)
        if hotKey == nil { menu.addItem(NSMenuItem(title: "The shortcut \u{2303}\u{2325}G is used by another app", action: nil, keyEquivalent: "")) }
        menu.addItem(.separator())
        let k = NSMenuItem(title: "Keep Line Breaks", action: #selector(toggleBreaks), keyEquivalent: "")
        k.target = self
        k.state = keepBreaks ? .on : .off
        menu.addItem(k)
        menu.addItem(loginItem())
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit GrabText", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleBreaks() { keepBreaks.toggle() }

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
