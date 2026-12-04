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
    var size: CGSize { ["clock": CGSize(width: 230, height: 120), "calendar": CGSize(width: 230, height: 214), "battery": CGSize(width: 150, height: 150), "system": CGSize(width: 230, height: 150)][rawValue]! }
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
    @Published var style = "glass"
    @Published var scale: CGFloat = 1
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

    var ink: Color { model.style == "clear" || model.look.dark ? .white : Color(white: 0.12) }

    var body: some View {
        content
            .foregroundStyle(ink)
            .padding(16 * model.scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if model.style == "tinted" {
                    RoundedRectangle(cornerRadius: 22 * model.scale, style: .continuous).fill(model.look.background.color.opacity(0.78))
                        .overlay(RoundedRectangle(cornerRadius: 22 * model.scale, style: .continuous).strokeBorder(model.look.accent.color.opacity(0.25)))
                } else if model.style == "glass" {
                    RoundedRectangle(cornerRadius: 22 * model.scale, style: .continuous).fill(.clear)
                        .overlay(RoundedRectangle(cornerRadius: 22 * model.scale, style: .continuous).strokeBorder(.white.opacity(model.look.dark ? 0.12 : 0.35)))
                }
            }
            .shadow(color: model.style == "clear" ? .black.opacity(0.45) : .clear, radius: 3, y: 1)
    }
}

struct ClockWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            VStack(alignment: .leading, spacing: 2 * model.scale) {
                Text(model.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 46 * model.scale, weight: .thin, design: .rounded)).monospacedDigit()
                Text(model.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 13 * model.scale, weight: .medium)).opacity(0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
        let names = (0..<7).map { cal.veryShortStandaloneWeekdaySymbols[($0 + cal.firstWeekday - 1) % 7] }
        WidgetCard(model) {
            VStack(alignment: .leading, spacing: 6 * model.scale) {
                Text(model.now.formatted(.dateTime.month(.wide).year())).font(.system(size: 13 * model.scale, weight: .semibold)).foregroundStyle(model.look.accent.color)
                Grid(horizontalSpacing: 4 * model.scale, verticalSpacing: 3 * model.scale) {
                    GridRow { ForEach(0..<7, id: \.self) { Text(names[$0]).font(.system(size: 10 * model.scale, weight: .semibold)).opacity(0.5).frame(maxWidth: .infinity) } }
                    ForEach(0..<6, id: \.self) { week in
                        GridRow {
                            ForEach(0..<7, id: \.self) { d in
                                let n = week * 7 + d - lead + 1
                                Text(n >= 1 && n <= days ? "\(n)" : "")
                                    .font(.system(size: 11 * model.scale, weight: n == today ? .bold : .regular)).monospacedDigit()
                                    .foregroundStyle(n == today ? (model.look.dark ? Color.black : Color.white) : Color.primary.opacity(0))
                                    .overlay { if n != today && n >= 1 && n <= days { Text("\(n)").font(.system(size: 11 * model.scale)).monospacedDigit() } }
                                    .frame(maxWidth: .infinity, minHeight: 20 * model.scale)
                                    .background { if n == today { Circle().fill(model.look.accent.color).frame(width: 22 * model.scale, height: 22 * model.scale) } }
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
    let colour: Color
    let width: CGFloat
    var body: some View {
        ZStack {
            Circle().stroke(colour.opacity(0.2), lineWidth: width)
            Circle().trim(from: 0, to: max(0.001, min(1, value))).stroke(colour, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
    }
}

struct BatteryWidget: View {
    @ObservedObject var model: DeskModel
    var body: some View {
        WidgetCard(model) {
            if let b = model.battery {
                ZStack {
                    Ring(value: Double(b.percent) / 100, colour: b.percent <= 20 && !b.charging ? .red : model.look.accent.color, width: 7 * model.scale)
                    VStack(spacing: 0) {
                        if b.charging { Image(systemName: "bolt.fill").font(.system(size: 11 * model.scale)).foregroundStyle(model.look.accent.color) }
                        Text("\(b.percent)%").font(.system(size: 24 * model.scale, weight: .light, design: .rounded)).monospacedDigit()
                        if let m = b.minutes { Text(String(format: "%d:%02d", m / 60, m % 60)).font(.system(size: 10 * model.scale)).opacity(0.6).monospacedDigit() }
                    }
                }
                .padding(4 * model.scale)
            } else {
                VStack(spacing: 4) { Image(systemName: "powerplug.fill"); Text("No battery").font(.system(size: 12 * model.scale)) }.opacity(0.7)
            }
        }
    }
}

struct SystemWidget: View {
    @ObservedObject var model: DeskModel
    func bar(_ title: String, _ value: Double, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3 * model.scale) {
            HStack { Text(title).opacity(0.7); Spacer(); Text(text).monospacedDigit() }.font(.system(size: 11 * model.scale, weight: .medium))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.0)).background(Capsule().fill(model.look.accent.color.opacity(0.18)))
                    Capsule().fill(model.look.accent.color).frame(width: max(4, g.size.width * min(1, value)))
                }
            }
            .frame(height: 5 * model.scale)
        }
    }

    var body: some View {
        WidgetCard(model) {
            VStack(spacing: 10 * model.scale) {
                bar("Processor", model.cpu, "\(Int((model.cpu * 100).rounded()))%")
                bar("Memory", model.memory, "\(Int((model.memory * 100).rounded()))%")
                let total = Double((try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey]).volumeTotalCapacity) ?? 1)
                bar("Disk free", Double(model.diskFree) / max(1, total), ByteCountFormatter.string(fromByteCount: model.diskFree, countStyle: .file))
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
    static let standard: [String: Any] = ["clock": true, "calendar": true, "battery": false, "system": false, "style": "glass", "scale": 1.0, "arrange": false]
    private let store: Store
    private let observers = Observers()
    private let model = DeskModel()
    private var panels: [WidgetKind: WidgetPanel] = [:]
    private var timer: Timer?

    init(store: UserDefaults) { self.store = Store(store, Self.standard) }

    func start() {
        apply()
        observers.settings { [weak self] in self?.apply() }
        observers.add(NSApplication.didChangeScreenParametersNotification) { [weak self] in self?.keepOnScreen() }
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

    private func apply() {
        model.look = Look.find(UserDefaults.standard.string(forKey: "desk.look") ?? "") ?? Look.all[0]
        model.style = store.string(forKey: "style") ?? "glass"
        model.scale = CGFloat(min(1.4, max(0.8, store.double(forKey: "scale"))))
        let arrange = store.bool(forKey: "arrange")
        for (i, kind) in WidgetKind.allCases.enumerated() {
            guard store.bool(forKey: kind.rawValue) else {
                panels[kind]?.close()
                panels[kind] = nil
                continue
            }
            let p = panels[kind] ?? make(kind, index: i)
            panels[kind] = p
            let size = CGSize(width: kind.size.width * model.scale, height: kind.size.height * model.scale)
            if p.frame.size != size { p.setContentSize(size) }
            (p.contentView?.subviews.first as? NSVisualEffectView)?.isHidden = model.style != "glass"
            (p.contentView?.subviews.first as? NSVisualEffectView)?.material = model.look.dark ? .hudWindow : .popover
            p.appearance = NSAppearance(named: model.look.dark ? .darkAqua : .aqua)
            p.level = arrange ? .floating : desktopLevel
            p.ignoresMouseEvents = !arrange
            p.isMovableByWindowBackground = arrange
            p.orderFrontRegardless()
        }
        keepOnScreen()
    }

    private func make(_ kind: WidgetKind, index: Int) -> WidgetPanel {
        let size = kind.size
        let p = WidgetPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let box = NSView(frame: NSRect(origin: .zero, size: size))
        box.wantsLayer = true
        box.layer?.cornerRadius = 22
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
        if !p.setFrameUsingName("Combo.widget." + kind.rawValue), let f = NSScreen.main?.visibleFrame {
            // a column at the top right, one under the other
            let above = WidgetKind.allCases.prefix(index).reduce(CGFloat(0)) { $0 + $1.size.height + 14 }
            p.setFrameOrigin(NSPoint(x: f.maxX - size.width - 24, y: f.maxY - 24 - above - size.height))
        }
        p.setFrameAutosaveName("Combo.widget." + kind.rawValue)
        return p
    }

    private func keepOnScreen() {
        for (kind, p) in panels where !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(p.frame) }) {
            if let f = NSScreen.main?.visibleFrame { p.setFrameOrigin(NSPoint(x: f.maxX - kind.size.width - 24, y: f.maxY - kind.size.height - 24)) }
        }
        for p in panels.values { (p.contentView)?.layer?.cornerRadius = 22 * model.scale }
    }

    func fill(_ menu: NSMenu) {
        let a = ActionItem(store.bool(forKey: "arrange") ? "Done Arranging" : "Arrange the Widgets") { [weak self] in
            guard let self else { return }
            self.store.set(!self.store.bool(forKey: "arrange"), forKey: "arrange")
        }
        menu.addItem(a)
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
    @AppStorage("style") private var style = "glass"
    @AppStorage("scale") private var scale = 1.0
    @AppStorage("arrange") private var arrange = false

    var body: some View {
        Section {
            Toggle("Clock", isOn: $clock)
            Toggle("Calendar", isOn: $calendar)
            Toggle("Battery", isOn: $battery)
            Toggle("Processor, memory and disk", isOn: $system)
        } header: {
            Text("On the desktop")
        } footer: {
            Text("They sit on the wallpaper, under every window. Their colours follow the look chosen under Looks.").foregroundStyle(.secondary)
        }
        Section("Style") {
            Picker("Card", selection: $style) { Text("Glass").tag("glass"); Text("Tinted").tag("tinted"); Text("No card").tag("clear") }.pickerStyle(.segmented)
            Picker("Size", selection: $scale) { Text("Small").tag(0.85); Text("Medium").tag(1.0); Text("Large").tag(1.25) }.pickerStyle(.segmented)
            Toggle(isOn: $arrange) {
                Text("Arrange the widgets")
                Text("While this is on, drag them where you like; turn it off to put them back on the desktop")
            }
        }
    }
}
