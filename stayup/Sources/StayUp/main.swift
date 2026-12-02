import AppKit
import IOKit.ps
import IOKit.pwr_mgt
import ServiceManagement
import StayUpCore

/// Asks the system not to fall asleep by itself. Closing the lid still puts the Mac to sleep.
final class Awake {
    private var id: IOPMAssertionID = 0
    private(set) var active = false

    func start(display: Bool) -> Bool {
        stop()
        let type = (display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep) as CFString
        active = IOPMAssertionCreateWithName(type, IOPMAssertionLevel(kIOPMAssertionLevelOn), "StayUp" as CFString, &id) == kIOReturnSuccess
        return active
    }

    func stop() {
        if active { IOPMAssertionRelease(id) }
        active = false
    }
}

func readPower() -> Power {
    guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return Power(onBattery: false, percent: nil) }
    let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] ?? []
    for s in list {
        guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
        return Power(onBattery: d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue, percent: d[kIOPSCurrentCapacityKey] as? Int)
    }
    return Power(onBattery: false, percent: nil)
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let awake = Awake()
    private var session: Session?
    private var note: String?
    private var item: NSStatusItem!
    private var timer: Timer?
    private var display: Bool {
        get { UserDefaults.standard.object(forKey: "display") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "display") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
    }

    func applicationWillTerminate(_ notification: Notification) { awake.stop() }

    private func tick() {
        guard let s = session else { return }
        if s.isOver(at: Date()) { end(nil) } else if Rules.mustStop(readPower()) { end("Stopped: battery below \(Rules.lowBattery) %") }
    }

    private func end(_ why: String?) {
        awake.stop()
        session = nil
        note = why
        update()
    }

    private func update() {
        let on = session != nil
        item.button?.image = NSImage(systemSymbolName: on ? "cup.and.saucer.fill" : "cup.and.saucer", accessibilityDescription: on ? "StayUp, on" : "StayUp, off")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        tick()
        menu.removeAllItems()
        let head = session.map { s in s.remaining(at: Date()).map { "Awake for \($0)" } ?? "Awake until you turn it off" } ?? note ?? "Off"
        menu.addItem(NSMenuItem(title: head, action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        if session != nil {
            let off = NSMenuItem(title: "Turn Off", action: #selector(turnOff), keyEquivalent: "")
            off.target = self
            menu.addItem(off)
        }
        for (title, minutes) in [("30 Minutes", 30), ("1 Hour", 60), ("2 Hours", 120), ("Until I Turn It Off", 0)] {
            let i = NSMenuItem(title: title, action: #selector(turnOn(_:)), keyEquivalent: "")
            i.target = self
            i.tag = minutes
            menu.addItem(i)
        }
        menu.addItem(.separator())
        let d = NSMenuItem(title: "Keep the Display On Too", action: #selector(toggleDisplay), keyEquivalent: "")
        d.target = self
        d.state = display ? .on : .off
        menu.addItem(d)
        menu.addItem(loginItem())
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit StayUp", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func turnOn(_ sender: NSMenuItem) {
        note = nil
        if Rules.mustStop(readPower()) { end("Not started: battery below \(Rules.lowBattery) %"); return }
        session = awake.start(display: display) ? Session(start: Date(), minutes: sender.tag == 0 ? nil : sender.tag) : nil
        if session == nil { note = "macOS refused" }
        update()
    }

    @objc private func turnOff() { end(nil) }

    @objc private func toggleDisplay() {
        display.toggle()
        if session != nil, !awake.start(display: display) { end("macOS refused") }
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
