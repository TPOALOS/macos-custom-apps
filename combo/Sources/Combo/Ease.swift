import AppKit
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

extension Notification.Name {
    /// Opens a page of the settings: the object is its id.
    static let comboPage = Notification.Name("Combo.page")
}

// MARK: - the command palette

struct Command: Identifiable {
    let id: Int
    let title: String
    let detail: String
    let symbol: String
    let run: () -> Void
}

@MainActor
final class PaletteModel: ObservableObject {
    @Published var query = "" { didSet { selected = 0 } }
    @Published var selected = 0
    var commands: [Command] = []
    var results: [Command] { Array(Finder.rank(query, commands.map { ($0.title, $0.detail) }).prefix(50).map { commands[$0] }) }
}

final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// Everything Combo can do, found by typing a few letters: ⌃⌥K.
@MainActor
final class Palette {
    private let parts: Parts
    private let open: (String?) -> Void
    private let welcome: () -> Void
    private let model = PaletteModel()
    private var panel: PalettePanel?
    private var hotKey: HotKey!
    private var keys: Any?
    private var menus: [NSMenu] = []          // the items run through the menus they are in
    private let observers = Observers()

    init(parts: Parts, open: @escaping (String?) -> Void, welcome: @escaping () -> Void) {
        (self.parts, self.open, self.welcome) = (parts, open, welcome)
        hotKey = HotKey(store: "palette", in: .standard, standard: Shortcut(key: kVK_ANSI_K, modifiers: controlKey | optionKey), press: { [weak self] in self?.toggle() })
    }

    var shortcut: HotKey { hotKey }

    /// What the menus of the apps offer now, then turning apps on and off and opening their settings.
    private func gather() -> [Command] {
        var out: [Command] = [], seen = Set<String>()
        menus = []
        func add(_ title: String, _ detail: String, _ symbol: String, _ run: @escaping () -> Void) {
            let t = title.replacingOccurrences(of: "\u{2026}", with: "").trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, seen.insert(t + "|" + detail).inserted else { return }
            out.append(Command(id: out.count, title: t, detail: detail, symbol: symbol, run: run))
        }
        func walk(_ m: NSMenu, _ p: Part) {
            m.delegate?.menuNeedsUpdate?(m)
            menus.append(m)
            for (i, item) in m.items.enumerated() where !item.isSeparatorItem {
                if let sub = item.submenu { walk(sub, p); continue }
                guard item.action != nil, item.isEnabled else { continue }
                add(item.title, p.name, p.symbol) { m.performActionForItem(at: i) }
            }
        }
        for p in Part.all {
            guard let f = parts.running[p.id] else { continue }
            for q in f.quick { add(q.title, p.name, q.symbol, q.action) }
            let m = NSMenu()
            f.fill(m)
            walk(m, p)
        }
        for p in Part.all {
            add("\(p.name) Settings", p.summary, p.symbol) { [weak self] in self?.open(p.id) }
            let on = parts.running[p.id] != nil
            add(on ? "Turn Off \(p.name)" : "Turn On \(p.name)", p.summary, on ? "power" : "power.circle") { [weak self] in self?.parts.set(!on, p) }
        }
        add("Combo Settings", "General", "gearshape") { [weak self] in self?.open("general") }
        add("All Shortcuts", "Combo", "command") { [weak self] in self?.open("shortcuts") }
        add("Welcome", "Choose a look, widgets and apps again", "hand.wave") { [weak self] in self?.welcome() }
        add("Check for a New Version", "Combo", "arrow.down.circle") { Updates.shared.check(force: true) }
        return out
    }

    func toggle() {
        if let panel, panel.isVisible { close(); return }
        model.commands = gather()
        model.query = ""
        let p = panel ?? make()
        panel = p
        if let s = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: s.midX - p.frame.width / 2, y: s.maxY - s.height * 0.22 - p.frame.height))
        }
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.panel?.isKeyWindow == true else { return e }
            let n = self.model.results.count
            switch Int(e.keyCode) {
            case kVK_DownArrow: if n > 0 { self.model.selected = (self.model.selected + 1) % n }; return nil
            case kVK_UpArrow: if n > 0 { self.model.selected = (self.model.selected - 1 + n) % n }; return nil
            case kVK_Return, kVK_ANSI_KeypadEnter: self.run(self.model.selected); return nil
            case kVK_Escape: self.close(); return nil
            default: return e
            }
        }
    }

    private func run(_ index: Int) {
        let r = model.results
        guard r.indices.contains(index) else { return }
        let c = r[index]
        close()
        DispatchQueue.main.async { c.run() }
    }

    private func close() {
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        panel?.orderOut(nil)
    }

    private func make() -> PalettePanel {
        let p = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 380), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .floating
        p.hasShadow = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = true
        let glass = NSVisualEffectView(frame: p.contentLayoutRect)
        glass.material = .popover
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 16
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        let host = NSHostingView(rootView: PaletteView(model: model) { [weak self] in self?.run($0) }.modifier(Themed()).background(Color.clear))
        host.frame = glass.bounds
        host.autoresizingMask = [.width, .height]
        glass.addSubview(host)
        p.contentView = glass
        observers.add(NSWindow.didResignKeyNotification) { [weak self] in if self?.panel?.isKeyWindow == false { self?.close() } }
        return p
    }
}

struct PaletteView: View {
    @ObservedObject var model: PaletteModel
    let run: (Int) -> Void
    @FocusState private var typing: Bool

    var body: some View {
        let results = model.results
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 18)).foregroundStyle(.secondary)
                TextField("", text: $model.query, prompt: Text("What would you like to do?")).textFieldStyle(.plain).font(.system(size: 20)).focused($typing)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            Divider().opacity(0.5)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(results.enumerated()), id: \.element.id) { i, c in
                            HStack(spacing: 12) {
                                Image(systemName: c.symbol).frame(width: 22).foregroundStyle(i == model.selected ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.title).lineLimit(1)
                                    Text(c.detail).font(.caption).lineLimit(1).opacity(0.65)
                                }
                                Spacer()
                                if i == model.selected { Image(systemName: "return").font(.caption).opacity(0.7) }
                            }
                            .foregroundStyle(i == model.selected ? .white : .primary)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(i == model.selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear)))
                            .contentShape(Rectangle())
                            .onTapGesture { run(i) }
                            .id(i)
                        }
                        if results.isEmpty { Text("Nothing found").foregroundStyle(.secondary).padding(30) }
                    }
                    .padding(8)
                }
                .onChange(of: model.selected) { scroll.scrollTo(model.selected) }
            }
            Divider().opacity(0.5)
            Text("\u{2191}\u{2193} to choose \u{B7} Return to do it \u{B7} Esc to close").font(.caption).foregroundStyle(.secondary).padding(.vertical, 7)
        }
        .onAppear { typing = true }
    }
}

// MARK: - new versions

/// Asks GitHub, at most once a day, whether a newer Combo is out. Nothing about this Mac is sent.
@MainActor
final class Updates: ObservableObject {
    static let shared = Updates()
    @Published var found: (version: String, page: String)?
    @Published var checking = false
    @Published var said: String?
    private let d = UserDefaults.standard

    static var current: Version { Version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0") ?? Version("0")! }
    var auto: Bool { d.object(forKey: "update.auto") == nil ? true : d.bool(forKey: "update.auto") }

    init() {
        if let v = d.string(forKey: "update.found"), let page = d.string(forKey: "update.page"), let found = Version(v), Self.current < found { self.found = (v, page) }
    }

    func check(force: Bool = false) {
        let last = d.object(forKey: "update.last") as? Date ?? .distantPast
        guard force || (auto && Date().timeIntervalSince(last) > 20 * 3600), !checking else { return }
        checking = true
        var r = URLRequest(url: URL(string: "https://api.github.com/repos/TPOALOS/macos-custom-apps/releases?per_page=30")!)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("Combo", forHTTPHeaderField: "User-Agent")
        r.timeoutInterval = 15
        URLSession.shared.dataTask(with: r) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let n = ok ? data.flatMap { Version.newer(in: $0, than: Self.current) } : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.checking = false
                    guard ok else { self.said = "GitHub could not be reached. Try again later."; return }
                    self.d.set(Date(), forKey: "update.last")
                    if let n {
                        self.found = (n.version.description, n.page)
                        self.d.set(n.version.description, forKey: "update.found")
                        self.d.set(n.page, forKey: "update.page")
                        self.said = nil
                    } else {
                        self.found = nil
                        self.said = "Combo \(Self.current) is the newest."
                    }
                }
            }
        }.resume()
    }

    func openPage() { if let p = found?.page, let u = URL(string: p), u.host == "github.com" { NSWorkspace.shared.open(u) } }
}

// MARK: - backup

@MainActor
enum Backups {
    static func save(parts: Parts) -> String? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Combo Settings \(Date().formatted(.iso8601.year().month().day())).combosettings"
        panel.allowedContentTypes = [.propertyList]
        panel.allowsOtherFileTypes = true
        panel.message = "Your looks, widgets, timetable, cards, notes and study rounds, in one file."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let apps = Dictionary(uniqueKeysWithValues: Part.all.map { ($0.id, UserDefaults.standard.persistentDomain(forName: $0.suite) ?? [:]) })
            let data = try Backup.make(apps: apps, app: UserDefaults.standard.dictionaryRepresentation(), version: Updates.current.description, now: Date())
            try data.write(to: url, options: .atomic)
            return "Saved as \(url.lastPathComponent)."
        } catch { return error.localizedDescription }
    }

    static func restore(parts: Parts) -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList, .data]
        panel.message = "Choose a file made with Back Up Settings."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let b = try Backup.read(Data(contentsOf: url), known: Set(Part.all.map(\.id)))
            let a = NSAlert()
            a.messageText = "Replace the settings of Combo?"
            a.informativeText = "Everything in Combo becomes as in \u{201C}\(url.lastPathComponent)\u{201D}\(b.version.isEmpty ? "" : ", from Combo \(b.version)"): looks, widgets, timetable, cards, notes and study rounds. What is in Combo now is replaced. The wallpaper and the rest of the Mac do not change."
            a.addButton(withTitle: "Replace")
            a.addButton(withTitle: "Cancel")
            guard a.runModal() == .alertFirstButtonReturn else { return nil }
            parts.stopAll()
            for p in Part.all { UserDefaults.standard.setPersistentDomain(b.apps[p.id] ?? [:], forName: p.suite) }
            for (k, v) in b.app { UserDefaults.standard.set(v, forKey: k) }
            parts.startAll()
            NotificationCenter.default.post(name: Theme.changed, object: nil)
            return "Settings brought back."
        } catch Backup.Problem.notABackup {
            return "That file is not a backup of Combo."
        } catch Backup.Problem.newerFormat {
            return "That backup comes from a newer Combo. Update Combo first."
        } catch { return error.localizedDescription }
    }
}

// MARK: - welcome

/// Three steps on the first start: a look, the widgets, the apps.
struct WelcomeView: View {
    @ObservedObject var parts: Parts
    let close: () -> Void
    @State var step = 0
    @State private var look = ""
    @State private var widgets: Set<String> = ["clock", "calendar"]
    @State private var applying = false

    private let widgetChoices: [(String, String, String)] = [("clock", "Clock", "clock"), ("calendar", "Calendar", "calendar"), ("lessons", "Lessons", "calendar.day.timeline.left"),
                                                             ("study", "Study rounds", "flame"), ("countdown", "Countdown", "hourglass"), ("note", "Note", "note.text"),
                                                             ("progress", "Day, week, year", "circle.circle"), ("world", "World clock", "globe"), ("battery", "Battery", "battery.75"),
                                                             ("system", "This Mac", "cpu")]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                ForEach(0..<3) { i in Capsule().fill(i <= step ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.12))).frame(height: 4) }
            }
            Group {
                switch step {
                case 0: looks
                case 1: widgetsStep
                default: apps
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            HStack {
                if step > 0 { Button("Back") { step -= 1 } }
                Spacer()
                Button("Skip") { finish() }.buttonStyle(.plain).foregroundStyle(.secondary)
                Button(step == 2 ? "Done" : "Next") { next() }.keyboardShortcut(.defaultAction).buttonStyle(Filled()).disabled(applying)
            }
        }
        .padding(24)
        .frame(width: 620, height: 520)
    }

    private var looks: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Welcome to Combo").font(.largeTitle.weight(.semibold))
            Text("Pick a look for your Mac: the wallpaper, light or dark, the widgets, Terminal and Combo itself change together. Undo is always there under Looks.")
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                    ForEach(Look.all) { l in
                        Button { look = look == l.id ? "" : l.id } label: {
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(LinearGradient(colors: l.sky.map(\.color), startPoint: .top, endPoint: .bottom))
                                    .overlay(alignment: .bottomTrailing) {
                                        HStack(spacing: 3) {
                                            Circle().fill(l.accent.color).frame(width: 9)
                                            if !l.oneColour { Circle().fill(l.accent2.color).frame(width: 9) }
                                        }.padding(6)
                                    }
                                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(look == l.id ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.12)), lineWidth: look == l.id ? 2.5 : 1))
                                    .frame(height: 56)
                                Text(l.name).font(.callout.weight(look == l.id ? .semibold : .regular))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(look == l.id ? .isSelected : [])
                    }
                }
                .padding(2)
            }
            Text(look.isEmpty ? "Or keep your Mac as it is: choose nothing and press Next." : "Next puts \(Look.find(look)!.name) on your Mac.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private var widgetsStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Widgets on the desktop").font(.title.weight(.semibold))
            Text("They sit on the wallpaper, under every window, in the style of the look. Choose any; you can change them later.").foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                ForEach(widgetChoices, id: \.0) { w in
                    let on = widgets.contains(w.0)
                    Button { if on { widgets.remove(w.0) } else { widgets.insert(w.0) } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: w.2).frame(width: 18)
                            Text(w.1)
                            Spacer()
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        }
                        .padding(10)
                        .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Color.primary.opacity(0.05))))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The apps you want").font(.title.weight(.semibold))
            Text("Each one is small. Tap to turn it on or off; press \u{2303}\u{2325}K at any time to find anything Combo can do.").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Category.allCases) { g in
                        Text(g.title).font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], spacing: 8) {
                            ForEach(Part.of(g)) { p in
                                let on = parts.running[p.id] != nil
                                Button { parts.set(!on, p) } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: p.symbol).frame(width: 18)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(p.name)
                                            Text(p.summary).font(.caption).lineLimit(1).opacity(0.7)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Color.primary.opacity(0.04))))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(p.how)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        }
    }

    private func next() {
        switch step {
        case 0:
            if !look.isEmpty {
                applying = true
                if parts.running["looks"] == nil, let p = Part.all.first(where: { $0.id == "looks" }) { parts.set(true, p) }
                (parts.running["looks"] as? LooksFeature)?.use(look)
                applying = false
            }
            step = 1
        case 1:
            if let p = Part.all.first(where: { $0.id == "widgets" }) {
                for w in WidgetKind.allCases { p.store.set(widgets.contains(w.rawValue), forKey: w.rawValue) }
                if !widgets.isEmpty, parts.running["widgets"] == nil { parts.set(true, p) }
            }
            step = 2
        default: finish()
        }
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "welcomed")
        close()
    }
}
