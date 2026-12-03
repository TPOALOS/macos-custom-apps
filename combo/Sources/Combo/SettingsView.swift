import AppKit
import Common
import SwiftUI

struct SettingsView: View {
    @ObservedObject var parts: Parts
    @State var page: String? = "general"
    @State private var query = ""
    @State private var changes = 0                 // a shortcut was changed: look for clashes again
    @AppStorage("menuQuick") private var quick = false
    @AppStorage("menuIcon") private var menuIcon = "comb"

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

    private var general: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    if let i = Part.icon("combo") { Image(nsImage: i).resizable().interpolation(.high).frame(width: 60, height: 60).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Combo").font(.title2.weight(.semibold))
                        Text("Small apps in one. Turn on what you need; each app has its page on the left.").foregroundStyle(.secondary)
                    }
                }
                LoginRow()
            }
            ThemeSection()
            Section("Menu bar") {
                Picker("Icon", selection: $menuIcon) {
                    ForEach(MenuIcon.allCases) { i in Image(nsImage: i.image(filled: false)).accessibilityLabel(i.rawValue).tag(i.rawValue) }
                }
                .pickerStyle(.segmented)
                Toggle(isOn: $quick) {
                    Text("Also list every shortcut at the top")
                    Text("Otherwise the menu has one line for each kind of app")
                }
            }
            ForEach(Category.allCases) { g in Section(g.title) { ForEach(Part.of(g)) { row($0) } } }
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
