import AppKit
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

@MainActor
final class MathModel: ObservableObject {
    struct Line: Identifiable, Codable, Equatable {
        var id = UUID()
        let input: String
        let output: String
        let value: Double?
    }

    @Published var input = ""
    @Published private(set) var lines: [Line] = []
    @Published var focus = 0                             // changes when the field should take the keyboard
    private var calc: Calc
    private let store: Store
    private var back = 0

    init(_ store: Store) {
        self.store = store
        calc = Calc(degrees: store.bool(forKey: "degrees"))
        if let d = store.defaults.data(forKey: "lines"), let l = try? JSONDecoder().decode([Line].self, from: d) {
            lines = l
            for line in l where line.value != nil { _ = try? calc.run(line.input) }     // names and ans come back too
        }
    }

    var degrees: Bool {
        get { calc.degrees }
        set {
            calc.degrees = newValue
            store.set(newValue, forKey: "degrees")
            objectWillChange.send()
        }
    }

    var digits: Int { min(15, max(4, store.integer(forKey: "digits"))) }

    func run() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            let r = try calc.run(text)
            lines.append(Line(input: text, output: (r.name.map { "\($0) = " } ?? "") + Calc.pretty(r.value, digits: digits), value: r.value))
        } catch {
            lines.append(Line(input: text, output: error.localizedDescription, value: nil))
        }
        lines = Array(lines.suffix(60))
        input = ""
        back = 0
        save()
    }

    /// The arrow up brings back what was typed before.
    func previous(_ step: Int) {
        let typed = lines.map(\.input).reversed() as [String]
        guard !typed.isEmpty else { return }
        back = min(typed.count, max(0, back + step))
        input = back == 0 ? "" : typed[back - 1]
    }

    func insert(_ s: String) {
        input += (input.isEmpty || input.hasSuffix(" ") || input.hasSuffix("(") ? "" : " ") + s
        focus += 1
    }

    func copy(_ l: Line) {
        guard let v = l.value else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Calc.text(v, digits: digits), forType: .string)
    }

    func clear() {
        lines = []
        save()
    }

    private func save() { store.set(try? JSONEncoder().encode(lines), forKey: "lines") }
}

struct MathView: View {
    @ObservedObject var model: MathModel
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .trailing, spacing: 10) {
                    if model.lines.isEmpty {
                        Text("Try  2 sin(30)   or   m = 2   then   0.5 m 3^2\nConstants: c, h, qe, g, G, kB, NA \u{2026} in the menu below")
                            .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 30)
                    }
                    ForEach(model.lines) { l in
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(l.input).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                            Text(l.output)
                                .font(l.value == nil ? .callout : .system(size: 19, weight: .medium, design: .rounded))
                                .foregroundStyle(l.value == nil ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { model.copy(l) }
                        .help(l.value == nil ? "" : "Double-click to copy")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .defaultScrollAnchor(.bottom)
            Divider().opacity(0.5)
            HStack(spacing: 8) {
                TextField("Calculate", text: $model.input)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, design: .monospaced))
                    .focused($typing)
                    .onSubmit { model.run() }
                    .onKeyPress(.upArrow) { model.previous(1); return .handled }
                    .onKeyPress(.downArrow) { model.previous(-1); return .handled }
                Menu {
                    Section("Constants") {
                        ForEach(Calc.constants, id: \.name) { c in Button("\(c.name)  \u{2014}  \(c.title), \(Calc.pretty(c.value, digits: 6)) \(c.unit)") { model.insert(c.name) } }
                    }
                    Section("Functions") {
                        ForEach(["sqrt", "sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "exp", "abs"], id: \.self) { f in Button(f) { model.insert(f + "(") } }
                    }
                    Divider()
                    Button("Clear the List") { model.clear() }
                } label: { Image(systemName: "function") }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Constants and functions")
                Picker("", selection: Binding(get: { model.degrees }, set: { model.degrees = $0 })) { Text("Deg").tag(true); Text("Rad").tag(false) }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("Angles in degrees or radians")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .padding(.top, 22)
        .onAppear { typing = true }
        .onChange(of: model.focus) { typing = true }
        .themed()
    }
}

/// A calculator for maths and physics that is always at hand.
@MainActor
final class MathPadFeature: NSObject, Feature {
    let name = "MathPad"
    static let standard: [String: Any] = ["degrees": true, "digits": 10]
    private let store: Store
    private var hotKey: HotKey!
    private var model: MathModel?
    private var panel: FloatPanel?

    init(store: UserDefaults) { self.store = Store(store, Self.standard) }

    func start() { hotKey = HotKey(in: store.defaults, standard: Shortcut(key: kVK_ANSI_M, modifiers: controlKey | optionKey), press: { [weak self] in self?.toggle() }) }

    func stop() {
        hotKey.remove()
        panel?.close()
        (panel, model) = (nil, nil)
    }

    var quick: [Quick] { [Quick("Calculator", symbol: "function", shortcut: hotKey.shortcut, on: panel?.isVisible ?? false) { [weak self] in DispatchQueue.main.async { self?.toggle() } }] }

    var shortcuts: [(String, HotKey)] { [("Calculator", hotKey)] }

    func fill(_ menu: NSMenu) {
        let i = ActionItem(panel?.isVisible == true ? "Hide the Calculator" : "Show the Calculator") { [weak self] in DispatchQueue.main.async { self?.toggle() } }
        hotKey.shortcut?.show(in: i)
        menu.addItem(i)
    }

    var settings: AnyView { AnyView(MathPadSettings(hotKey: hotKey).defaultAppStorage(store.defaults)) }

    func toggle() {
        if let panel, panel.isVisible { panel.orderOut(nil); return }
        let m = model ?? MathModel(store)
        model = m
        let p = panel ?? {
            let p = FloatPanel.make("MathPad", size: NSSize(width: 340, height: 420), min: NSSize(width: 280, height: 260))
            p.contentView = NSHostingView(rootView: MathView(model: m))
            return p
        }()
        panel = p
        p.showOnScreen()
        m.focus += 1
    }
}

struct MathPadSettings: View {
    let hotKey: HotKey
    @AppStorage("digits") private var digits = 10
    @AppStorage("degrees") private var degrees = true

    var body: some View {
        Section("Calculator") {
            ShortcutRow("Show and hide", hotKey)
            Picker("Angles", selection: $degrees) { Text("Degrees").tag(true); Text("Radians").tag(false) }
            Picker("Significant digits", selection: $digits) { ForEach([4, 6, 8, 10, 12, 15], id: \.self) { Text("\($0)").tag($0) } }
            Text("Names keep results: m = 2, then 0.5 m 3^2. The arrow up brings back what was typed. 30\u{00B0} is always in degrees. A double click copies a result.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
