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
    static let standard: [String: Any] = ["focus": 25, "short": 5, "long": 15, "longAfter": 4, "friend": "pip", "size": 64.0, "continue": false, "shown": true, "subject": "", "calm": false, "calm.hide": [String](), "calm.start": "", "calm.end": ""]
    private let store: Store
    private let model: PalModel
    private let observers = Observers()
    private var hotKey: HotKey!
    private var panel: NSPanel?
    private var timer: Timer?
    private var nextBlink = Date()
    private var hush: DispatchWorkItem?
    /// Apps that focus mode hid, to show again when the round ends.
    private var hidden: [pid_t] = []
    private var focusing = false

    init(store: UserDefaults) {
        self.store = Store(store, Self.standard)
        model = PalModel()
    }

    func start() {
        apply()
        let history = (store.defaults.dictionary(forKey: "history") as? [String: Int]) ?? [:]
        let log = (store.defaults.dictionary(forKey: "log") as? [String: [String: Int]]) ?? [:]
        model.focus.restore(done: store.integer(forKey: "done"), day: store.string(forKey: "day") ?? "", now: Date(), history: history, log: log)
        model.focus.subject = store.string(forKey: "subject") ?? ""
        hotKey = HotKey(in: store.defaults, standard: Shortcut(key: kVK_ANSI_P, modifiers: controlKey | optionKey), press: { [weak self] in self?.startOrPause() })
        observers.settings { [weak self] in self?.apply() }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if store.bool(forKey: "shown") { show() }
    }

    func stop() {
        calm(false)
        observers.removeAll()
        timer?.invalidate()
        hotKey.remove()
        panel?.close()
        panel = nil
    }

    private func apply() {
        let subject = store.string(forKey: "subject") ?? ""
        if model.focus.subject != subject { model.focus.subject = subject }
        let f = model.focus
        var n = Focus(focus: Double(store.integer(forKey: "focus")), short: Double(store.integer(forKey: "short")), long: Double(store.integer(forKey: "long")),
                      longAfter: store.integer(forKey: "longAfter"), now: Date())
        guard n.minutes != f.minutes || n.longAfter != f.longAfter else { return }
        n.restore(done: f.done, day: f.day, now: Date(), history: f.history, log: f.log)
        n.subject = f.subject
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
        var on = false
        if case .running(.focus, _) = model.focus.state { on = true }
        if on != focusing { calm(on) }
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
        if (store.defaults.dictionary(forKey: "log") as? [String: [String: Int]]) ?? [:] != model.focus.log { store.set(model.focus.log, forKey: "log") }
    }

    /// Focus mode: while a round of focus runs, the chosen apps are hidden, and a shortcut of the Shortcuts app may run,
    /// for example one that turns on a Focus of macOS. When the round ends or pauses, the apps come back.
    private func calm(_ on: Bool) {
        guard on != focusing else { return }
        focusing = on
        guard store.bool(forKey: "calm") || !on else { return }
        if on {
            let ids = Set(store.defaults.stringArray(forKey: "calm.hide") ?? [])
            hidden = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier.map(ids.contains) == true && !$0.isHidden && $0.activationPolicy == .regular }
                .compactMap { $0.hide() ? $0.processIdentifier : nil }
            runShortcut(store.string(forKey: "calm.start") ?? "")
        } else {
            for pid in hidden { NSRunningApplication(processIdentifier: pid)?.unhide() }
            let had = !hidden.isEmpty
            hidden = []
            if store.bool(forKey: "calm") || had { runShortcut(store.string(forKey: "calm.end") ?? "") }
        }
    }

    /// Through the shortcuts tool of macOS, without a shell.
    private func runShortcut(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        p.arguments = ["run", n]
        try? p.run()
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
        let subjects = Self.subjects(store.defaults)
        if !subjects.isEmpty {
            let sub = NSMenu()
            for s in [""] + subjects {
                let i = ActionItem(s.isEmpty ? "Nothing in Particular" : s) { [weak self] in self?.store.set(s, forKey: "subject") }
                i.state = model.focus.subject == s ? .on : .off
                sub.addItem(i)
            }
            let item = NSMenuItem(title: "Studying: " + (model.focus.subject.isEmpty ? "anything" : model.focus.subject), action: nil, keyEquivalent: "")
            item.submenu = sub
            menu.addItem(item)
        }
        if panel?.isVisible != true { menu.addItem(ActionItem("Show \(friendName)") { [weak self] in self?.show() }) }
    }

    /// The lessons of Timetable, then what was studied before.
    static func subjects(_ d: UserDefaults) -> [String] {
        var seen = Set<String>(), out: [String] = []
        let logged = ((d.dictionary(forKey: "log") as? [String: [String: Int]]) ?? [:]).values.flatMap(\.keys).sorted()
        for s in Timetable.shared.subjects + logged where seen.insert(s.lowercased()).inserted { out.append(s) }
        return out
    }

    var settings: AnyView {
        let f = model.focus
        return AnyView(StudyPalSettings(hotKey: hotKey, store: store.defaults, week: f.week(now: Date()), stats: StudyStats(history: f.history, log: f.log, now: Date()),
                                        subjects: Self.subjects(store.defaults)).defaultAppStorage(store.defaults))
    }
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
    var stats: StudyStats?
    var subjects: [String] = []
    @AppStorage("subject") private var subject = ""
    @AppStorage("calm") private var calmOn = false
    @AppStorage("calm.start") private var calmStart = ""
    @AppStorage("calm.end") private var calmEnd = ""
    @State private var hide: [String] = []
    @State private var other = ""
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
        } header: {
            Text("Study timer")
        } footer: {
            Text("You study for \(focus) minutes, then rest for \(short). After \(longAfter) rounds you get a longer rest of \(long) minutes. \(friend.name) reads while you study, sleeps while you rest and is glad when a round is done. No sound.")
                .foregroundStyle(.secondary)
        }
        Section {
            Picker("Studying", selection: $subject) {
                Text("Nothing in particular").tag("")
                ForEach(subjects + (subject.isEmpty || subjects.contains(subject) ? [] : [subject]), id: \.self) { Text($0).tag($0) }
            }
            HStack {
                TextField("Another subject", text: $other, prompt: Text("Another subject")).onSubmit { if !other.trimmingCharacters(in: .whitespaces).isEmpty { subject = other.trimmingCharacters(in: .whitespaces); other = "" } }
                Button("Use") { subject = other.trimmingCharacters(in: .whitespaces); other = "" }.disabled(other.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let stats { StatsView(stats: stats) }
            if !week.isEmpty { Week(days: week) }
        } header: {
            Text("What you study")
        } footer: {
            Text("Each round of focus counts for the subject chosen here. The lessons of Timetable are offered first.").foregroundStyle(.secondary)
        }
        Section {
            Toggle(isOn: $calmOn) { Text("Focus mode"); Text("While a round of focus runs, the apps below are hidden; they come back when it ends or pauses") }
            if calmOn {
                AppChooser(chosen: $hide)
                TextField("Run a shortcut at the start", text: $calmStart, prompt: Text("Name in the Shortcuts app, if you like"))
                TextField("Run a shortcut at the end", text: $calmEnd, prompt: Text("Name in the Shortcuts app, if you like"))
            }
        } header: {
            Text("Focus mode")
        } footer: {
            Text("A shortcut can turn on a Focus of macOS, such as Do Not Disturb: make one in the Shortcuts app with \u{201C}Set Focus\u{201D} and give its name here.").foregroundStyle(.secondary)
        }
        .onAppear { hide = store.stringArray(forKey: "calm.hide") ?? [] }
        .onChange(of: hide) { store.set(hide, forKey: "calm.hide") }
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

/// Days in a row, the week, the last four weeks and the subjects.
struct StatsView: View {
    let stats: StudyStats
    func tile(_ value: String, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(label, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                tile(stats.streak == 1 ? "1 day" : "\(stats.streak) days", "In a row", "flame")
                tile(stats.best == 1 ? "1 day" : "\(stats.best) days", "Longest", "trophy")
                tile("\(stats.week)", "This week", "calendar")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Last four weeks").font(.caption).foregroundStyle(.secondary)
                let most = max(1, stats.month.max() ?? 1)
                HStack(spacing: 3) {
                    ForEach(Array(stats.month.enumerated()), id: \.offset) { _, n in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(n == 0 ? AnyShapeStyle(Color.primary.opacity(0.07)) : AnyShapeStyle(.tint.opacity(0.3 + 0.7 * Double(n) / Double(most))))
                            .frame(height: 16)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rounds on each of the last 28 days: " + stats.month.map(String.init).joined(separator: ", "))
            }
            if !stats.subjects.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("This week by subject").font(.caption).foregroundStyle(.secondary)
                    let most = stats.subjects.first!.rounds
                    ForEach(stats.subjects, id: \.name) { s in
                        HStack(spacing: 8) {
                            Text(s.name).frame(width: 110, alignment: .leading).lineLimit(1)
                            GeometryReader { g in
                                Capsule().fill(.tint).frame(width: max(6, g.size.width * Double(s.rounds) / Double(most)))
                            }
                            .frame(height: 6)
                            Text("\(s.rounds)").monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
                        }
                        .font(.callout)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Apps to hide while focusing: the ones open now, and the ones chosen before.
struct AppChooser: View {
    @Binding var chosen: [String]
    struct App: Identifiable { let id: String; let name: String; let icon: NSImage? }

    var apps: [App] {
        var list: [String: App] = [:]
        for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular {
            guard let id = a.bundleIdentifier, id != Bundle.main.bundleIdentifier, !id.hasPrefix("com.apple.finder") else { continue }
            list[id] = App(id: id, name: a.localizedName ?? id, icon: a.icon)
        }
        for id in chosen where list[id] == nil {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            list[id] = App(id: id, name: url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id,
                           icon: url.map { NSWorkspace.shared.icon(forFile: $0.path) })
        }
        return list.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        let all = apps
        VStack(alignment: .leading, spacing: 6) {
            Text("Hide while focusing").font(.callout)
            if all.isEmpty { Text("Open the apps that distract you, and they appear here.").font(.callout).foregroundStyle(.secondary) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
                ForEach(all) { a in
                    let on = chosen.contains(a.id)
                    Button { if on { chosen.removeAll { $0 == a.id } } else { chosen.append(a.id) } } label: {
                        HStack(spacing: 6) {
                            if let i = a.icon { Image(nsImage: i).resizable().frame(width: 18, height: 18) }
                            Text(a.name).lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(on ? 0.08 : 0.03)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(a.name)
                    .accessibilityValue(on ? "Hidden while focusing" : "Stays")
                }
            }
        }
    }
}
