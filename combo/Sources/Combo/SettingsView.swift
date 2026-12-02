import Common
import SwiftUI

struct SettingsView: View {
    @ObservedObject var parts: Parts
    @State var page: String? = "general"

    var body: some View {
        HStack(spacing: 0) {
            List(selection: $page) {
                Label { Text("General") } icon: { Image(systemName: "gearshape.fill").foregroundStyle(.secondary) }.tag("general")
                Section("Apps") {
                    ForEach(Part.all) { p in
                        Label { Text(p.name) } icon: { icon(p, 22) }
                            .opacity(parts.running[p.id] == nil ? 0.5 : 1)
                            .tag(p.id)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(Color.primary.opacity(0.04))
            .frame(width: 190)
            Divider()
            Group {
                if let p = Part.all.first(where: { $0.id == page }) { detail(p) } else { general }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 690, height: 590)
    }

    private func icon(_ p: Part, _ size: CGFloat) -> some View {
        Group {
            if let i = p.icon { Image(nsImage: i).resizable().interpolation(.high) } else { Image(systemName: "app") }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func toggle(_ p: Part) -> Binding<Bool> { Binding(get: { parts.running[p.id] != nil }, set: { parts.set($0, p) }) }

    private func row(_ p: Part, _ size: CGFloat) -> some View {
        Toggle(isOn: toggle(p)) {
            HStack(spacing: 10) {
                icon(p, size)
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
                    if let i = Part.icon("combo") { Image(nsImage: i).resizable().interpolation(.high).frame(width: 64, height: 64).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Combo").font(.title2.weight(.semibold))
                        Text("Seven small apps in one").foregroundStyle(.secondary)
                    }
                }
                LoginRow()
            }
            Section("Apps") { ForEach(Part.all) { row($0, 32) } }
        }
        .formStyle(.grouped)
    }

    private func detail(_ p: Part) -> some View {
        Form {
            Section {
                row(p, 40)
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
