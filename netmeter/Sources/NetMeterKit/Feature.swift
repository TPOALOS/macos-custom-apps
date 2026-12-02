import AppKit
import SwiftUI
import Common
import NetMeterCore

@MainActor
public final class NetMeterFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "NetMeter"
    private let embedded: Bool
    private let observers = Observers()

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        Prefs.d = Store(store, Prefs.standard)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView().defaultAppStorage(Prefs.d.defaults).environment(\.embedded, embedded)) }

    private var item: NSStatusItem!
    private var timer: Timer?
    private var last: [String: Counter] = [:]
    private var lastTime = ProcessInfo.processInfo.systemUptime
    private var rates = (down: 0.0, up: 0.0)
    private var total = Counter(down: 0, up: 0)

    public func start() {
        if Prefs.d.defaults.object(forKey: "showUpload") as? Bool == false {          // the setting of 0.1
            Prefs.d.defaults.set("down", forKey: "show")
        }
        Prefs.d.defaults.removeObject(forKey: "showUpload")
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        begin()
        draw()
        observers.settings { [weak self] in
            guard let self else { return }
            if self.timer?.timeInterval != Prefs.interval { self.begin() }
            self.draw()
        }
        // what came in while the Mac slept is not a speed
        observers.add(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter) { [weak self] in self?.begin() }
    }

    public func stop() {
        observers.removeAll()
        timer?.invalidate()
        NSStatusBar.system.removeStatusItem(item)
    }

    private func begin() {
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

    public func menuNeedsUpdate(_ menu: NSMenu) {
        guard embedded else { Agent.fillSolo(menu, self); return }
        menu.removeAllItems()
        fill(menu)
    }

    public func fill(_ menu: NSMenu) {
        menu.addItem(Agent.item("Since the start: \u{2193} \(Traffic.text(Double(total.down))), \u{2191} \(Traffic.text(Double(total.up)))", nil, nil))
        menu.addItem(Agent.item("Count From Zero", self, #selector(zero)))
    }

    @objc private func zero() { total = Counter(down: 0, up: 0) }
}
