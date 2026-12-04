import AppKit
import ComboCore
import Common
import SwiftUI

/// The Terminal profile of a look: background, text, cursor, selection and the 16 colours.
enum TerminalProfile {
    static func color(_ c: RGB) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1), requiringSecureCoding: false)
    }

    static func make(_ look: Look) -> [String: Any] {
        let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
        var p: [String: Any] = ["name": "Combo \(look.name)", "type": "Window Settings", "ProfileCurrentVersion": 2.07,
                                "FontAntialias": true, "UseBrightBold": true, "columnCount": 100, "rowCount": 30]
        p["BackgroundColor"] = color(look.background)
        p["TextColor"] = color(look.text)
        p["TextBoldColor"] = color(look.text)
        p["CursorColor"] = color(look.accent)
        p["SelectionColor"] = color(look.accent.mix(look.background, 0.65))
        for (i, c) in look.ansi.enumerated() { p["ANSI" + (i >= 8 ? "Bright" : "") + names[i % 8] + "Color"] = color(c) }
        if let font = NSFont(name: "SF Mono", size: 13) ?? NSFont.userFixedPitchFont(ofSize: 13) {
            p["Font"] = try? NSKeyedArchiver.archivedData(withRootObject: font, requiringSecureCoding: false)
        }
        return p
    }

    /// The same colours for iTerm2.
    static func iterm(_ look: Look) -> [String: Any] {
        func c(_ x: RGB) -> [String: Any] { ["Red Component": x.r, "Green Component": x.g, "Blue Component": x.b, "Alpha Component": 1.0, "Color Space": "sRGB"] }
        var p: [String: Any] = ["Background Color": c(look.background), "Foreground Color": c(look.text), "Bold Color": c(look.text),
                                "Cursor Color": c(look.accent), "Cursor Text Color": c(look.background), "Selection Color": c(look.accent.mix(look.background, 0.65)),
                                "Selected Text Color": c(look.text)]
        for (i, x) in look.ansi.enumerated() { p["Ansi \(i) Color"] = c(x) }
        return p
    }
}

/// Puts a look on the Mac and takes it off again. Every change is to a setting the user can make in System Settings.
@MainActor
final class Stylist {
    let defaults: UserDefaults
    init(_ defaults: UserDefaults) { self.defaults = defaults }

    var before: Before? {
        get { defaults.data(forKey: "before").flatMap { try? JSONDecoder().decode(Before.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "before") }
    }

    struct Parts: OptionSet {
        let rawValue: Int
        static let wallpaper = Parts(rawValue: 1), appearance = Parts(rawValue: 2), accent = Parts(rawValue: 4), terminal = Parts(rawValue: 8), dock = Parts(rawValue: 16)
    }

    static func screenID(_ s: NSScreen) -> String { (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { "\($0)" } ?? s.localizedName }

    private func global(_ key: String) -> Any? { CFPreferencesCopyValue(key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) }
    private func setGlobal(_ key: String, _ value: Any?) {
        CFPreferencesSetValue(key as CFString, value as CFPropertyList?, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    private func app(_ id: String, _ key: String) -> Any? { CFPreferencesCopyValue(key as CFString, id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) }
    private func setApp(_ id: String, _ key: String, _ value: Any?) {
        CFPreferencesSetValue(key as CFString, value as CFPropertyList?, id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(id as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    /// How the Mac is now, for the parts that are about to change.
    private func current(_ parts: Parts) -> Before {
        var b = Before()
        if parts.contains(.wallpaper) {
            b.wallpapers = NSScreen.screens.compactMap { s in NSWorkspace.shared.desktopImageURL(for: s).map { .init(screen: Self.screenID(s), url: $0.path) } }
        }
        if parts.contains(.appearance) { b.dark = (global("AppleInterfaceStyle") as? String) == "Dark" }
        if parts.contains(.accent) { b.accent = .init((global("AppleAccentColor") as? NSNumber)?.intValue) }
        if parts.contains(.terminal) {
            b.terminal = [app("com.apple.Terminal", "Default Window Settings") as? String ?? "Basic", app("com.apple.Terminal", "Startup Window Settings") as? String ?? "Basic"]
        }
        if parts.contains(.dock) { b.dock = ["autohide": app("com.apple.dock", "autohide") as? Bool, "show-recents": app("com.apple.dock", "show-recents") as? Bool] }
        return b
    }

    /// -> what could not be done, in plain words.
    func apply(_ look: Look, _ backdrop: Backdrop, _ parts: Parts) -> [String] {
        let now = current(parts)
        before = (before ?? Before()).merged(with: now)
        var problems: [String] = []
        if parts.contains(.wallpaper) {
            for s in NSScreen.screens {
                let w = Int(s.frame.width * s.backingScaleFactor), h = Int(s.frame.height * s.backingScaleFactor)
                let url = Wallpaper.folder.appendingPathComponent("\(look.id)-\(backdrop.rawValue)-\(w)x\(h).png")
                do {
                    if !FileManager.default.fileExists(atPath: url.path) {
                        guard let img = Wallpaper.render(look, backdrop, width: w, height: h) else { throw CocoaError(.fileWriteUnknown) }
                        try Wallpaper.save(img, to: url)
                    }
                    try NSWorkspace.shared.setDesktopImageURL(url, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true])
                } catch { problems.append("The wallpaper of \(s.localizedName): \(error.localizedDescription)") }
            }
        }
        if parts.contains(.appearance), !setDark(look.dark) { problems.append("Dark mode: allow Combo to control System Events in System Settings, Privacy, Automation") }
        if parts.contains(.accent) {
            setGlobal("AppleAccentColor", look.systemAccent)
            announceAccent()
        }
        if parts.contains(.terminal) { installTerminal(look) }
        if parts.contains(.dock) {
            setApp("com.apple.dock", "autohide", true)
            setApp("com.apple.dock", "show-recents", false)
            restartDock()
        }
        UserDefaults.standard.set(look.id, forKey: "desk.look")
        followLook(look)
        return problems
    }

    func undo() -> [String] {
        guard let b = before else { return [] }
        var problems: [String] = []
        if let ws = b.wallpapers {
            for s in NSScreen.screens {
                guard let w = ws.first(where: { $0.screen == Self.screenID(s) }) ?? ws.first, FileManager.default.fileExists(atPath: w.url) else { continue }
                do { try NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: w.url), for: s, options: [:]) } catch { problems.append(error.localizedDescription) }
            }
        }
        if let d = b.dark, !setDark(d) { problems.append("Dark mode could not be changed back") }
        if let a = b.accent {
            setGlobal("AppleAccentColor", a.value)
            announceAccent()
        }
        if let t = b.terminal, t.count == 2 {
            setApp("com.apple.Terminal", "Default Window Settings", t[0])
            setApp("com.apple.Terminal", "Startup Window Settings", t[1])
        }
        if let d = b.dock {
            for (k, v) in d { setApp("com.apple.dock", k, v ?? nil) }
            restartDock()
        }
        before = nil
        UserDefaults.standard.removeObject(forKey: "desk.look")
        followLook(nil)
        return problems
    }

    /// Combo's own windows and widgets take the colour and the light or dark of the look; undo gives back the theme of before.
    private func followLook(_ look: Look?) {
        let d = UserDefaults.standard
        if let look {
            if d.dictionary(forKey: "desk.themeBefore") == nil {
                d.set(["look": d.string(forKey: "theme.look") ?? "system", "accent": d.string(forKey: "theme.accent") ?? "graphite"], forKey: "desk.themeBefore")
            }
            d.set(Int(look.accent.hex.dropFirst(), radix: 16) ?? 0, forKey: "theme.custom")
            d.set("look", forKey: "theme.accent")
            d.set(look.dark ? "dark" : "light", forKey: "theme.look")
        } else if let old = d.dictionary(forKey: "desk.themeBefore") as? [String: String] {
            d.set(old["look"], forKey: "theme.look")
            d.set(old["accent"], forKey: "theme.accent")
            d.removeObject(forKey: "desk.themeBefore")
        }
        NotificationCenter.default.post(name: Theme.changed, object: nil)
    }

    /// Through System Events, as System Settings does it: apps change at once.
    private func setDark(_ dark: Bool) -> Bool {
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark)")?.executeAndReturnError(&error)
        return error == nil
    }

    private func announceAccent() {
        for n in ["AppleColorPreferencesChangedNotification", "AppleAquaColorVariantChanged"] {
            DistributedNotificationCenter.default().postNotificationName(NSNotification.Name(n), object: nil, userInfo: nil, deliverImmediately: true)
        }
    }

    /// The profile goes into the settings of Terminal and becomes the one for new windows.
    private func installTerminal(_ look: Look) {
        let profile = TerminalProfile.make(look)
        var all = app("com.apple.Terminal", "Window Settings") as? [String: Any] ?? [:]
        all[profile["name"] as! String] = profile
        setApp("com.apple.Terminal", "Window Settings", all)
        setApp("com.apple.Terminal", "Default Window Settings", profile["name"])
        setApp("com.apple.Terminal", "Startup Window Settings", profile["name"])
    }

    private func restartDock() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        p.arguments = ["Dock"]
        try? p.run()
    }

    /// Files to keep or to share: the wallpaper, a Terminal profile and iTerm2 colours.
    func export(_ look: Look, _ backdrop: Backdrop) throws -> URL {
        let folder = Wallpaper.folder.deletingLastPathComponent().appendingPathComponent("Looks/\(look.name)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let s = NSScreen.main ?? NSScreen.screens[0]
        if let img = Wallpaper.render(look, backdrop, width: Int(s.frame.width * s.backingScaleFactor), height: Int(s.frame.height * s.backingScaleFactor)) {
            try Wallpaper.save(img, to: folder.appendingPathComponent("\(look.name) \(backdrop.title).png"))
        }
        try PropertyListSerialization.data(fromPropertyList: TerminalProfile.make(look), format: .xml, options: 0).write(to: folder.appendingPathComponent("Combo \(look.name).terminal"))
        try PropertyListSerialization.data(fromPropertyList: TerminalProfile.iterm(look), format: .xml, options: 0).write(to: folder.appendingPathComponent("Combo \(look.name).itermcolors"))
        return folder
    }
}

@MainActor
final class LooksModel: ObservableObject {
    let stylist: Stylist
    @Published var look: String
    @Published var backdrop: String
    @Published var note: String?
    @Published var busy = false
    @Published var thumbs: [String: NSImage] = [:]
    @AppStorage private var wallpaper: Bool
    @AppStorage private var appearance: Bool
    @AppStorage private var accent: Bool
    @AppStorage private var terminal: Bool
    @AppStorage private var dock: Bool

    init(_ d: UserDefaults) {
        stylist = Stylist(d)
        look = d.string(forKey: "look") ?? "midnight"
        backdrop = d.string(forKey: "backdrop") ?? "glow"
        _wallpaper = AppStorage(wrappedValue: true, "part.wallpaper", store: d)
        _appearance = AppStorage(wrappedValue: true, "part.appearance", store: d)
        _accent = AppStorage(wrappedValue: true, "part.accent", store: d)
        _terminal = AppStorage(wrappedValue: true, "part.terminal", store: d)
        _dock = AppStorage(wrappedValue: false, "part.dock", store: d)
    }

    var chosen: Look { Look.find(look) ?? Look.all[0] }
    var chosenBackdrop: Backdrop { Backdrop(rawValue: backdrop) ?? .glow }
    var canUndo: Bool { stylist.before != nil }

    func choose(_ id: String) {
        look = id
        stylist.defaults.set(id, forKey: "look")
        thumbs = [:]
    }

    func chooseBackdrop(_ id: String) {
        backdrop = id
        stylist.defaults.set(id, forKey: "backdrop")
    }

    /// Small pictures for the choices, made away from the main thread.
    func thumbnail(_ look: Look, _ backdrop: Backdrop) -> NSImage? {
        let key = look.id + backdrop.rawValue
        if let t = thumbs[key] { return t }
        Task.detached(priority: .userInitiated) {
            guard let img = Wallpaper.render(look, backdrop, width: 320, height: 200) else { return }
            await MainActor.run { self.thumbs[key] = NSImage(cgImage: img, size: NSSize(width: 160, height: 100)) }
        }
        return nil
    }

    func apply() {
        var parts = Stylist.Parts()
        if wallpaper { parts.insert(.wallpaper) }
        if appearance { parts.insert(.appearance) }
        if accent { parts.insert(.accent) }
        if terminal { parts.insert(.terminal) }
        if dock { parts.insert(.dock) }
        busy = true
        let problems = stylist.apply(chosen, chosenBackdrop, parts)
        busy = false
        note = problems.isEmpty ? "\(chosen.name) is on." + (terminal ? " New Terminal windows have its colours." : "") : problems.joined(separator: "\n")
        objectWillChange.send()
    }

    func undo() {
        let problems = stylist.undo()
        note = problems.isEmpty ? "Back as it was." : problems.joined(separator: "\n")
        objectWillChange.send()
    }

    func export() {
        do { NSWorkspace.shared.activateFileViewerSelecting([try stylist.export(chosen, chosenBackdrop)]) } catch { note = error.localizedDescription }
    }
}

struct LooksSettings: View {
    @ObservedObject var model: LooksModel
    @AppStorage("part.wallpaper") private var wallpaper = true
    @AppStorage("part.appearance") private var appearance = true
    @AppStorage("part.accent") private var accent = true
    @AppStorage("part.terminal") private var terminal = true
    @AppStorage("part.dock") private var dock = false

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                ForEach(Look.all) { l in
                    Button { model.choose(l.id) } label: {
                        VStack(spacing: 4) {
                            Group {
                                if let t = model.thumbnail(l, model.chosenBackdrop) { Image(nsImage: t).resizable() } else { LinearGradient(colors: l.sky.map(\.color), startPoint: .top, endPoint: .bottom) }
                            }
                            .frame(height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(l.id == model.look ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.12)), lineWidth: l.id == model.look ? 2.5 : 1))
                            Text(l.name).font(.callout.weight(l.id == model.look ? .semibold : .regular))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(l.name), \(l.dark ? "dark" : "light")")
                    .accessibilityAddTraits(l.id == model.look ? .isSelected : [])
                }
            }
            Picker("Wallpaper", selection: Binding(get: { model.backdrop }, set: { model.chooseBackdrop($0) })) {
                ForEach(Backdrop.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Choose a look")
        } footer: {
            Text("Everything is drawn by Combo for the size of your screen; nothing is downloaded.").foregroundStyle(.secondary)
        }
        Section {
            Toggle("Wallpaper", isOn: $wallpaper)
            Toggle(model.chosen.dark ? "Dark mode" : "Light mode", isOn: $appearance)
            Toggle("Accent colour of macOS", isOn: $accent)
            Toggle(isOn: $terminal) { Text("Terminal colours"); Text("A profile for new Terminal windows, with 16 readable colours") }
            Toggle(isOn: $dock) { Text("A quiet Dock"); Text("Hides by itself, without recent apps") }
            HStack {
                Button("Apply \(model.chosen.name)") { model.apply() }.keyboardShortcut(.defaultAction).disabled(model.busy)
                Button("Undo") { model.undo() }.disabled(!model.canUndo)
                Spacer()
                Button("Save as Files \u{2026}") { model.export() }.help("The wallpaper, a Terminal profile and iTerm2 colours, in a folder")
            }
            if let n = model.note { Text(n).font(.callout).foregroundStyle(.secondary) }
        } header: {
            Text("What to change")
        } footer: {
            Text("Undo brings back the wallpaper, mode, accent, Terminal profile and Dock you had before the first look. The wallpaper changes on the current desktop of each screen. Dark mode asks once for permission to use System Events.").foregroundStyle(.secondary)
        }
    }
}

@MainActor
final class LooksFeature: NSObject, Feature {
    let name = "Looks"
    let scrolls = true
    private let model: LooksModel

    init(store: UserDefaults) { model = LooksModel(store) }

    func start() {}
    func stop() {}

    func fill(_ menu: NSMenu) {
        for l in Look.all {
            let i = ActionItem(l.name) { [weak self] in
                self?.model.choose(l.id)
                self?.model.apply()
            }
            i.state = UserDefaults.standard.string(forKey: "desk.look") == l.id ? .on : .off
            menu.addItem(i)
        }
        menu.addItem(.separator())
        if model.canUndo { menu.addItem(ActionItem("Undo the Look") { [weak self] in self?.model.undo() }) }
    }

    var settings: AnyView { AnyView(LooksSettings(model: model).defaultAppStorage(model.stylist.defaults)) }
}
