import AppKit
import NetMeterCore
import ServiceManagement

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var timer: Timer?
    private var last: [String: Counter] = [:]
    private var lastTime = ProcessInfo.processInfo.systemUptime
    private var total = Counter(down: 0, up: 0)
    private var showUpload: Bool {
        get { UserDefaults.standard.object(forKey: "showUpload") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "showUpload") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        last = readCounters()
        draw(0, 0)
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = readCounters(), time = ProcessInfo.processInfo.systemUptime
        let d = Traffic.between(last, now)
        let seconds = time - lastTime
        (last, lastTime) = (now, time)
        total.down += d.down
        total.up += d.up
        draw(Traffic.rate(d.down, over: seconds), Traffic.rate(d.up, over: seconds))
    }

    private func draw(_ down: Double, _ up: Double) {
        let d = "\u{2193} \(Traffic.text(down))/s", u = "\u{2191} \(Traffic.text(up))/s"
        item.button?.title = showUpload ? d + "  " + u : d
        item.button?.setAccessibilityLabel("Down \(Traffic.text(down)) per second, up \(Traffic.text(up)) per second")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(NSMenuItem(title: "Since the start: \u{2193} \(Traffic.text(Double(total.down))), \u{2191} \(Traffic.text(Double(total.up)))", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        let s = NSMenuItem(title: "Show Upload", action: #selector(toggleUpload), keyEquivalent: "")
        s.target = self
        s.state = showUpload ? .on : .off
        menu.addItem(s)
        menu.addItem(loginItem())
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit NetMeter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleUpload() {
        showUpload.toggle()
        tick()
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
