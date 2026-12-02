import Common
import FineTuneCore
import SwiftUI

@MainActor
final class Model: ObservableObject {
    let tuner: Tuner
    @Published private(set) var problem: String?

    init(_ store: UserDefaults, _ preferences: Preferences = MacPreferences()) {
        tuner = Tuner(preferences, saved: store.data(forKey: "before")) { store.set($0, forKey: "before") }
    }

    func reload() { objectWillChange.send() }

    func set(_ t: Tweak, on: Bool) { done(tuner.set(t, on: on), t) }
    func set(_ t: Tweak, _ o: FineTuneCore.Option) { done(tuner.set(t, o), t) }

    private func done(_ ok: Bool, _ t: Tweak) {
        problem = ok ? nil : "macOS did not accept \u{201C}\(t.title)\u{201D}"
        reload()
    }

    func undo() {
        tuner.undo()
        reload()
    }

    /// Dock and Finder come back by themselves.
    func restart(_ r: Restart) {
        guard let name = r.process else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        p.arguments = [name]
        try? p.run()
        tuner.restarted(r)
        reload()
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model

    var body: some View {
        Section {
            ForEach(Restart.allCases.filter { model.tuner.waiting.contains($0) }, id: \.self) { r in
                if let name = r.process {
                    LabeledContent {
                        Button("Restart \(name)") { model.restart(r) }
                    } label: {
                        Text("\(name) has to restart to show the changes")
                        if r == .finder { Text("Let copies finish first") }
                    }
                }
            }
            if model.tuner.waiting.contains(.login) {
                Text("Some changes are seen in newly opened apps, or after you log in again").foregroundStyle(.secondary)
            }
            if let p = model.problem { Label(p, systemImage: "exclamationmark.triangle") }
            LabeledContent {
                Button("Undo All") { model.undo() }.disabled(model.tuner.changed == 0)
            } label: {
                Text(model.tuner.changed == 0 ? "Nothing changed" : model.tuner.changed == 1 ? "1 setting changed" : "\(model.tuner.changed) settings changed")
                Text("Undo brings back what was set before FineTune")
            }
            LoginRow()
        }
        ForEach(Tweaks.groups) { g in
            Section(g.id) { ForEach(g.tweaks) { row($0) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in model.reload() }
    }

    @ViewBuilder
    private func row(_ t: Tweak) -> some View {
        switch t.kind {
        case .toggle:
            Toggle(isOn: Binding(get: { model.tuner.isOn(t) }, set: { model.set(t, on: $0) })) {
                Text(t.title)
                if let n = t.note { Text(n) }
            }
        case .choice(let all):
            let now = model.tuner.option(t)
            Picker(selection: Binding(get: { now }, set: { if let o = $0 { model.set(t, o) } })) {
                if now == nil { Text("Something else").tag(FineTuneCore.Option?.none) }
                ForEach(all, id: \.self) { Text($0.title).tag(FineTuneCore.Option?.some($0)) }
            } label: {
                Text(t.title)
                if let n = t.note { Text(n) }
            }
        }
    }
}
