import AppKit
import Common
import NetMeterCore

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var timer: Timer?
    private var last: [String: Counter] = [:]
    private var lastTime = ProcessInfo.processInfo.systemUptime
    private var rates = (down: 0.0, up: 0.0)
    private var total = Counter(down: 0, up: 0)
    private lazy var settings = SettingsWindow("NetMeter Settings") { SettingsView() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if UserDefaults.standard.object(forKey: "showUpload") as? Bool == false {          // the setting of 0.1
            UserDefaults.standard.set("down", forKey: "show")
        }
        UserDefaults.standard.removeObject(forKey: "showUpload")
        UserDefaults.standard.register(defaults: Prefs.standard)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        start()
        draw()
        Agent.onSettingsChange { [weak self] in
            guard let self else { return }
            if self.timer?.timeInterval != Prefs.interval { self.start() }
            self.draw()
        }
        // what came in while the Mac slept is not a speed
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
    }

    private func start() {
        timer?.invalidate()
        last = readCounters()
        lastTime = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: Prefs.interval, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = Prefs.interval / 8
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = readCounters(), time = ProcessInfo.processInfo.systemUptime
        let d = Traffic.between(last, now)
        rates = (Traffic.rate(d.down, over: time - lastTime), Traffic.rate(d.up, over: time - lastTime))
        (last, lastTime) = (now, time)
        total.down += d.down
        total.up += d.up
        draw()
    }

    private func draw() {
        let m = Meter(twoLines: Prefs.twoLines, down: Prefs.down, up: Prefs.up, bits: Prefs.bits, arrows: Prefs.arrows)
        item.button?.image = m.image(down: rates.down, up: rates.up)
        item.button?.setAccessibilityLabel("Down \(Traffic.text(rates.down, bits: Prefs.bits)) per second, up \(Traffic.text(rates.up, bits: Prefs.bits)) per second")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(Agent.item("Since the start: \u{2193} \(Traffic.text(Double(total.down))), \u{2191} \(Traffic.text(Double(total.up)))", nil, nil))
        menu.addItem(Agent.item("Count From Zero", self, #selector(zero)))
        Agent.addFooter(to: menu, name: "NetMeter", target: self, settings: #selector(openSettings))
    }

    @objc private func zero() { total = Counter(down: 0, up: 0) }
    @objc private func openSettings() { settings.show() }
}

MainActor.assumeIsolated { Agent.run(App()) }
