import AppKit
import ComboCore
import Common
import SwiftUI

/// Reminds of breaks, without a sound.
@MainActor
final class BreakTimeFeature: NSObject, Feature {
    let name = "BreakTime"
    static let standard: [String: Any] = ["work": 20, "rest": 20, "dim": false, "place": "top"]
    private let store: Store
    private let observers = Observers()
    private let hud = HUD()
    private var breaks: Breaks
    private var timer: Timer?
    private var shades: [NSWindow] = []

    init(store: UserDefaults) {
        self.store = Store(store, Self.standard)
        breaks = Breaks(work: 1200, rest: 20, now: Date())
    }

    private var work: TimeInterval { TimeInterval(store.integer(forKey: "work") * 60) }
    private var rest: TimeInterval { TimeInterval(store.integer(forKey: "rest")) }
    private var place: HUD.Place { HUD.Place(rawValue: store.string(forKey: "place") ?? "") ?? .top }

    func start() {
        breaks = Breaks(work: work, rest: rest, now: Date())
        observers.settings { [weak self] in
            guard let self, self.breaks.work != max(60, self.work) || self.breaks.rest != max(5, self.rest) else { return }
            self.finish()
            self.breaks = Breaks(work: self.work, rest: self.rest, now: Date())
        }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        observers.removeAll()
        timer?.invalidate()
        finish()
    }

    private func tick() {
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        switch breaks.tick(now: Date(), idle: idle) {
        case .begin: begin()
        case .end: finish()
        case .none: if case .resting = breaks.phase { say() }
        }
    }

    private func begin() {
        if store.bool(forKey: "dim") { shade() }
        say()
    }

    private func say() {
        let left = Breaks.text(breaks.left(now: Date()) ?? 0)
        hud.show("Look away for a moment. \(left)", icon: .symbol("eyes"), place: place)
    }

    private func finish() {
        hud.hide()
        let old = shades
        shades = []
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.4
            old.forEach { $0.animator().alphaValue = 0 }
        } completionHandler: { MainActor.assumeIsolated { old.forEach { $0.close() } } }
    }

    /// Darker, but clicks still reach what is below.
    private func shade() {
        shades.forEach { $0.close() }
        shades = NSScreen.screens.map { s in
            let w = NSWindow(contentRect: s.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.backgroundColor = .black
            w.alphaValue = 0
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.orderFrontRegardless()
            return w
        }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.8
            shades.forEach { $0.animator().alphaValue = 0.55 }
        }
    }

    func fill(_ menu: NSMenu) {
        let now = Date()
        let head: String
        switch breaks.phase {
        case .working: head = "Next break in \(Breaks.text(breaks.left(now: now) ?? 0))"
        case .resting: head = "Break, \(Breaks.text(breaks.left(now: now) ?? 0)) left"
        case .paused: head = "Paused"
        }
        menu.addItem(Agent.item(head, nil, nil))
        menu.addItem(.separator())
        if case .resting = breaks.phase {
            menu.addItem(ActionItem("End the Break") { [weak self] in
                self?.breaks.skip(now: Date())
                self?.finish()
            })
        } else {
            menu.addItem(ActionItem("Break Now") { [weak self] in
                self?.breaks.startBreak(now: Date())
                self?.begin()
            })
            if breaks.phase != .paused { menu.addItem(ActionItem("Skip the Next Break") { [weak self] in self?.breaks.skip(now: Date()) }) }
        }
        let p = ActionItem("Pause") { [weak self] in
            self?.breaks.togglePause(now: Date())
            self?.finish()
        }
        p.state = breaks.phase == .paused ? .on : .off
        menu.addItem(p)
    }

    var settings: AnyView { AnyView(BreakTimeSettings().defaultAppStorage(store.defaults)) }
}

struct BreakTimeSettings: View {
    @AppStorage("work") private var work = 20
    @AppStorage("rest") private var rest = 20
    @AppStorage("dim") private var dim = false
    @AppStorage("place") private var place = "top"

    var body: some View {
        Section("Breaks") {
            Picker("Every", selection: $work) { ForEach([20, 30, 45, 60, 90], id: \.self) { Text("\($0) minutes").tag($0) } }
            Picker("For", selection: $rest) { Text("20 seconds").tag(20); Text("1 minute").tag(60); Text("3 minutes").tag(180); Text("5 minutes").tag(300) }
            Toggle("Darken the screen", isOn: $dim)
            Picker("Place of the message", selection: $place) { Text("Top of the screen").tag("top"); Text("Bottom of the screen").tag("bottom") }
            Text("Makes no sound. Time away from the Mac counts as a break.").font(.callout).foregroundStyle(.secondary)
        }
    }
}
