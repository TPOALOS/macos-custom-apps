import AppKit
import ComboCore
import Common
import SwiftUI

struct SettingsView: View {
    @ObservedObject var parts: Parts
    @State var page: String? = "general"
    @State private var query = ""
    @State private var changes = 0                 // a shortcut was changed: look for clashes again
    @AppStorage("menuQuick") private var quick = false
    @AppStorage("menuIcon") private var menuIcon = "comb"
    @AppStorage("desk.look") private var lookID = ""
    @AppStorage("update.auto") private var updateAuto = true
    @ObservedObject private var updates = Updates.shared
    @State private var said: String?
    /// Set by the app: the palette's shortcut, the welcome.
    static var palette: HotKey?
    static var welcome: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find an app", text: $query).textFieldStyle(.plain)
                if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear the search") }
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
            .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 4)
            List(selection: $page) {
                if query.isEmpty {
                    Label("General", systemImage: "gearshape").tag("general")
                    Label("Shortcuts", systemImage: "command").tag("shortcuts")
                }
                ForEach(Category.allCases) { g in
                    let found = Part.of(g).filter(matches)
                    if !found.isEmpty { Section(g.title) {
                        ForEach(found) { p in
                            Label(p.name, systemImage: p.symbol)
                                .opacity(parts.running[p.id] == nil ? 0.45 : 1)
                                .tag(p.id)
                        }
                    } }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.primary.opacity(0.035))
            }
            .frame(width: 190)
            Divider().opacity(0.6)
            Group {
                if let p = Part.all.first(where: { $0.id == page }) { detail(p) } else if page == "shortcuts" { shortcuts } else { general }
            }
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 690, height: Self.height)
        .onReceive(NotificationCenter.default.publisher(for: .comboPage)) { n in
            query = ""
            page = n.object as? String ?? "general"
        }
    }

    /// Never taller than the screen: a window cut by the bottom of the screen hides the top of its list.
    static var height: CGFloat {
        let room = (NSScreen.main?.visibleFrame.height ?? 800) - 70
        return max(380, min(600, room))
    }

    /// Name, what it is for and how it is used: "cat", "physics" and "window" all find something.
    private func matches(_ p: Part) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || [p.name, p.summary, p.how, p.group.title].contains { $0.localizedCaseInsensitiveContains(q) }
            || (p.id == "studypal" && ["cat", "kedi", "anime", "pomodoro", "timer"].contains { $0.localizedCaseInsensitiveContains(q) })
    }

    /// Every shortcut of the apps that are on, in one place.
    private var shortcuts: some View {
        let all = Part.all.compactMap { p in parts.running[p.id].map { (p, $0.shortcuts) } }.flatMap { p, list in list.map { (p, $0.0, $0.1) } }
        var owners: [Shortcut: [String]] = [:]
        for (p, title, k) in all { if let s = k.shortcut { owners[s, default: []].append("\(p.name), \(title.lowercased())") } }
        return Form {
            Section {
                Text("Each shortcut works in every app. Click one to change it; Escape cancels and Delete removes it.").foregroundStyle(.secondary)
                Toggle(isOn: $quick) {
                    Text("Also list them at the top of the menu")
                    Text("Otherwise the menu has one line for each kind of app")
                }
            }
            if let k = Self.palette {
                Section("Combo") { ShortcutRow("Find anything Combo can do", k, clash: k.shortcut.flatMap { owners[$0] }?.first) }
            }
            ForEach(Category.allCases) { g in
                let rows = all.filter { $0.0.group == g }
                if !rows.isEmpty {
                    Section(g.title) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                            let me = "\(r.0.name), \(r.1.lowercased())"
                            let others = r.2.shortcut.flatMap { owners[$0] }?.filter { $0 != me } ?? []
                            ShortcutRow("\(r.0.name): \(r.1)", r.2, clash: others.first)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .id(changes)
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in changes += 1 }
    }

    private func toggle(_ p: Part) -> Binding<Bool> { Binding(get: { parts.running[p.id] != nil }, set: { parts.set($0, p) }) }

    private func row(_ p: Part) -> some View {
        Toggle(isOn: toggle(p)) {
            HStack(spacing: 11) {
                Image(systemName: p.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name)
                    Text(p.summary).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(.switch)
    }

    /// One small tile per app: tap to turn it on or off.
    private func chip(_ p: Part) -> some View {
        let on = parts.running[p.id] != nil
        return Button { parts.set(!on, p) } label: {
            HStack(spacing: 7) {
                Image(systemName: p.symbol).font(.system(size: 12, weight: .medium)).frame(width: 16)
                Text(p.name).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(Color.primary.opacity(0.04))))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(on ? AnyShapeStyle(.tint.opacity(0.5)) : AnyShapeStyle(Color.primary.opacity(0.08))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(p.summary)
        .accessibilityLabel(p.name)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityHint(p.summary)
    }

    /// The sky of the look with its two colours on it.
    private func swatch(_ l: Look) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: l.sky.map(\.color), startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 3) {
                    Circle().fill(l.accent.color).frame(width: 9, height: 9)
                    if !l.oneColour { Circle().fill(l.accent2.color).frame(width: 9, height: 9) }
                }
                .padding(5)
            }
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
            .frame(width: 54, height: 34)
            .accessibilityHidden(true)
    }

    private var general: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    if let i = Part.icon("combo") { Image(nsImage: i).resizable().interpolation(.high).frame(width: 52, height: 52).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Combo").font(.title2.weight(.semibold))
                        Text("Small apps in one. Tap an app below to turn it on.").foregroundStyle(.secondary)
                    }
                }
                LoginRow()
            }
            Section {
                HStack(spacing: 12) {
                    if let l = Look.find(lookID) {
                        swatch(l)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l.name)
                            Text("Wallpaper, widgets, Terminal and these windows").font(.callout).foregroundStyle(.secondary)
                        }
                    } else {
                        Image(systemName: "paintpalette").font(.system(size: 18)).foregroundStyle(.tint).frame(width: 54, height: 34)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("No theme yet")
                            Text("Pick one of \(Look.all.count) ready looks; everything follows it").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button(lookID.isEmpty ? "Choose\u{2026}" : "Change\u{2026}") { page = "looks" }
                }
                Picker("Menu bar icon", selection: $menuIcon) {
                    ForEach(MenuIcon.allCases) { i in Image(nsImage: i.image(filled: false)).accessibilityLabel(i.rawValue).tag(i.rawValue) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Theme")
            }
            Section {
                HStack {
                    Label("Find anything", systemImage: "magnifyingglass")
                    Spacer()
                    Text(Self.palette?.shortcut?.text ?? "\u{2303}\u{2325}K").foregroundStyle(.secondary).monospaced()
                }
                HStack {
                    Button("Show the Welcome") { Self.welcome() }
                    Spacer()
                    Button("Back Up\u{2026}") { said = Backups.save(parts: parts) }
                    Button("Restore\u{2026}") { said = Backups.restore(parts: parts) }
                }
                if let said { Text(said).font(.callout).foregroundStyle(.secondary) }
            } header: {
                Text("Help and backup")
            } footer: {
                Text("A backup holds the settings of every app in Combo: looks, widgets, timetable, cards, notes and study rounds.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                if let f = updates.found {
                    HStack {
                        Label("Combo \(f.version) is out", systemImage: "arrow.down.circle.fill").foregroundStyle(.tint)
                        Spacer()
                        Button("Download") { updates.openPage() }.buttonStyle(Filled())
                    }
                }
                HStack {
                    Text("Combo \(Updates.current.description)")
                    Spacer()
                    if updates.checking { ProgressView().controlSize(.small) }
                    Button("Check Now") { updates.check(force: true) }.disabled(updates.checking)
                }
                Toggle(isOn: $updateAuto) {
                    Text("Look for new versions once a day")
                    Text("Asks GitHub for the list of Combo releases; nothing about this Mac is sent")
                }
                if let s = updates.said { Text(s).font(.callout).foregroundStyle(.secondary) }
            } header: {
                Text("Versions")
            }
            ForEach(Category.allCases) { g in
                Section(g.title) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 8)], spacing: 8) { ForEach(Part.of(g)) { chip($0) } }
                        .padding(.vertical, 2)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func detail(_ p: Part) -> some View {
        Form {
            Section {
                row(p)
                Text(p.how).foregroundStyle(.secondary)
                if p.alone {
                    Label("\(p.name) is also running by itself. Quit one of the two.", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                }
            }
            if let f = parts.running[p.id] { f.settings }
        }
        .formStyle(.grouped)
        .id(p.id)
    }
}
