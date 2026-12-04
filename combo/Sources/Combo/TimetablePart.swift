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
    @State private var day = Calendar.current.component(.weekday, from: Date())
    @State private var start = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date())!
    @State private var end = Calendar.current.date(bySettingHour: 9, minute: 40, second: 0, of: Date())!
    @State private var name = ""
    @State private var note: String?

    private func minutes(_ d: Date) -> Int { Calendar.current.component(.hour, from: d) * 60 + Calendar.current.component(.minute, from: d) }
    private func date(_ m: Int) -> Date { Calendar.current.date(bySettingHour: min(23, m / 60), minute: m % 60, second: 0, of: Date())! }

    /// After a lesson is added, the next one is suggested right after it, with the same length and a ten-minute break.
    private func add() {
        let a = minutes(start), b = minutes(end)
        guard model.add(Lesson(name, weekday: day, start: a, end: b)) else {
            note = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Give the lesson a name." : "The lesson must end after it starts."
            return
        }
        note = nil
        name = ""
        let length = b - a
        if b + 10 + length < 24 * 60 {
            start = date(b + 10)
            end = date(b + 10 + length)
        }
    }

    var body: some View {
        let l = model.table.line(Date())
        Section {
            if let n = l.now { LabeledContent("Now") { Text(n) } }
            LabeledContent("Next") { Text(l.next ?? "Nothing yet").foregroundStyle(l.next == nil ? .secondary : .primary) }
        } footer: {
            Text("The Lessons widget shows this on the desktop, and StudyPal offers these subjects for its rounds.").foregroundStyle(.secondary)
        }
        Section("Add a lesson") {
            Picker("Day", selection: $day) { ForEach(weekdaysInOrder(), id: \.self) { Text(weekdayName($0)).tag($0) } }
            DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
            DatePicker("Ends", selection: $end, displayedComponents: .hourAndMinute)
            TextField("Lesson", text: $name, prompt: Text("Physics")).onSubmit(add)
            HStack {
                Button("Add", action: add).keyboardShortcut(.defaultAction)
                if let note { Text(note).font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Menu("More") {
                    Button("Add Lines from the Clipboard") { note = "\(model.paste()) lessons added." }
                    Button("Copy All as Text") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(model.text, forType: .string)
                    }
                }
                .fixedSize()
                .help("One lesson a line, such as \u{201C}Mon 9:00-9:40 Physics\u{201D} or \u{201C}Pazartesi 09.00-09.40 Fizik\u{201D}")
            }
        }
        ForEach(weekdaysInOrder(), id: \.self) { wd in
            let lessons = model.table.day(wd)
            if !lessons.isEmpty {
                Section(weekdayName(wd)) {
                    ForEach(lessons) { lesson in
                        HStack {
                            Text("\(Lesson.time(lesson.start))\u{2013}\(Lesson.time(lesson.end))").monospacedDigit().foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                            Text(lesson.name)
                            Spacer()
                            Button { model.remove(lesson.id) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).foregroundStyle(.secondary).accessibilityLabel("Remove \(lesson.name)")
                        }
                    }
                }
            }
        }
    }
}
