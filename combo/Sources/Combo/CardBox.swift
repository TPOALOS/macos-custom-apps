import AppKit
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

@MainActor
final class CardModel: ObservableObject {
    @Published private(set) var deck: Deck
    @Published var subject: String?                     // nil: all
    @Published var showing = false
    @Published var page = "learn"
    private let store: Store

    init(_ store: Store) {
        self.store = store
        deck = store.defaults.data(forKey: "deck").flatMap { try? JSONDecoder().decode(Deck.self, from: $0) } ?? Deck()
    }

    var due: [Card] { deck.due(now: Date(), subject: subject) }
    var dueCount: Int { deck.due(now: Date()).count }

    func answer(_ knew: Bool) {
        guard let c = due.first else { return }
        deck.answer(c.id, knew: knew, now: Date())
        showing = false
        save()
    }

    @discardableResult
    func add(_ front: String, _ back: String, _ subject: String) -> Bool {
        let ok = deck.add(front: front, back: back, subject: subject, now: Date())
        save()
        return ok
    }

    /// Lines from the clipboard: "question | answer".
    func paste(subject: String) -> Int {
        let l = Deck.lines(NSPasteboard.general.string(forType: .string) ?? "")
        let n = l.filter { deck.add(front: $0.front, back: $0.back, subject: subject, now: Date()) }.count
        save()
        return n
    }

    @discardableResult
    func update(_ id: UUID, _ front: String, _ back: String, _ subject: String) -> Bool {
        let ok = deck.update(id, front: front, back: back, subject: subject)
        save()
        return ok
    }

    /// -> how many cards were new.
    func add(_ ready: ReadyDeck) -> Int {
        let n = deck.add(ready, now: Date())
        if n > 0 { save() }
        objectWillChange.send()
        return n
    }

    /// How many cards of a ready deck are in the box already.
    func has(_ ready: ReadyDeck) -> Int {
        let have = Set(deck.cards.map { $0.subject.lowercased() + "\u{1F}" + $0.front.lowercased() })
        return ready.cards.filter { have.contains(ready.subject.lowercased() + "\u{1F}" + $0.front.lowercased()) }.count
    }

    func copyAll() -> Int {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(deck.text(subject: subject), forType: .string)
        return deck.cards.filter { subject == nil || $0.subject == subject }.count
    }

    func remove(_ c: Card) {
        deck.remove(c.id)
        save()
    }

    private func save() { store.set(try? JSONEncoder().encode(deck), forKey: "deck") }
}

struct CardView: View {
    @ObservedObject var model: CardModel
    @State private var front = ""
    @State private var back = ""
    @State private var newSubject = ""
    @State private var note: String?
    @State private var editing: UUID?

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("", selection: $model.page) { Text("Learn").tag("learn"); Text("Cards").tag("cards") }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                Picker("", selection: $model.subject) {
                    Text("All subjects").tag(String?.none)
                    ForEach(model.deck.subjects, id: \.self) { Text($0).tag(String?.some($0)) }
                }
                .labelsHidden().fixedSize()
            }
            if model.page == "learn" { learn } else { cards }
        }
        .padding(.horizontal, 16)
        .padding(.top, 30)
        .padding(.bottom, 14)
        .themed()
    }

    @ViewBuilder private var learn: some View {
        if let c = model.due.first {
            VStack(spacing: 14) {
                Text("\(model.due.count) to learn\(c.subject.isEmpty ? "" : " \u{00B7} \(c.subject)")").font(.caption).foregroundStyle(.secondary)
                Text(c.front).font(.system(size: 20, weight: .medium, design: .rounded)).multilineTextAlignment(.center).textSelection(.enabled)
                if model.showing {
                    Divider().frame(width: 80)
                    Text(c.back).font(.system(size: 18, design: .rounded)).foregroundStyle(.tint).multilineTextAlignment(.center).textSelection(.enabled).transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.05)))
            .animation(.smooth(duration: 0.25), value: model.showing)
            HStack {
                if model.showing {
                    Button("Not yet") { model.answer(false) }.keyboardShortcut("1", modifiers: [])
                    Spacer()
                    Text("1 or 2").font(.caption).foregroundStyle(.tertiary)
                    Spacer()
                    Button("I knew it") { model.answer(true) }.keyboardShortcut("2", modifiers: []).buttonStyle(Filled())
                } else {
                    Spacer()
                    Button("Show the Answer") { model.showing = true }.keyboardShortcut(.space, modifiers: []).buttonStyle(Filled())
                    Spacer()
                }
            }
            .controlSize(.large)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.seal").font(.system(size: 34)).foregroundStyle(.tint)
                Text(model.deck.cards.isEmpty ? "No cards yet" : "All done for now").font(.headline)
                Text(model.deck.cards.isEmpty ? "Add some under Cards." : "Cards you know come back after 1, 3, 7 and 16 days.").font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func edit(_ c: Card) {
        editing = c.id
        (front, back, newSubject) = (c.front, c.back, c.subject)
    }

    private func stopEditing() {
        editing = nil
        (front, back) = ("", "")
    }

    @ViewBuilder private var cards: some View {
        VStack(spacing: 6) {
            TextField("Question", text: $front)
            TextField("Answer", text: $back)
            HStack {
                TextField("Subject, like Physics", text: $newSubject)
                if editing != nil { Button("Cancel") { stopEditing() } }
                Button(editing == nil ? "Add" : "Save") {
                    let ok = editing.map { model.update($0, front, back, newSubject) } ?? model.add(front, back, newSubject)
                    if ok { stopEditing() }
                }
                .keyboardShortcut(.return, modifiers: [])
                .disabled(front.trimmingCharacters(in: .whitespaces).isEmpty || back.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            HStack {
                Button("Add Lines from the Clipboard") {
                    let n = model.paste(subject: newSubject)
                    note = n == 0 ? "Nothing found. One card a line: question | answer" : "\(n) added"
                }
                .buttonStyle(.link)
                Button("Copy All as Text") {
                    let n = model.copyAll()
                    note = n == 1 ? "1 card copied" : "\(n) cards copied"
                }
                .buttonStyle(.link)
                .disabled(model.deck.cards.isEmpty)
                Spacer()
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .textFieldStyle(.roundedBorder)
        List {
            ForEach(model.deck.cards.filter { model.subject == nil || $0.subject == model.subject }) { c in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.front).lineLimit(1).fontWeight(editing == c.id ? .semibold : .regular)
                        Text(c.back).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text("Box \(c.box)").font(.caption2).foregroundStyle(.tertiary)
                    Button { if editing == c.id { stopEditing() }; model.remove(c) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).help("Remove").accessibilityLabel("Remove \(c.front)")
                }
                .contentShape(Rectangle())
                .onTapGesture { edit(c) }
                .help("Click to change it")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

/// A button in the colour of the theme, the same in every window.
struct Filled: ButtonStyle {
    @Environment(\.colorScheme) private var scheme     // the colours of the theme are light in the dark
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(scheme == .dark ? Color(white: 0.1) : .white)
            .padding(.horizontal, 16).padding(.vertical, 7)
            .background(Capsule().fill(.tint))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
    }
}

/// Cards to learn, which come back later the better they are known.
@MainActor
final class CardBoxFeature: NSObject, Feature {
    let name = "CardBox"
    private let store: Store
    private var hotKey: HotKey!
    private var model: CardModel!
    private var panel: FloatPanel?

    init(store: UserDefaults) { self.store = Store(store, [:]) }

    func start() {
        model = CardModel(store)
        hotKey = HotKey(in: store.defaults, standard: Shortcut(key: kVK_ANSI_F, modifiers: controlKey | optionKey), press: { [weak self] in self?.toggle() })
    }

    func stop() {
        hotKey.remove()
        panel?.close()
        panel = nil
    }

    private var label: String { model.dueCount == 0 ? "Cards" : "Cards, \(model.dueCount) to learn" }

    var quick: [Quick] { [Quick(label, symbol: "rectangle.on.rectangle", shortcut: hotKey.shortcut, on: panel?.isVisible ?? false) { [weak self] in DispatchQueue.main.async { self?.toggle() } }] }

    var shortcuts: [(String, HotKey)] { [("Cards", hotKey)] }

    func fill(_ menu: NSMenu) {
        let i = ActionItem(panel?.isVisible == true ? "Hide the Cards" : "Learn") { [weak self] in DispatchQueue.main.async { self?.toggle() } }
        hotKey.shortcut?.show(in: i)
        menu.addItem(i)
        menu.addItem(Agent.item("\(model.dueCount) to learn now, \(model.deck.cards.count) in all", nil, nil))
    }

    var settings: AnyView { AnyView(CardBoxSettings(hotKey: hotKey, model: model, open: { [weak self] in self?.toggle() }).defaultAppStorage(store.defaults)) }

    func toggle() {
        if let panel, panel.isVisible { panel.orderOut(nil); return }
        let p = panel ?? {
            let p = FloatPanel.make("CardBox", size: NSSize(width: 400, height: 380), min: NSSize(width: 320, height: 300))
            p.contentView = NSHostingView(rootView: CardView(model: model))
            return p
        }()
        panel = p
        model.objectWillChange.send()                    // what is due has changed with the time
        p.showOnScreen()
    }
}

struct CardBoxSettings: View {
    let hotKey: HotKey
    @ObservedObject var model: CardModel
    let open: () -> Void
    @State private var note: String?

    var body: some View {
        Section {
            ForEach(ReadyDeck.all) { d in
                let have = model.has(d)
                HStack(spacing: 10) {
                    Image(systemName: d.symbol).foregroundStyle(.tint).frame(width: 22)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(d.title)
                        Text("\(d.subject) \u{B7} \(d.cards.count) cards").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if have == d.cards.count {
                        Label("In the box", systemImage: "checkmark").labelStyle(.titleAndIcon).font(.callout).foregroundStyle(.secondary)
                    } else {
                        Button(have == 0 ? "Add" : "Add \(d.cards.count - have) More") {
                            let n = model.add(d)
                            note = "\(n) cards of \(d.title) added. They are ready to learn."
                        }
                    }
                }
            }
            if let note {
                HStack {
                    Text(note).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Learn Now", action: open)
                }
            }
        } header: {
            Text("Ready-made cards")
        } footer: {
            Text("Formulas that physics and maths courses keep coming back to. They become your own cards: change or remove any of them.").foregroundStyle(.secondary)
        }
        Section("Cards") {
            ShortcutRow("Show and hide", hotKey)
            Text("A card you know comes back after 1, 3, 7 and then 16 days; one you do not know comes again at once. Space shows the answer, 1 and 2 answer. Click a card under Cards to change it. Cards are kept on this Mac.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
