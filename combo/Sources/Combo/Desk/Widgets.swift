import AppKit
import ComboCore
import Common
import IOKit.ps
import SwiftUI

/// Small widgets on the desktop: above the wallpaper, below the icons and every window.
enum WidgetKind: String, CaseIterable, Identifiable {
    case clock, calendar, battery, system
    var id: String { rawValue }
    var title: String { ["clock": "Clock", "calendar": "Calendar", "battery": "Battery", "system": "This Mac"][rawValue]! }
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
        battery = readBattery()
        cpu = readCPU()
        memory = readMemory()
        diskFree = (try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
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
    static let standard: [String: Any] = ["clock": true, "calendar": true, "battery": false, "system": false, "style": "look", "scale": 1.0, "arrange": false, "place": "look"]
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
        model.look = Look.find(UserDefaults.standard.string(forKey: "desk.look") ?? "") ?? Look.all[0]
        model.style = store.string(forKey: "style") ?? "look"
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

    var body: some View {
        Section {
            Toggle("Clock", isOn: $clock)
            Toggle("Calendar", isOn: $calendar)
            Toggle("Battery", isOn: $battery)
            Toggle("Processor, memory and disk", isOn: $system)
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
