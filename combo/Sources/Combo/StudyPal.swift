import AppKit
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

@MainActor
final class PalModel: ObservableObject {
    @Published var focus = Focus(now: Date())
    @Published var bubble: String?
    @Published var blink = false
    @Published var cheer = false
    @Published var now = Date()
}

struct PalView: View {
    @ObservedObject var model: PalModel
    let store: UserDefaults
    @AppStorage("friend") private var friendID = "pip"
    @AppStorage("size") private var size = 64.0
    @Environment(\.accessibilityReduceMotion) private var still

    private var friend: Friend { Friend(rawValue: friendID) ?? .pip }

    private var mood: Mood {
        if model.cheer { return .happy }
        switch model.focus.state {
        case .running(.focus, _), .paused(.focus, _): return .reading
        case .running, .paused: return .sleeping
        default: return .idle
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            if let b = model.bubble {
                Text(b)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(white: 0.15))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white).shadow(color: .black.opacity(0.15), radius: 4, y: 1))
                    .frame(maxWidth: 170)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.scale(scale: 0.85, anchor: .bottom).combined(with: .opacity))
            }
            FriendView(friend: friend, mood: mood, colour: friend.colour(store.string(forKey: friend.colourKey) ?? ""), size: size, blink: model.blink)
                .offset(y: model.cheer && !still ? -8 : 0)
            if let left = model.focus.left(now: model.now) {
                HStack(spacing: 5) {
                    ZStack {
                        Circle().stroke(Color(white: 0.5).opacity(0.25), lineWidth: 2.5)
                        Circle().trim(from: 0, to: model.focus.progress(now: model.now)).stroke(Color(white: 0.3), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                    }
                    .frame(width: 11, height: 11)
                    Text(Focus.clock(left)).font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                    if case .paused = model.focus.state { Image(systemName: "pause.fill").font(.system(size: 8)) }
                }
                .foregroundStyle(Color(white: 0.2))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(.white.opacity(0.92)).shadow(color: .black.opacity(0.12), radius: 3, y: 1))
            }
        }
        .frame(width: 190, height: 200, alignment: .bottom)
        .animation(still ? nil : .spring(response: 0.35, dampingFraction: 0.6), value: model.cheer)
        .animation(still ? nil : .smooth(duration: 0.25), value: model.bubble)
        .animation(.smooth(duration: 0.15), value: model.blink)
    }
}

/// Moves Pip with a drag, and opens the menu with a click.
final class GrabView: NSView {
    var onClick: ((NSEvent) -> Void)?
    var area: () -> NSRect = { .zero }
    override func hitTest(_ point: NSPoint) -> NSView? { area().contains(convert(point, from: superview)) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let start = NSEvent.mouseLocation
        // a drag moves the window; a click without moving opens the menu
        while let e = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if e.type == .leftMouseUp { onClick?(event); return }
            let p = NSEvent.mouseLocation
            if hypot(p.x - start.x, p.y - start.y) > 3 {
                window?.performDrag(with: event)
                return
            }
        }
    }

    override func rightMouseDown(with event: NSEvent) { onClick?(event) }
}

/// A small friend on the screen that keeps time while you study.
@MainActor
final class StudyPalFeature: NSObject, Feature {
    let name = "StudyPal"
    static let standard: [String: Any] = ["focus": 25, "short": 5, "long": 15, "longAfter": 4, "friend": "pip", "size": 64.0, "continue": false, "shown": true]
    private let store: Store
    private let model: PalModel
    private let observers = Observers()
    private var hotKey: HotKey!
    private var panel: NSPanel?
    private var timer: Timer?
    private var nextBlink = Date()
    private var hush: DispatchWorkItem?

    init(store: UserDefaults) {
        self.store = Store(store, Self.standard)
        model = PalModel()
    }

    func start() {
        apply()
        let history = (store.defaults.dictionary(forKey: "history") as? [String: Int]) ?? [:]
        model.focus.restore(done: store.integer(forKey: "done"), day: store.string(forKey: "day") ?? "", now: Date(), history: history)
        hotKey = HotKey(in: store.defaults, standard: Shortcut(key: kVK_ANSI_P, modifiers: controlKey | optionKey), press: { [weak self] in self?.startOrPause() })
        observers.settings { [weak self] in self?.apply() }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if store.bool(forKey: "shown") { show() }
    }

    func stop() {
        observers.removeAll()
        timer?.invalidate()
        hotKey.remove()
        panel?.close()
        panel = nil
    }

    private func apply() {
        let f = model.focus
        var n = Focus(focus: Double(store.integer(forKey: "focus")), short: Double(store.integer(forKey: "short")), long: Double(store.integer(forKey: "long")),
                      longAfter: store.integer(forKey: "longAfter"), now: Date())
        guard n.minutes != f.minutes || n.longAfter != f.longAfter else { return }
        n.restore(done: f.done, day: f.day, now: Date(), history: f.history)
        if case .running(let k, _) = f.state { n.start(k, now: Date()) }        // a changed length counts from now
        model.focus = n
    }

    // MARK: the panel

    /// The name of the friend that was chosen.
    private var friendName: String { (Friend(rawValue: store.string(forKey: "friend") ?? "") ?? .pip).name }

    private func show() {
        store.set(true, forKey: "shown")
        if let panel { panel.orderFrontRegardless(); return }
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 190, height: 200), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        let host = NSHostingView(rootView: PalView(model: model, store: store.defaults).defaultAppStorage(store.defaults))
        host.sizingOptions = []
        let grab = GrabView()
        grab.area = { [weak self] in
            // only Pip and the clock take the pointer; the rest of the window lets clicks through to what is below
            let s = CGFloat(self?.store.double(forKey: "size") ?? 64)
            return NSRect(x: 95 - s * 0.6, y: 0, width: s * 1.2, height: s * 1.15 + 26)
        }
        grab.onClick = { [weak self] e in self?.popUp(e) }
        let box = NSView()
        for v in [host, grab] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            box.addSubview(v)
            NSLayoutConstraint.activate([v.leadingAnchor.constraint(equalTo: box.leadingAnchor), v.trailingAnchor.constraint(equalTo: box.trailingAnchor),
                                         v.topAnchor.constraint(equalTo: box.topAnchor), v.bottomAnchor.constraint(equalTo: box.bottomAnchor)])
        }
        p.contentView = box
        breathe(host)
        if !p.setFrameUsingName("StudyPal"), let f = NSScreen.main?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.maxX - 210, y: f.minY + 20)) }
        p.setFrameAutosaveName("StudyPal")
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(p.frame) }), let f = NSScreen.main?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.maxX - 210, y: f.minY + 20)) }
        p.orderFrontRegardless()
        panel = p
        say(["Hi! I\u{2019}m \(friendName).", "Ready when you are."].randomElement()!, for: 3)
    }

    /// A slow rise and fall, so that the friend seems alive. Core Animation does it, without work for the app.
    private func breathe(_ v: NSView) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        v.wantsLayer = true
        let a = CABasicAnimation(keyPath: "transform.translation.y")
        a.fromValue = 0
        a.toValue = 2.5
        a.duration = 1.8
        a.autoreverses = true
        a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        a.isRemovedOnCompletion = false
        v.layer?.add(a, forKey: "breathe")
    }

    private func hide() {
        store.set(false, forKey: "shown")
        panel?.orderOut(nil)
    }

    private func popUp(_ e: NSEvent) {
        let m = NSMenu()
        fill(m)
        m.addItem(.separator())
        let friends = NSMenuItem(title: "Friend", action: nil, keyEquivalent: "")
        friends.submenu = NSMenu()
        for f in Friend.allCases {
            let i = ActionItem(f.name) { [weak self] in self?.store.set(f.rawValue, forKey: "friend") }
            i.state = f.name == friendName ? .on : .off
            friends.submenu?.addItem(i)
        }
        m.addItem(friends)
        m.addItem(ActionItem("Hide \(friendName)") { [weak self] in self?.hide() })
        if let v = e.window?.contentView { m.popUp(positioning: nil, at: v.convert(e.locationInWindow, from: nil), in: v) }
    }

    // MARK: time

    private func tick() {
        let now = Date()
        model.now = now
        if let ended = model.focus.tick(now: now, continuing: store.bool(forKey: "continue")) { finished(ended) }
        save()
        if now >= nextBlink, panel?.isVisible == true {
            // a blink now and then; not while sleeping
            nextBlink = now.addingTimeInterval(.random(in: 2.5...6))
            model.blink = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in self?.model.blink = false }
        }
    }

    private func save() {
        if store.integer(forKey: "done") != model.focus.done { store.set(model.focus.done, forKey: "done") }
        if store.string(forKey: "day") != model.focus.day { store.set(model.focus.day, forKey: "day") }
        if (store.defaults.dictionary(forKey: "history") as? [String: Int]) ?? [:] != model.focus.history { store.set(model.focus.history, forKey: "history") }
    }

    private func finished(_ k: Focus.Kind) {
        if panel?.isVisible != true { show() }
        switch k {
        case .focus:
            cheer()
            let n = model.focus.done
            say((n == 1 ? "One round done!" : "\(n) rounds today!") + " " + (model.focus.following == .long ? "Time for a long break." : "Take a short break."), for: 6)
        case .short, .long: say(["Break\u{2019}s over. Ready?", "Back to it? Press \u{2303}\u{2325}P or click me."].randomElement()!, for: 6)
        }
    }

    private func cheer() {
        model.cheer = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.model.cheer = false }
    }

    private func say(_ text: String, for seconds: Double) {
        hush?.cancel()
        model.bubble = text
        let w = DispatchWorkItem { [weak self] in self?.model.bubble = nil }
        hush = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    private func startOrPause() {
        let now = Date()
        switch model.focus.state {
        case .running: model.focus.pause(now: now); say("Paused.", for: 2)
        case .paused: model.focus.resume(now: now); say("Let\u{2019}s go on.", for: 2)
        case .waiting(let k): begin(k)
        case .idle: begin(.focus)
        }
        if panel?.isVisible != true { show() }
    }

    private func begin(_ k: Focus.Kind) {
        model.focus.start(k, now: Date())
        let m = Int(model.focus.minutes[k] ?? 0)
        say(k == .focus ? ["Let\u{2019}s focus for \(m) minutes.", "You\u{2019}ve got this. \(m) minutes!", "Phone away, \(m) minutes."].randomElement()! : "Rest for \(m) minutes. Stretch a little!", for: 3)
    }

    // MARK: menus

    var quick: [Quick] {
        let title: String
        switch model.focus.state {
        case .running(let k, _): title = (k == .focus ? "Pause Focus" : "Pause the Break") + " (\(Focus.clock(model.focus.left(now: Date()) ?? 0)))"
        case .paused: title = "Go On"
        case .waiting(let k): title = k == .focus ? "Start Focus" : "Start the Break"
        case .idle: title = "Start Focus"
        }
        return [Quick(title, symbol: "timer", shortcut: hotKey.shortcut, on: { if case .running = model.focus.state { return true }; return false }()) { [weak self] in self?.startOrPause() }]
    }

    var shortcuts: [(String, HotKey)] { [("Study timer, start and pause", hotKey)] }

    func fill(_ menu: NSMenu) {
        for q in quick {
            let i = ActionItem(q.title) { q.action() }
            q.shortcut?.show(in: i)
            menu.addItem(i)
        }
        switch model.focus.state {
        case .running, .paused:
            menu.addItem(ActionItem("Skip to the Next") { [weak self] in
                guard let self, let k = self.model.focus.skip(now: Date()) else { return }
                self.finished(k)
            })
            menu.addItem(ActionItem("Stop") { [weak self] in self?.model.focus.stop() })
        case .waiting: menu.addItem(ActionItem("Stop") { [weak self] in self?.model.focus.stop() })
        case .idle: break
        }
        menu.addItem(Agent.item(model.focus.done == 1 ? "1 round today" : "\(model.focus.done) rounds today", nil, nil))
        if panel?.isVisible != true { menu.addItem(ActionItem("Show \(friendName)") { [weak self] in self?.show() }) }
    }

    var settings: AnyView { AnyView(StudyPalSettings(hotKey: hotKey, store: store.defaults, week: model.focus.week(now: Date())).defaultAppStorage(store.defaults)) }
}

struct StudyPalSettings: View {
    let hotKey: HotKey
    @AppStorage("friend") private var friendID = "pip"
    @AppStorage("size") private var size = 64.0
    @AppStorage("focus") private var focus = 25
    @AppStorage("short") private var short = 5
    @AppStorage("long") private var long = 15
    @AppStorage("longAfter") private var longAfter = 4
    @AppStorage("continue") private var continuing = false
    let store: UserDefaults
    var week: [(day: Date, rounds: Int)] = []
    @State private var more = false
    @State private var colourID = ""

    private var friend: Friend { Friend(rawValue: friendID) ?? .pip }

    var body: some View {
        Section {
            HStack(spacing: 10) {
                ForEach(Friend.allCases) { f in
                    FriendCard(friend: f, chosen: f == friend, colour: f.colour(store.string(forKey: f.colourKey) ?? "")) { friendID = f.rawValue }
                }
            }
            LabeledContent(friend == .girl ? "Hair" : friend == .cat ? "Fur" : "Colour") {
                Swatches(colours: friend.colours, chosen: colourID.isEmpty ? friend.colours[0].id : colourID) { set($0) }
            }
            Picker("Size", selection: $size) { Text("Small").tag(48.0); Text("Medium").tag(64.0); Text("Large").tag(84.0) }.pickerStyle(.segmented)
        } header: {
            Text("Your study friend")
        } footer: {
            Text("It sits on your screen and keeps you company. Drag it anywhere; click it to start, pause or hide it.").foregroundStyle(.secondary)
        }
        .onAppear { colourID = store.string(forKey: friend.colourKey) ?? "" }
        .onChange(of: friendID) { colourID = store.string(forKey: friend.colourKey) ?? "" }

        Section {
            ShortcutRow("Start or pause", hotKey)
            Picker("Study for", selection: $focus) { ForEach([15, 20, 25, 30, 45, 50, 60, 90], id: \.self) { Text("\($0) minutes").tag($0) } }
            Picker("Then rest for", selection: $short) { ForEach([3, 5, 10], id: \.self) { Text("\($0) minutes").tag($0) } }
            DisclosureGroup("More", isExpanded: $more) {
                Picker("A longer rest", selection: $long) { ForEach([10, 15, 20, 30], id: \.self) { Text("\($0) minutes").tag($0) } }
                Picker("After", selection: $longAfter) { ForEach([2, 3, 4, 5, 6], id: \.self) { Text("\($0) rounds").tag($0) } }
                Toggle("Start the next round by itself", isOn: $continuing)
            }
            if !week.isEmpty { Week(days: week) }
        } header: {
            Text("Study timer")
        } footer: {
            Text("You study for \(focus) minutes, then rest for \(short). After \(longAfter) rounds you get a longer rest of \(long) minutes. \(friend.name) reads while you study, sleeps while you rest and is glad when a round is done. No sound.")
                .foregroundStyle(.secondary)
        }
    }

    private func set(_ id: String) {
        colourID = id
        store.set(id, forKey: friend.colourKey)
    }
}

struct FriendCard: View {
    let friend: Friend
    let chosen: Bool
    let colour: Color
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 2) {
                FriendView(friend: friend, mood: chosen ? .happy : .idle, colour: colour, size: 54)
                Text(friend.name).font(.callout.weight(chosen ? .semibold : .regular))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(chosen ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(Color.primary.opacity(0.04))))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(friend.name), \(friend.kind)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct Swatches: View {
    let colours: [(id: String, name: String, colour: Color)]
    let chosen: String
    let choose: (String) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(colours, id: \.id) { c in
                Button { choose(c.id) } label: {
                    Circle().fill(c.colour).frame(width: 18, height: 18).padding(3)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(c.id == chosen ? 0.7 : 0.15), lineWidth: c.id == chosen ? 1.5 : 1))
                }
                .buttonStyle(.plain)
                .help(c.name)
                .accessibilityLabel(c.name)
                .accessibilityAddTraits(c.id == chosen ? .isSelected : [])
            }
        }
    }
}

/// Rounds of the last seven days, as small bars.
struct Week: View {
    let days: [(day: Date, rounds: Int)]

    var body: some View {
        let most = max(4, days.map(\.rounds).max() ?? 0), total = days.reduce(0) { $0 + $1.rounds }
        VStack(alignment: .leading, spacing: 8) {
            Text(total == 0 ? "No rounds yet this week" : total == 1 ? "1 round this week" : "\(total) rounds this week").font(.callout)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 4) {
                        Text(d.rounds > 0 ? "\(d.rounds)" : " ").font(.caption2).foregroundStyle(.secondary)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(i == days.count - 1 ? AnyShapeStyle(.tint) : AnyShapeStyle(.tint.opacity(0.45)))
                            .frame(height: max(3, 46 * CGFloat(d.rounds) / CGFloat(most)))
                        Text(d.day.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 80, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(days.map { "\($0.day.formatted(.dateTime.weekday(.wide))): \($0.rounds)" }.joined(separator: ", "))
    }
}
