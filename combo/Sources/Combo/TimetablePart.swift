import AppKit
import ComboCore
import Common
import SwiftUI

extension Timetable {
    /// Kept by the Timetable app; read by the widget and StudyPal.
    static func load(_ d: UserDefaults) -> Timetable { d.data(forKey: "lessons").flatMap { try? JSONDecoder().decode(Timetable.self, from: $0) } ?? Timetable() }
    func save(_ d: UserDefaults) { d.set(try? JSONEncoder().encode(self), forKey: "lessons") }
    static var shared: Timetable { Part.all.first { $0.id == "timetable" }.map { load($0.store) } ?? Timetable() }

    /// "Physics, until 9:40" or "Next: Maths at 10:00" or "Next: Chemistry on Wednesday at 8:30".
    func line(_ now: Date) -> (now: String?, next: String?) {
        let current = self.now(now).map { "\($0.name), until \(Lesson.time($0.end))" }
        let coming = next(now).map { n -> String in
            let cal = Calendar.current
            let when = cal.isDate(n.at, inSameDayAs: now) ? "at \(Lesson.time(n.lesson.start))"
                : cal.isDateInTomorrow(n.at) ? "tomorrow at \(Lesson.time(n.lesson.start))"
                : "on \(n.at.formatted(.dateTime.weekday(.wide))) at \(Lesson.time(n.lesson.start))"
            return "\(n.lesson.name) \(when)"
        }
        return (current, coming)
    }
}

/// The days of the week in the order of this Mac: Monday first in most places.
func weekdaysInOrder() -> [Int] { (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 } }
func weekdayName(_ wd: Int) -> String { Calendar.current.standaloneWeekdaySymbols[wd - 1] }

@MainActor
final class TimetableModel: ObservableObject {
    let store: UserDefaults
    @Published var table: Timetable
    init(_ store: UserDefaults) {
        self.store = store
        table = Timetable.load(store)
    }
    func add(_ l: Lesson) -> Bool {
        let ok = table.add(l)
        if ok { table.save(store) }
        return ok
    }
    func remove(_ id: UUID) {
        table.remove(id)
        table.save(store)
    }
    func update(_ id: UUID, _ name: String, _ start: Int, _ end: Int) -> Bool {
        let ok = table.update(id, name: name, start: start, end: end)
        if ok { table.save(store) }
        return ok
    }
    func copy(_ from: Int, _ to: Int) {
        table.copy(day: from, to: to)
        table.save(store)
    }
    func clear(_ day: Int) {
        table.clear(day: day)
        table.save(store)
    }
    /// The length chosen last, offered again.
    var lastLength: Int {
        get { store.integer(forKey: "length") == 0 ? 40 : store.integer(forKey: "length") }
        set { store.set(newValue, forKey: "length") }
    }
    func paste() -> Int {
        let read = Timetable.lines(NSPasteboard.general.string(forType: .string) ?? "")
        let n = read.filter { table.add($0) }.count
        table.save(store)
        return n
    }
    var text: String {
        weekdaysInOrder().flatMap { wd in table.day(wd).map { "\(Calendar.current.shortStandaloneWeekdaySymbols[wd - 1]) \(Lesson.time($0.start))-\(Lesson.time($0.end)) \($0.name)" } }.joined(separator: "\n")
    }
}

@MainActor
final class TimetableFeature: NSObject, Feature {
    let name = "Timetable"
    private let model: TimetableModel
    init(store: UserDefaults) { model = TimetableModel(store) }
    func start() {}
    func stop() {}

    func fill(_ menu: NSMenu) {
        let l = model.table.line(Date())
        if let n = l.now { menu.addItem(Agent.item("Now: \(n)", nil, nil)) }
        menu.addItem(Agent.item(l.next.map { "Next: \($0)" } ?? (model.table.lessons.isEmpty ? "No lessons yet" : "No more lessons"), nil, nil))
    }

    var settings: AnyView { AnyView(TimetableSettings(model: model)) }
}

struct TimetableSettings: View {
    @ObservedObject var model: TimetableModel
    @State private var note: String?

    var body: some View {
        let l = model.table.line(Date())
        Section {
            if let n = l.now { LabeledContent("Now") { Text(n) } }
            LabeledContent("Next") { Text(l.next ?? "Nothing yet").foregroundStyle(l.next == nil ? .secondary : .primary) }
        }
        Section {
            WeekGrid(model: model)
            HStack {
                if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Menu("More") {
                    Button("Add Lines from the Clipboard") { note = "\(model.paste()) added." }
                    Button("Copy All as Text") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(model.text, forType: .string)
                    }
                }
                .fixedSize()
                .help("One a line, such as \u{201C}Mon 9:00-9:40 Physics\u{201D} or \u{201C}Pazartesi 09.00-09.40 Fizik\u{201D}")
            }
        } header: {
            Text("Your week")
        } footer: {
            Text("Click a time to write what you do then; click it again to change or remove it. A day\u{2019}s name copies that day to others. The Lessons widget and the menu show what is now and next, and StudyPal offers these names for its rounds.")
                .foregroundStyle(.secondary)
        }
    }
}

/// A colour of its own for each name, the same every time.
func subjectColour(_ name: String) -> Color {
    let h = name.lowercased().unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
    return Color(hue: Double(h % 360) / 360, saturation: 0.5, brightness: 0.88)
}

/// What is being added or changed.
struct Slot: Equatable {
    var weekday: Int
    var start: Int
    var id: UUID?
}

/// The week as a calendar: a column a day, a row every half hour.
struct WeekGrid: View {
    @ObservedObject var model: TimetableModel
    @State private var editing: Slot?
    let row: CGFloat = 15

    /// From 7:00 to 23:00, or wider when a lesson is outside.
    private var hours: ClosedRange<Int> {
        let first = min(7, (model.table.lessons.map(\.start).min() ?? 24 * 60) / 60)
        let last = max(23, ((model.table.lessons.map(\.end).max() ?? 0) + 59) / 60)
        return first...last
    }

    var body: some View {
        let range = hours, days = weekdaysInOrder(), today = Calendar.current.component(.weekday, from: Date())
        let rows = (range.upperBound - range.lowerBound) * 2
        VStack(spacing: 4) {
            HStack(spacing: 2) {
                Color.clear.frame(width: 34, height: 1)
                ForEach(days, id: \.self) { wd in header(wd, today: wd == today, days: days) }
            }
            HStack(alignment: .top, spacing: 2) {
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { r in
                        Text(r % 2 == 0 ? "\(range.lowerBound + r / 2):00" : "").font(.system(size: 9)).monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 34, height: row, alignment: .topTrailing).offset(y: -5)
                    }
                }
                ForEach(days, id: \.self) { wd in column(wd, rows: rows, from: range.lowerBound * 60, today: wd == today) }
            }
        }
        .padding(.vertical, 4)
    }

    private func header(_ wd: Int, today: Bool, days: [Int]) -> some View {
        Menu {
            Section("Copy \(weekdayName(wd)) to") {
                ForEach(days.filter { $0 != wd }, id: \.self) { to in Button(weekdayName(to)) { model.copy(wd, to) } }
                Button("Every Other Weekday") { for to in 2...6 where to != wd { model.copy(wd, to) } }
            }
            Button("Clear \(weekdayName(wd))", role: .destructive) { model.clear(wd) }.disabled(model.table.day(wd).isEmpty)
        } label: {
            Text(Calendar.current.shortStandaloneWeekdaySymbols[wd - 1])
                .font(.caption.weight(today ? .bold : .medium))
                .foregroundStyle(today ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(maxWidth: .infinity)
        .help("Copy or clear \(weekdayName(wd))")
    }

    private func column(_ wd: Int, rows: Int, from: Int, today: Bool) -> some View {
        let lessons = model.table.day(wd)
        let open = editing?.weekday == wd
        let anchorY = CGFloat(((editing?.start ?? from) - from) / 30) * row
        return ZStack(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    let start = from + r * 30
                    Button { editing = Slot(weekday: wd, start: start) } label: {
                        Rectangle().fill(Color.primary.opacity(r % 2 == 0 ? 0.045 : 0.025))
                            .overlay(alignment: .top) { if r % 2 == 0 { Rectangle().fill(Color.primary.opacity(0.06)).frame(height: 0.5) } }
                            .frame(height: row)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(weekdayName(wd)), \(Lesson.time(start)): add")
                }
            }
            ForEach(lessons) { l in
                let c = subjectColour(l.name)
                Button { editing = Slot(weekday: wd, start: l.start, id: l.id) } label: {
                    HStack(spacing: 0) {
                        Rectangle().fill(c).frame(width: 3)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(l.name).font(.system(size: 10, weight: .semibold)).lineLimit(l.end - l.start >= 60 ? 2 : 1)
                            if l.end - l.start >= 45 { Text(Lesson.time(l.start)).font(.system(size: 9)).monospacedDigit().opacity(0.7) }
                        }
                        .padding(.horizontal, 3).padding(.top, 1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: max(row, CGFloat(l.end - l.start) / 30 * row - 1), alignment: .top)
                    .background(c.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(y: CGFloat(l.start - from) / 30 * row)
                .accessibilityLabel("\(l.name), \(weekdayName(wd)) \(Lesson.time(l.start)) to \(Lesson.time(l.end))")
            }
            if today {
                let c = Calendar.current, now = Date()
                let m = c.component(.hour, from: now) * 60 + c.component(.minute, from: now)
                if m >= from && m < from + rows * 30 {
                    Rectangle().fill(.tint).frame(height: 1.5).offset(y: CGFloat(m - from) / 30 * row).allowsHitTesting(false)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: CGFloat(rows) * row, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .popover(isPresented: Binding(get: { open }, set: { if !$0 { editing = nil } }),
                 attachmentAnchor: .rect(.rect(CGRect(x: 0, y: anchorY, width: 40, height: row))), arrowEdge: .trailing) {
            if let e = editing { SlotEditor(model: model, slot: e) { editing = nil } }
        }
    }
}

/// What happens at a time: a name, how long, and on which days.
struct SlotEditor: View {
    @ObservedObject var model: TimetableModel
    let slot: Slot
    let done: () -> Void
    @State private var name = ""
    @State private var start = 0
    @State private var length = 40
    @State private var days: Set<Int> = []
    @State private var problem: String?
    @FocusState private var typing: Bool

    private var lesson: Lesson? { slot.id.flatMap { id in model.table.lessons.first { $0.id == id } } }
    static let lengths = [15, 30, 40, 45, 50, 60, 90, 120]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(lesson == nil ? "\(weekdayName(slot.weekday)), \(Lesson.time(start))" : "Change \(lesson!.name)").font(.headline)
            TextField("What", text: $name, prompt: Text("What do you do then?")).focused($typing).onSubmit(save)
            let known = model.table.subjects.filter { $0.localizedCaseInsensitiveCompare(name) != .orderedSame }
            if !known.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(known.prefix(12), id: \.self) { s in
                            Button(s) { name = s }.buttonStyle(.plain)
                                .font(.callout).padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(subjectColour(s).opacity(0.3)))
                        }
                    }
                }
            }
            HStack {
                Text("Starts")
                Spacer()
                Stepper(Lesson.time(start), value: $start, in: 0...(24 * 60 - 15), step: 5).monospacedDigit()
            }
            Picker("Lasts", selection: $length) { ForEach(Self.lengths, id: \.self) { Text($0 < 60 ? "\($0) min" : $0 % 60 == 0 ? "\($0 / 60) h" : "1 h \($0 % 60) min").tag($0) } }
            if lesson == nil {
                VStack(alignment: .leading, spacing: 4) {
                    Text("On").font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(weekdaysInOrder(), id: \.self) { wd in
                            let on = days.contains(wd)
                            Button(String(Calendar.current.veryShortStandaloneWeekdaySymbols[wd - 1])) { if on { days.remove(wd) } else { days.insert(wd) } }
                                .buttonStyle(.plain)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(on ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.08))))
                                .foregroundStyle(on ? .white : .primary)
                                .accessibilityLabel(weekdayName(wd)).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(.red) }
            HStack {
                if let l = lesson {
                    Button("Remove", role: .destructive) { model.remove(l.id); done() }
                }
                Spacer()
                Button("Cancel", action: done).keyboardShortcut(.cancelAction)
                Button(lesson == nil ? "Add" : "Save", action: save).keyboardShortcut(.defaultAction).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 290)
        .onAppear {
            start = slot.start
            days = [slot.weekday]
            if let l = lesson {
                (name, length) = (l.name, l.end - l.start)
            } else {
                // as long as the last one, if it fits before what comes next
                let room = model.table.room(slot.weekday, from: slot.start)
                length = Self.lengths.filter { $0 <= room }.min { abs($0 - model.lastLength) < abs($1 - model.lastLength) } ?? min(room, 15)
            }
            typing = true
        }
    }

    private func save() {
        let end = min(24 * 60, start + length)
        if let l = lesson {
            guard model.update(l.id, name, start, end) else { problem = "That runs into something else on \(weekdayName(l.weekday))."; return }
        } else {
            let failed = days.sorted().filter { !model.add(Lesson(name, weekday: $0, start: start, end: end)) }
            if failed.count == days.count { problem = "That runs into something else."; return }
            model.lastLength = length
        }
        done()
    }
}
