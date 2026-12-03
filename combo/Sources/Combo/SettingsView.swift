import AppKit
import Common
import SwiftUI

struct SettingsView: View {
    @ObservedObject var parts: Parts
    @State var page: String? = "general"
    @AppStorage("menuQuick") private var quick = false
    @AppStorage("menuIcon") private var menuIcon = "comb"

    var body: some View {
        HStack(spacing: 0) {
            List(selection: $page) {
                Label("General", systemImage: "gearshape").tag("general")
                ForEach(Category.allCases) { g in
                    Section(g.title) {
                        ForEach(Part.of(g)) { p in
                            Label(p.name, systemImage: p.symbol)
                                .opacity(parts.running[p.id] == nil ? 0.45 : 1)
                                .tag(p.id)
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.primary.opacity(0.035))
            .frame(width: 184)
            Divider().opacity(0.6)
            Group {
                if let p = Part.all.first(where: { $0.id == page }) { detail(p) } else { general }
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
