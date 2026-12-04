import AppKit
import ComboCore
import Common
import IOKit.ps
import SwiftUI

/// Small widgets on the desktop: above the wallpaper, below the icons and every window.
enum WidgetKind: String, CaseIterable, Identifiable {
    case clock, calendar, lessons, world, note, study, countdown, battery, system, progress
    var id: String { rawValue }
    var title: String { ["clock": "Clock", "calendar": "Calendar", "world": "World Clock", "note": "Note", "battery": "Battery", "system": "This Mac", "countdown": "Countdown", "progress": "Day, Week, Year", "lessons": "Lessons", "study": "Study Rounds"][rawValue]! }
    func size(_ unit: CGFloat) -> CGSize { WidgetLayout.size(rawValue, unit) }
}

/// What the widgets show, read every few seconds.
@MainActor
final class DeskModel: ObservableObject {
    @Published var now = Date()
    @Published var battery: (percent: Int, charging: Bool, minutes: Int?)?
    @Published var cpu = 0.0
    @Published var memory = 0.0
    @Published var diskFree: Int64 = 0
    @Published var look = Look.all[0]
    /// "look" lets the look choose the card; or one of the CardStyle names.
    @Published var style = "look"
    /// Everything is drawn for a unit of 160 points and scaled to the unit of the screen.
    @Published var scale: CGFloat = 1
    @Published var note = ""
    @Published var countdownTitle = "Exams"
    @Published var countdown: Date?
    @Published var zones = ["Europe/London", "America/New_York"]
    @Published var timetable = Timetable()
    @Published var stats: StudyStats?

    var card: CardStyle { CardStyle(rawValue: style) ?? look.card }
    /// Letters in the typeface of the look.
    func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let design: Font.Design = [.rounded: .rounded, .plain: .default, .serif: .serif, .mono: .monospaced][look.typeface]!
        return .system(size: size * scale, weight: weight, design: design)
    }
    /// The large numbers: the clock, the battery.
    var numberWeight: Font.Weight { [.thin, .light, .regular, .medium][min(3, max(0, look.weight))] }
    var ink: Color { look.dark ? Color(white: 0.96) : Color(white: 0.12) }
    var first: Color { look.accent.color }
    var second: Color { look.accent2.color }
    /// Text on a circle of the leading colour.
    var onAccent: Color { look.accent.contrast(.black) >= look.accent.contrast(.white) ? .black : .white }
    /// Both colours, for rings and bars; a look of one colour fades into itself.
    var blend: [Color] { look.oneColour ? [first.opacity(0.75), first] : [first, second] }
    private var previous: [UInt64]?
    private var last = Date.distantPast

    func tick() {
        now = Date()
        guard now.timeIntervalSince(last) >= 5 else { return }      // the rest changes slowly
        last = now
        refreshStudy()
        battery = readBattery()
        cpu = readCPU()
        memory = readMemory()
        diskFree = (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
    }

    /// The lessons from Timetable and the rounds from StudyPal, in their own settings.
    func refreshStudy() {
        let t = Timetable.shared
        if t != timetable { timetable = t }
        if let pal = Part.all.first(where: { $0.id == "studypal" })?.store {
            let s = StudyStats(history: pal.dictionary(forKey: "history") as? [String: Int] ?? [:], log: pal.dictionary(forKey: "log") as? [String: [String: Int]] ?? [:], now: now)
            if s != stats { stats = s }
        }
    }

    private func readBattery() -> (Int, Bool, Int?)? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for s in list {
            guard let d = IOPSGetPowerSourceDescription(blob, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let percent = d[kIOPSCurrentCapacityKey] as? Int else { continue }
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let minutes = (d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
            return (percent, charging, minutes)
        }
        return nil
    }

    /// Busy share of all cores since the last reading.
    private func readCPU() -> Double {
        var count: natural_t = 0, info: processor_info_array_t?, infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS, let info else { return cpu }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        var ticks = [UInt64](repeating: 0, count: 2)                 // busy, all
        for i in 0..<Int(count) {
            let b = Int(CPU_STATE_MAX) * i
            let user = UInt64(info[b + Int(CPU_STATE_USER)]), sys = UInt64(info[b + Int(CPU_STATE_SYSTEM)]), nice = UInt64(info[b + Int(CPU_STATE_NICE)]), idle = UInt64(info[b + Int(CPU_STATE_IDLE)])
            ticks[0] += user + sys + nice
            ticks[1] += user + sys + nice + idle
        }
        defer { previous = ticks }
        guard let p = previous, ticks[1] > p[1] else { return cpu }
        return Double(ticks[0] - p[0]) / Double(ticks[1] - p[1])
    }

    private func readMemory() -> Double {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let ok = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }
        guard ok == KERN_SUCCESS else { return memory }
        let page = Double(vm_kernel_page_size)
        let used = Double(UInt64(s.active_count) + UInt64(s.wire_count) + UInt64(s.compressor_page_count)) * page
        return min(1, used / Double(ProcessInfo.processInfo.physicalMemory))
    }
}

extension RGB {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
}

/// The card around each widget.
struct WidgetCard<Content: View>: View {
    @ObservedObject var model: DeskModel
    let content: Content
    init(_ model: DeskModel, @ViewBuilder content: () -> Content) {
        self.model = model
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26 * model.scale, style: .continuous)
        content
            .foregroundStyle(model.ink)
            .padding(18 * model.scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                switch model.card {
                case .tinted:
                    shape.fill(model.look.background.color.opacity(0.8)).overlay(shape.strokeBorder(model.first.opacity(0.22)))
                case .glass:
                    shape.fill(.clear).overlay(shape.strokeBorder(.white.opacity(model.look.dark ? 0.12 : 0.4)))
                case .outline:
                    shape.fill(model.look.background.color.opacity(0.18)).overlay(shape.strokeBorder(model.first.opacity(0.55), lineWidth: 1.2))
                case .clear:
                    EmptyView()
                }
            }
            .shadow(color: model.card == .clear ? (model.look.dark ? .black.opacity(0.45) : .white.opacity(0.6)) : .clear, radius: 3, y: 1)
    }
}

struct ClockWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.now.formatted(date: .omitted, time: .shortened))
                    .font(model.font(66, model.numberWeight)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                Text(model.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(model.font(16, .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(model.look.oneColour ? model.ink.opacity(0.7) : model.second)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

struct CalendarWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        let cal = Calendar.current
        let start = cal.date(from: cal.dateComponents([.year, .month], from: model.now))!
        let days = cal.range(of: .day, in: .month, for: start)!.count
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let today = cal.component(.day, from: model.now)
        let weeks = (lead + days + 6) / 7
        let names = (0..<7).map { cal.veryShortStandaloneWeekdaySymbols[($0 + cal.firstWeekday - 1) % 7] }
        WidgetCard(model) {
            VStack(alignment: .leading, spacing: 8 * model.scale) {
                Text(model.now.formatted(.dateTime.month(.wide).year())).font(model.font(17, .semibold)).foregroundStyle(model.first)
                Grid(horizontalSpacing: 4 * model.scale, verticalSpacing: 0) {
                    GridRow { ForEach(0..<7, id: \.self) { Text(names[$0]).font(model.font(12, .semibold)).opacity(0.5).frame(maxWidth: .infinity) } }
                    ForEach(0..<weeks, id: \.self) { week in
                        GridRow {
                            ForEach(0..<7, id: \.self) { d in
                                let n = week * 7 + d - lead + 1
                                let weekend = cal.isDateInWeekend(cal.date(byAdding: .day, value: n - 1, to: start)!)
                                Text(n >= 1 && n <= days ? "\(n)" : "")
                                    .font(model.font(15, n == today ? .bold : .regular)).monospacedDigit()
                                    .foregroundStyle(n == today ? model.onAccent : weekend ? model.second.opacity(model.look.oneColour ? 0.6 : 1) : model.ink)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .background { if n == today { Circle().fill(model.first).frame(width: 30 * model.scale, height: 30 * model.scale) } }
                            }
                        }
                    }
                }
            }
        }
    }
}

struct Ring: View {
    let value: Double
    let colours: [Color]
    let width: CGFloat
    var body: some View {
        let v = max(0.001, min(1, value))
        ZStack {
            Circle().stroke(colours[0].opacity(0.2), lineWidth: width)
            Circle().trim(from: 0, to: v)
                .stroke(AngularGradient(colors: colours, center: .center, startAngle: .zero, endAngle: .degrees(360 * v)), style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct BatteryWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            if let b = model.battery {
                ZStack {
                    Ring(value: Double(b.percent) / 100, colours: b.percent <= 20 && !b.charging ? [.red, .red] : model.blend, width: 8 * model.scale)
                    VStack(spacing: 0) {
                        if b.charging { Image(systemName: "bolt.fill").font(.system(size: 12 * model.scale)).foregroundStyle(model.second) }
                        Text("\(b.percent)%").font(model.font(28, model.numberWeight)).monospacedDigit()
                        if let m = b.minutes { Text(String(format: "%d:%02d", m / 60, m % 60)).font(model.font(11)).opacity(0.6).monospacedDigit() }
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 4) { Image(systemName: "powerplug.fill"); Text("No battery").font(model.font(12)) }.opacity(0.7)
            }
        }
    }
}

/// The lesson now, how far it has gone, and the next one.
struct LessonsWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        let t = model.timetable, cal = Calendar.current
        WidgetCard(model) {
            VStack(alignment: .leading, spacing: 4 * model.scale) {
                if let l = t.now(model.now) {
                    let minute = cal.component(.hour, from: model.now) * 60 + cal.component(.minute, from: model.now)
                    let done = Double(minute - l.start) / Double(max(1, l.end - l.start))
                    Text("Now").font(model.font(12, .semibold)).foregroundStyle(model.first)
                    Text(l.name).font(model.font(24, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(model.first.opacity(0.18))
                            Capsule().fill(LinearGradient(colors: model.blend, startPoint: .leading, endPoint: .trailing)).frame(width: max(4, g.size.width * done))
                        }
                    }
                    .frame(height: 5 * model.scale)
                    HStack {
                        Text("until \(Lesson.time(l.end))")
                        Spacer()
                        if let n = t.next(model.now), cal.isDate(n.at, inSameDayAs: model.now) { Text("then \(n.lesson.name)").lineLimit(1) }
                    }
                    .font(model.font(12)).opacity(0.7)
                } else if let n = t.next(model.now) {
                    Text(cal.isDate(n.at, inSameDayAs: model.now) ? "Next" : cal.isDateInTomorrow(n.at) ? "Tomorrow" : n.at.formatted(.dateTime.weekday(.wide)))
                        .font(model.font(12, .semibold)).foregroundStyle(model.first)
                    Text(n.lesson.name).font(model.font(24, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                    let mins = Int(n.at.timeIntervalSince(model.now) / 60)
                    Text("\(Lesson.time(n.lesson.start))\u{2013}\(Lesson.time(n.lesson.end))" + (mins < 120 ? " \u{B7} in \(max(1, mins)) min" : ""))
                        .font(model.font(13, .medium)).foregroundStyle(model.look.oneColour ? model.ink.opacity(0.65) : model.second)
                } else {
                    Image(systemName: "calendar.day.timeline.left").font(.system(size: 22 * model.scale)).foregroundStyle(model.first)
                    Text("Add your lessons in Timetable").font(model.font(13)).opacity(0.6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// Rounds of study today and the days in a row.
struct StudyWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        let s = model.stats
        WidgetCard(model) {
            VStack(spacing: 0) {
                Text("Studied").font(model.font(12, .semibold)).foregroundStyle(model.first)
                Spacer(minLength: 0)
                Text("\(s?.today ?? 0)").font(model.font(48, model.numberWeight)).monospacedDigit().lineLimit(1)
                Text((s?.today ?? 0) == 1 ? "round today" : "rounds today").font(model.font(11)).opacity(0.65)
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill").font(.system(size: 10 * model.scale))
                    Text((s?.streak ?? 0) == 1 ? "1 day" : "\(s?.streak ?? 0) days")
                }
                .font(model.font(11, .semibold)).foregroundStyle(model.look.oneColour ? model.first : model.second)
                .accessibilityLabel("\(s?.streak ?? 0) days in a row")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Two other places on Earth, next to the time here.
struct WorldWidget: View {
    @ObservedObject var model: DeskModel
    func city(_ id: String) -> some View {
        let zone = TimeZone(identifier: id) ?? .current
        var f = Date.FormatStyle(date: .omitted, time: .shortened)
        f.timeZone = zone
        let hours = Double(zone.secondsFromGMT(for: model.now) - TimeZone.current.secondsFromGMT(for: model.now)) / 3600
        let diff = hours == 0 ? "Same time" : (hours > 0 ? "+" : "\u{2212}") + (hours.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(abs(hours)))h" : String(format: "%.1fh", abs(hours)))
        return VStack(alignment: .leading, spacing: 1) {
            Text(WorldWidget.name(id)).font(model.font(14, .semibold)).foregroundStyle(model.first).lineLimit(1)
            Text(model.now.formatted(f)).font(model.font(34, model.numberWeight)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(diff).font(model.font(12)).opacity(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
    static func name(_ id: String) -> String { (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ") }

    var body: some View {
        WidgetCard(model) {
            HStack(spacing: 14 * model.scale) {
                city(model.zones.first ?? "Europe/London")
                Rectangle().fill(model.second.opacity(0.35)).frame(width: 1).padding(.vertical, 6 * model.scale)
                city(model.zones.dropFirst().first ?? "America/New_York")
            }
        }
    }
}

/// A line to keep in sight: a goal, a reminder, a quote.
struct NoteWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            HStack(alignment: .top, spacing: 10 * model.scale) {
                Capsule().fill(LinearGradient(colors: model.blend, startPoint: .top, endPoint: .bottom)).frame(width: 3 * model.scale)
                Text(model.note.isEmpty ? "Write a note in the settings of Widgets" : model.note)
                    .font(model.font(18, .medium))
                    .opacity(model.note.isEmpty ? 0.5 : 1)
                    .lineLimit(3).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
    }
}

/// Days left until a day that matters.
struct CountdownWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            VStack(spacing: 0) {
                if let d = model.countdown {
                    let cal = Calendar.current
                    let days = cal.dateComponents([.day], from: cal.startOfDay(for: model.now), to: cal.startOfDay(for: d)).day ?? 0
                    Text(model.countdownTitle).font(model.font(13, .semibold)).foregroundStyle(model.first).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text("\(abs(days))").font(model.font(52, model.numberWeight)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    Text(days == 0 ? "today" : days > 0 ? (days == 1 ? "day left" : "days left") : (days == -1 ? "day ago" : "days ago"))
                        .font(model.font(12, .medium)).foregroundStyle(model.look.oneColour ? model.ink.opacity(0.65) : model.second)
                    Spacer(minLength: 0)
                } else {
                    Image(systemName: "calendar.badge.clock").font(.system(size: 26 * model.scale)).foregroundStyle(model.first)
                    Text("Choose a day in the settings").font(model.font(12)).multilineTextAlignment(.center).opacity(0.6).padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// How much of the day, the week and the year has gone: three rings.
struct ProgressWidget: View {
    @ObservedObject var model: DeskModel
    static func parts(_ now: Date, _ cal: Calendar = .current) -> (day: Double, week: Double, year: Double) {
        func share(_ unit: Calendar.Component) -> Double {
            guard let i = cal.dateInterval(of: unit, for: now) else { return 0 }
            return now.timeIntervalSince(i.start) / i.duration
        }
        return (share(.day), share(.weekOfYear), share(.year))
    }
    var body: some View {
        let p = Self.parts(model.now)
        let w = 7 * model.scale
        let third = model.look.accent.mix(model.look.accent2, 0.5).color
        WidgetCard(model) {
            HStack(spacing: 8 * model.scale) {
                ZStack {
                    Ring(value: p.year, colours: [third.opacity(0.8), third], width: w)
                    Ring(value: p.week, colours: [model.second.opacity(0.8), model.second], width: w).padding(w * 1.45)
                    Ring(value: p.day, colours: [model.first.opacity(0.8), model.first], width: w).padding(w * 2.9)
                }
                .aspectRatio(1, contentMode: .fit)
                VStack(alignment: .leading, spacing: 4 * model.scale) {
                    ForEach([("D", p.day, model.first), ("W", p.week, model.second), ("Y", p.year, third)], id: \.0) { t in
                        HStack(spacing: 3) { Circle().fill(t.2).frame(width: 5 * model.scale); Text("\(Int(t.1 * 100))%").monospacedDigit() }
                            .font(model.font(10, .medium))
                            .accessibilityLabel(["D": "Day", "W": "Week", "Y": "Year"][t.0]! + " \(Int(t.1 * 100)) percent")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct SystemWidget: View {
    @ObservedObject var model: DeskModel
    func bar(_ title: String, _ value: Double, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3 * model.scale) {
            HStack(spacing: 4) { Text(title).opacity(0.7); Spacer(minLength: 0); Text(text).monospacedDigit() }.font(model.font(12, .medium)).lineLimit(1).minimumScaleFactor(0.75)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(model.first.opacity(0.18))
                    Capsule().fill(LinearGradient(colors: model.blend, startPoint: .leading, endPoint: .trailing)).frame(width: max(4, g.size.width * min(1, value)))
                }
            }
            .frame(height: 6 * model.scale)
        }
    }

    var body: some View {
        WidgetCard(model) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                bar("CPU", model.cpu, "\(Int((model.cpu * 100).rounded()))%")
                Spacer(minLength: 0)
                bar("Memory", model.memory, "\(Int((model.memory * 100).rounded()))%")
                Spacer(minLength: 0)
                let total = Double((try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity) ?? 1)
                bar("Free", Double(model.diskFree) / max(1, total), ByteCountFormatter.string(fromByteCount: model.diskFree, countStyle: .file).replacingOccurrences(of: " ", with: "\u{2009}"))
                Spacer(minLength: 0)
            }
        }
    }
}

/// A clear window that shows through to the wallpaper; the glass style blurs what is behind it.
final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
}

@MainActor
final class WidgetsFeature: NSObject, Feature {
    let name = "Widgets"
    static let standard: [String: Any] = ["clock": true, "calendar": true, "battery": false, "system": false, "world": false, "note": false, "countdown": false, "progress": false, "lessons": false, "study": false,
                                          "note.text": "", "countdown.title": "Exams", "world.a": "Europe/London", "world.b": "America/New_York", "style": "look", "scale": 1.0, "arrange": false, "place": "look"]
    private let store: Store
    private let observers = Observers()
    private let model = DeskModel()
    private var panels: [WidgetKind: WidgetPanel] = [:]
    private var timer: Timer?

    init(store: UserDefaults) { self.store = Store(store, Self.standard) }

    func start() {
        apply()
        observers.settings { [weak self] in self?.apply() }
        observers.add(Theme.changed) { [weak self] in self?.apply() }
        observers.add(NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.apply() }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.model.tick() } }
        t.tolerance = 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
        model.tick()
    }

    func stop() {
        observers.removeAll()
        timer?.invalidate()
        panels.values.forEach { $0.close() }
        panels = [:]
    }

    /// Below the icons of the desktop and every window; while they are being arranged, above them, to be dragged.
    private var desktopLevel: NSWindow.Level { NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1) }

    /// The screen with the menu bar; its free part, without menu bar and Dock.
    private var screen: CGRect { (NSScreen.screens.first ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 875) }

    /// "look": where the look puts them; "left", "centre", "bottom"; "free": where they were dragged.
    private var place: String { store.string(forKey: "place") ?? "look" }

    private func apply() {
        model.refreshStudy()
        model.look = Look.find(UserDefaults.standard.string(forKey: "desk.look") ?? "") ?? Look.all[0]
        model.style = store.string(forKey: "style") ?? "look"
        model.note = store.string(forKey: "note.text") ?? ""
        model.countdownTitle = store.string(forKey: "countdown.title").flatMap { $0.isEmpty ? nil : $0 } ?? "Countdown"
        let when = store.double(forKey: "countdown.date")
        model.countdown = when > 0 ? Date(timeIntervalSince1970: when) : nil
        model.zones = [store.string(forKey: "world.a") ?? "Europe/London", store.string(forKey: "world.b") ?? "America/New_York"]
        let unit = WidgetLayout.unit(screen, size: min(1.3, max(0.8, store.double(forKey: "scale"))))
        model.scale = unit / 160
        let arrange = store.bool(forKey: "arrange")
        let on = WidgetKind.allCases.filter { store.bool(forKey: $0.rawValue) }
        let spot = place == "look" ? model.look.spot : Spot(rawValue: place)
        let frames = spot.map { WidgetLayout.frames(on.map(\.rawValue), in: screen, spot: $0, unit: unit) } ?? [:]
        for kind in WidgetKind.allCases {
            guard on.contains(kind) else {
                panels[kind]?.close()
                panels[kind] = nil
                continue
            }
            let p = panels[kind] ?? make(kind, unit: unit, at: frames[kind.rawValue])
            panels[kind] = p
            if let f = frames[kind.rawValue] { p.setFrame(f, display: true) } else if p.frame.size != kind.size(unit) { p.setContentSize(kind.size(unit)) }
            (p.contentView?.subviews.first as? NSVisualEffectView)?.isHidden = model.card != .glass
            (p.contentView?.subviews.first as? NSVisualEffectView)?.material = model.look.dark ? .hudWindow : .popover
            p.contentView?.layer?.cornerRadius = 26 * model.scale
            p.appearance = NSAppearance(named: model.look.dark ? .darkAqua : .aqua)
            p.level = arrange ? .floating : desktopLevel
            p.ignoresMouseEvents = !arrange
            p.isMovableByWindowBackground = arrange
            p.orderFrontRegardless()
        }
        if spot == nil { keepOnScreen(unit) }
    }

    private func make(_ kind: WidgetKind, unit: CGFloat, at frame: CGRect?) -> WidgetPanel {
        let size = kind.size(unit)
        let p = WidgetPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.cornerRadius = 26 * model.scale
        box.layer?.cornerCurve = .continuous
        box.layer?.masksToBounds = true
        box.autoresizingMask = [.width, .height]
        let glass = NSVisualEffectView(frame: box.bounds)
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.autoresizingMask = [.width, .height]
        box.addSubview(glass)
        let view: AnyView
        switch kind {
        case .clock: view = AnyView(ClockWidget(model: model))
        case .calendar: view = AnyView(CalendarWidget(model: model))
        case .battery: view = AnyView(BatteryWidget(model: model))
        case .system: view = AnyView(SystemWidget(model: model))
        case .world: view = AnyView(WorldWidget(model: model))
        case .note: view = AnyView(NoteWidget(model: model))
        case .countdown: view = AnyView(CountdownWidget(model: model))
        case .progress: view = AnyView(ProgressWidget(model: model))
        case .lessons: view = AnyView(LessonsWidget(model: model))
        case .study: view = AnyView(StudyWidget(model: model))
        }
        let host = NSHostingView(rootView: view)
        host.frame = box.bounds
        host.autoresizingMask = [.width, .height]
        box.addSubview(host)
        p.contentView = box
        if let frame { p.setFrame(frame, display: false) } else if !p.setFrameUsingName("Combo.widget." + kind.rawValue) {
            p.setFrameOrigin(NSPoint(x: screen.minX + 40, y: screen.maxY - 40 - size.height))
        }
        p.setFrameAutosaveName("Combo.widget." + kind.rawValue)
        return p
    }

    /// Only for widgets put by hand: one that is off every screen comes back.
    private func keepOnScreen(_ unit: CGFloat) {
        for (kind, p) in panels where !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(p.frame) }) {
            p.setFrameOrigin(NSPoint(x: screen.minX + 40, y: screen.maxY - kind.size(unit).height - 40))
        }
    }

    /// Dragging is putting them by hand: they stay where they were left until they are lined up again.
    private func arrange(_ on: Bool) {
        if on { store.set("free", forKey: "place") }
        store.set(on, forKey: "arrange")
    }

    func fill(_ menu: NSMenu) {
        let a = ActionItem(store.bool(forKey: "arrange") ? "Done Moving" : "Move by Hand") { [weak self] in
            guard let self else { return }
            self.arrange(!self.store.bool(forKey: "arrange"))
        }
        menu.addItem(a)
        if place == "free" { menu.addItem(ActionItem("Line Them Up") { [weak self] in self?.store.set("look", forKey: "place"); self?.store.set(false, forKey: "arrange") }) }
        for k in WidgetKind.allCases {
            let i = ActionItem(k.title) { [weak self] in
                guard let self else { return }
                self.store.set(!self.store.bool(forKey: k.rawValue), forKey: k.rawValue)
            }
            i.state = store.bool(forKey: k.rawValue) ? .on : .off
            menu.addItem(i)
        }
    }

    var settings: AnyView { AnyView(WidgetsSettings().defaultAppStorage(store.defaults)) }
}

struct WidgetsSettings: View {
    @AppStorage("clock") private var clock = true
    @AppStorage("calendar") private var calendar = true
    @AppStorage("battery") private var battery = false
    @AppStorage("system") private var system = false
    @AppStorage("style") private var style = "look"
    @AppStorage("scale") private var scale = 1.0
    @AppStorage("arrange") private var arrange = false
    @AppStorage("place") private var place = "look"
    @AppStorage("world") private var world = false
    @AppStorage("note") private var note = false
    @AppStorage("countdown") private var countdown = false
    @AppStorage("progress") private var progress = false
    @AppStorage("lessons") private var lessons = false
    @AppStorage("study") private var study = false
    @AppStorage("note.text") private var noteText = ""
    @AppStorage("countdown.title") private var countdownTitle = "Exams"
    @AppStorage("countdown.date") private var countdownDate = 0.0
    @AppStorage("world.a") private var zoneA = "Europe/London"
    @AppStorage("world.b") private var zoneB = "America/New_York"

    static let zones = ["America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York", "America/Sao_Paulo", "Europe/London", "Europe/Paris",
                        "Europe/Berlin", "Europe/Istanbul", "Europe/Moscow", "Asia/Dubai", "Asia/Kolkata", "Asia/Singapore", "Asia/Shanghai", "Asia/Seoul",
                        "Asia/Tokyo", "Australia/Sydney", "Pacific/Auckland"]

    private func zonePicker(_ title: String, _ value: Binding<String>) -> some View {
        Picker(title, selection: value) {
            ForEach(Self.zones + (Self.zones.contains(value.wrappedValue) ? [] : [value.wrappedValue]), id: \.self) { Text(WorldWidget.name($0)).tag($0) }
        }
    }

    var body: some View {
        Section {
            Toggle("Clock", isOn: $clock)
            Toggle("Calendar", isOn: $calendar)
            Toggle("Battery", isOn: $battery)
            Toggle("Processor, memory and disk", isOn: $system)
            Toggle("Day, week and year", isOn: $progress)
            Toggle(isOn: $lessons) { Text("Lessons"); Text("The lesson now and the next one, from Timetable") }
            Toggle(isOn: $study) { Text("Study rounds"); Text("Rounds of StudyPal today, and the days in a row") }
            Toggle("World clock", isOn: $world)
            if world {
                zonePicker("First city", $zoneA)
                zonePicker("Second city", $zoneB)
            }
            Toggle("Note", isOn: $note)
            if note { TextField("Note", text: $noteText, prompt: Text("A goal, a reminder, a quote"), axis: .vertical).lineLimit(1...3) }
            Toggle("Countdown", isOn: $countdown)
                .onChange(of: countdown) { if countdown && countdownDate == 0 { countdownDate = Calendar.current.date(byAdding: .day, value: 30, to: Calendar.current.startOfDay(for: Date()))!.timeIntervalSince1970 } }
            if countdown {
                TextField("For", text: $countdownTitle, prompt: Text("Exams"))
                DatePicker("Day", selection: Binding(get: { countdownDate > 0 ? Date(timeIntervalSince1970: countdownDate) : Calendar.current.date(byAdding: .day, value: 30, to: Date())! },
                                                     set: { countdownDate = $0.timeIntervalSince1970 }), displayedComponents: .date)
            }
        } header: {
            Text("On the desktop")
        } footer: {
            Text("They sit on the wallpaper, under every window. Their colours, letters, cards and place follow the look chosen under Looks, and their size follows the screen.").foregroundStyle(.secondary)
        }
        Section("Style") {
            Picker("Place", selection: $place) {
                Text("As the look").tag("look")
                ForEach(Spot.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
                Text("Where I put them").tag("free")
            }
            Picker("Card", selection: $style) {
                Text("As the look").tag("look")
                ForEach(CardStyle.allCases, id: \.self) { Text($0.title).tag($0.rawValue) }
            }
            Picker("Size", selection: $scale) { Text("Small").tag(0.85); Text("Medium").tag(1.0); Text("Large").tag(1.2) }.pickerStyle(.segmented)
            Toggle(isOn: Binding(get: { arrange }, set: { if $0 { place = "free" }; arrange = $0 })) {
                Text("Move them by hand")
                Text("While this is on, drag them where you like; they stay there until Place is set back")
            }
        }
    }
}
