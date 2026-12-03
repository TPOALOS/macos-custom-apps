import AppKit
import SwiftUI
import Carbon.HIToolbox
import Common
import IOKit.ps
import IOKit.pwr_mgt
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
public final class StayUpFeature: NSObject, NSMenuDelegate, Feature {
    public let name = "StayUp"
    private let embedded: Bool
    private let observers = Observers()

    public init(store: UserDefaults = .standard, embedded: Bool = false) {
        Prefs.d = Store(store, Prefs.standard)
        self.embedded = embedded
    }

    public var settings: AnyView { AnyView(SettingsView(hotKey: hotKey).defaultAppStorage(Prefs.d.defaults).environment(\.embedded, embedded)) }

    private let awake = Awake()
    private let hud = HUD()
    private var session: Session? { didSet { if (session != nil) != (oldValue != nil) { onChange?(session != nil) } } }
    /// Told when it turns on or off.
    public var onChange: ((Bool) -> Void)?
    private var note: String?
    private var item: NSStatusItem?
    private let menu = NSMenu()
    private var timer: Timer?
    private var hotKey: HotKey!
    private var display = true

    public func start() {
        display = Prefs.display
        if !embedded {
            let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            i.button?.imagePosition = .imageLeading
            i.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            i.button?.target = self
            i.button?.action = #selector(clicked)
            i.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
            item = i
        }
        menu.delegate = self
        update()
        hotKey = HotKey(in: Prefs.d.defaults, standard: Shortcut(key: kVK_ANSI_S, modifiers: controlKey | optionKey), press: { [weak self] in self?.toggle() })
        observers.settings { [weak self] in self?.apply() }
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        observers.add(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter) { [weak self] in self?.tick() }
    }

    public func stop() {
        observers.removeAll()
        timer?.invalidate()
        awake.stop()
        session = nil
        hotKey.remove()
        hud.hide()
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    private func apply() {
        if display != Prefs.display {
            display = Prefs.display
            if session != nil, !awake.start(display: display) { end("macOS refused") }
        }
        tick()
    }

    private func tick() {
        if let s = session {
            if s.isOver(at: Date()) { end(nil, say: "The time is over") }
            else if Rules.mustStop(readPower(), below: Prefs.battery) { end("Stopped: battery below \(Prefs.battery) %", say: "Battery below \(Prefs.battery) %") }
        }
        update()
    }

    private func end(_ why: String?, say: String? = nil) {
        awake.stop()
        session = nil
        note = why
        update()
        if Prefs.notify { hud.show(say.map { "\($0). The Mac may sleep again" } ?? "The Mac may sleep again", icon: .symbol("moon.zzz.fill"), for: 1.8) }
    }

    private func begin(_ minutes: Int?) {
        note = nil
        if Rules.mustStop(readPower(), below: Prefs.battery) {
            note = "Not started: battery below \(Prefs.battery) %"
            hud.show(note!, icon: .symbol("battery.25percent"), for: 2.5)
            return
        }
        session = awake.start(display: Prefs.display) ? Session(start: Date(), minutes: minutes) : nil
        if session == nil { note = "macOS refused" }
        update()
        if Prefs.notify, session != nil { hud.show(minutes.map { "Awake for " + Durations.title($0).lowercased() } ?? "Awake until you turn it off", icon: .symbol(Prefs.icon.on), for: 1.8) }
    }

    private func toggle() {
        if session != nil { end(nil) } else { begin(Prefs.quick) }
    }

    private func update() {
        let on = session != nil
        let name = on ? Prefs.icon.on : Prefs.icon.off
        item?.button?.image = NSImage(systemSymbolName: name, accessibilityDescription: on ? "StayUp, on" : "StayUp, off")
        let left = Prefs.time ? session?.short(at: Date()).map { " " + $0 } ?? "" : ""
        if let b = item?.button, b.title != left { b.title = left }
    }

    @objc private func clicked() {
        let e = NSApp.currentEvent
        let right = e?.type == .rightMouseDown || e?.modifierFlags.contains(.control) == true
        if Prefs.toggles, !right { toggle(); return }
        item?.menu = menu                   // for this click only: with a menu set, the button sends no action
        item?.button?.performClick(nil)
        item?.menu = nil
    }

    public func menuNeedsUpdate(_ menu: NSMenu) { Agent.fillSolo(menu, self) }

    public var quick: [Quick] {
        [Quick(session.flatMap { $0.remaining(at: Date()) }.map { "Awake for \($0)" } ?? "Keep Awake", symbol: Prefs.icon.off, shortcut: hotKey.shortcut, on: session != nil) { [weak self] in self?.toggle() }]
    }

    public var shortcuts: [(String, HotKey)] { [("Keep awake, on and off", hotKey)] }

    public func fill(_ menu: NSMenu) {
        tick()
        let head = session.map { s in s.remaining(at: Date()).map { "Awake for \($0)" } ?? "Awake until you turn it off" } ?? note ?? "Off"
        menu.addItem(Agent.item(head, nil, nil))
        menu.addItem(.separator())
        if session != nil { menu.addItem(Agent.item("Turn Off", self, #selector(turnOff))) }
        for minutes in Prefs.durations + [0] {
            let i = Agent.item(minutes == 0 ? "Until I Turn It Off" : Durations.title(minutes), self, #selector(turnOn(_:)))
            i.tag = minutes
            menu.addItem(i)
        }
    }

    @objc private func turnOn(_ sender: NSMenuItem) { begin(sender.tag == 0 ? nil : sender.tag) }
    @objc private func turnOff() { end(nil) }
}
