import AppKit
import ComboCore
import Common
import SwiftUI

/// The Terminal profile of a look: background, text, cursor, selection and the 16 colours.
enum TerminalProfile {
    static func color(_ c: RGB) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1), requiringSecureCoding: false)
    }

    /// How the Terminal looks besides its colours; chosen on the Looks page.
    struct Options {
        var font = TerminalProfile.fonts.first ?? "Menlo"
        var size = 13.0
        /// 0 block, 1 underline, 2 bar: the numbers Terminal uses.
        var cursor = 0
        var blink = false
        /// See-through, with the wallpaper blurred behind.
        var glass = false
        var optionIsMeta = false

        init() {}
        init(_ d: UserDefaults) {
            font = d.string(forKey: "term.font").flatMap { TerminalProfile.fonts.contains($0) ? $0 : nil } ?? font
            size = d.object(forKey: "term.size") as? Double ?? size
            cursor = d.integer(forKey: "term.cursor")
            blink = d.bool(forKey: "term.blink")
            glass = d.bool(forKey: "term.glass")
            optionIsMeta = d.bool(forKey: "term.option")
        }
    }

    /// SF Mono comes with Terminal, not with macOS: Combo loads it for itself only, to name it in the profile.
    private static let sfMono: Void = {
        let folder = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app/Contents/Resources/Fonts")
        for name in ["SF-Mono-Regular.otf", "SF-Mono-Medium.otf"] {
            CTFontManagerRegisterFontsForURL(folder.appendingPathComponent(name) as CFURL, .process, nil)
        }
    }()

    /// Fixed-width fonts that are on this Mac.
    static var fonts: [String] {
        _ = sfMono
        return ["SF Mono", "Menlo", "Monaco", "JetBrains Mono", "Fira Code", "Source Code Pro", "IBM Plex Mono", "Courier New"].filter { NSFont(name: $0 == "SF Mono" ? "SFMono-Regular" : $0, size: 13) != nil }
    }

    static func make(_ look: Look, _ o: Options = Options()) -> [String: Any] {
        let names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
        var p: [String: Any] = ["name": "Combo \(look.name)", "type": "Window Settings", "ProfileCurrentVersion": 2.07,
                                "FontAntialias": true, "UseBrightBold": true, "columnCount": 100, "rowCount": 30]
        p["BackgroundColor"] = o.glass
            ? try? NSKeyedArchiver.archivedData(withRootObject: NSColor(srgbRed: look.background.r, green: look.background.g, blue: look.background.b, alpha: 0.82), requiringSecureCoding: false)
            : color(look.background)
        p["BackgroundBlur"] = o.glass ? 0.6 : 0.0
        p["CursorType"] = o.cursor
        p["CursorBlink"] = o.blink
        p["useOptionAsMetaKey"] = o.optionIsMeta
        p["TextColor"] = color(look.text)
        p["TextBoldColor"] = color(look.text)
        p["CursorColor"] = color(look.accent)
        p["SelectionColor"] = color(look.accent.mix(look.background, 0.65))
        for (i, c) in look.ansi.enumerated() { p["ANSI" + (i >= 8 ? "Bright" : "") + names[i % 8] + "Color"] = color(c) }
        let fontName = o.font == "SF Mono" ? "SFMono-Regular" : o.font
        if let font = NSFont(name: fontName, size: o.size) ?? NSFont(name: o.font, size: o.size) ?? NSFont(name: "Menlo", size: o.size) ?? NSFont.userFixedPitchFont(ofSize: o.size) {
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

/// Folders in the colour of a look: the folder of macOS, coloured but with its own light and shade.
enum FolderTint {
    static func icon(_ look: Look, size: CGFloat = 512) -> NSImage {
        let base = NSWorkspace.shared.icon(for: .folder)
        // light looks keep a light folder; dark looks a deeper one, so both sit well on their wallpaper
        let tone = look.dark ? look.accent.mix(look.accent2, 0.15) : look.accent.mix(.white, 0.3)
        return NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            base.draw(in: r)
            c.setBlendMode(.color)
            c.setFillColor(CGColor(srgbRed: tone.r, green: tone.g, blue: tone.b, alpha: 1))
            c.fill(r)
            // a soft lift: the folder keeps its light, the colour stays calm
            c.setBlendMode(.screen)
            c.setFillColor(CGColor(srgbRed: tone.r, green: tone.g, blue: tone.b, alpha: look.dark ? 0.18 : 0.32))
            c.fill(r)
            base.draw(in: r, from: .zero, operation: .destinationIn, fraction: 1)
            return true
        }
    }

    /// The folders on the desktop, without those that have an icon of their own (unless Combo gave it) and without
    /// Git repositories, where the hidden file of the icon would show up as a new file.
    static func folders(skipping ours: [String]) -> [String] {
        let fm = FileManager.default
        let desktop = fm.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        let items = (try? fm.contentsOfDirectory(at: desktop, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []
        return items.filter { u in
            let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            guard v?.isDirectory == true, v?.isPackage != true else { return false }
            if fm.fileExists(atPath: u.appendingPathComponent(".git").path) { return false }
            return ours.contains(u.path) || !fm.fileExists(atPath: u.appendingPathComponent("Icon\r").path)
        }.map(\.path).sorted()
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
        static let wallpaper = Parts(rawValue: 1), appearance = Parts(rawValue: 2), accent = Parts(rawValue: 4), terminal = Parts(rawValue: 8), dock = Parts(rawValue: 16), folders = Parts(rawValue: 32), prompt = Parts(rawValue: 64)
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
        if parts.contains(.prompt) { b.prompt = !Self.zshrcLoadsPrompt }
        if parts.contains(.folders) { b.folders = FolderTint.folders(skipping: before?.folders ?? []) }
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
        if parts.contains(.prompt) {
            do { try installPrompt(look) } catch { problems.append("The prompt: \(error.localizedDescription)") }
        }
        if parts.contains(.folders) {
            let icon = FolderTint.icon(look)
            for path in before?.folders ?? [] where FileManager.default.fileExists(atPath: path) {
                if !NSWorkspace.shared.setIcon(icon, forFile: path) { problems.append("The folder \((path as NSString).lastPathComponent) could not be coloured") }
            }
        }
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
        if b.prompt == true { removePrompt() }
        for path in b.folders ?? [] where FileManager.default.fileExists(atPath: path) { NSWorkspace.shared.setIcon(nil, forFile: path) }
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
        let profile = TerminalProfile.make(look, .init(defaults))
        var all = app("com.apple.Terminal", "Window Settings") as? [String: Any] ?? [:]
        all[profile["name"] as! String] = profile
        setApp("com.apple.Terminal", "Window Settings", all)
        setApp("com.apple.Terminal", "Default Window Settings", profile["name"])
        setApp("com.apple.Terminal", "Startup Window Settings", profile["name"])
    }

    static var promptFile: URL { Wallpaper.folder.deletingLastPathComponent().appendingPathComponent("prompt.zsh") }
    static var zshrc: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".zshrc") }
    static let promptLine = "[ -f \"$HOME/Library/Application Support/Combo/prompt.zsh\" ] && source \"$HOME/Library/Application Support/Combo/prompt.zsh\"  # added by Combo Looks"
    static var zshrcLoadsPrompt: Bool { ((try? String(contentsOf: zshrc, encoding: .utf8)) ?? "").contains(promptLine) }

    /// The prompt goes into a file of its own; ~/.zshrc gets one line that loads it, only if the file is there.
    private func installPrompt(_ look: Look) throws {
        try FileManager.default.createDirectory(at: Self.promptFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try look.zshPrompt.write(to: Self.promptFile, atomically: true, encoding: .utf8)
        guard !Self.zshrcLoadsPrompt else { return }
        var text = (try? String(contentsOf: Self.zshrc, encoding: .utf8)) ?? ""
        if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
        text += Self.promptLine + "\n"
        try text.write(to: Self.zshrc, atomically: true, encoding: .utf8)
    }

    /// Takes out only the line Combo added, and the file.
    private func removePrompt() {
        if let text = try? String(contentsOf: Self.zshrc, encoding: .utf8), text.contains(Self.promptLine) {
            let kept = text.components(separatedBy: "\n").filter { $0 != Self.promptLine }.joined(separator: "\n")
            try? kept.write(to: Self.zshrc, atomically: true, encoding: .utf8)
        }
        try? FileManager.default.removeItem(at: Self.promptFile)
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
        try PropertyListSerialization.data(fromPropertyList: TerminalProfile.make(look, .init(defaults)), format: .xml, options: 0).write(to: folder.appendingPathComponent("Combo \(look.name).terminal"))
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
    @AppStorage private var folders: Bool
    @AppStorage private var prompt: Bool

    init(_ d: UserDefaults) {
        stylist = Stylist(d)
        look = d.string(forKey: "look") ?? "midnight"
        backdrop = d.string(forKey: "backdrop") ?? "look"
        _wallpaper = AppStorage(wrappedValue: true, "part.wallpaper", store: d)
        _appearance = AppStorage(wrappedValue: true, "part.appearance", store: d)
        _accent = AppStorage(wrappedValue: true, "part.accent", store: d)
        _terminal = AppStorage(wrappedValue: true, "part.terminal", store: d)
        _dock = AppStorage(wrappedValue: false, "part.dock", store: d)
        _folders = AppStorage(wrappedValue: true, "part.folders", store: d)
        _prompt = AppStorage(wrappedValue: false, "part.prompt", store: d)
    }

    var chosen: Look { Look.find(look) ?? Look.all[0] }
    /// "look": the wallpaper the look was made with.
    var chosenBackdrop: Backdrop { Backdrop(rawValue: backdrop) ?? chosen.backdrop }
    func backdrop(of l: Look) -> Backdrop { Backdrop(rawValue: backdrop) ?? l.backdrop }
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
        if folders { parts.insert(.folders) }
        if prompt { parts.insert(.prompt) }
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

/// A look as a small picture: its wallpaper, a clock in its letters and its colours.
struct LookTile: View {
    @ObservedObject var model: LooksModel
    let look: Look
    var chosen: Bool { look.id == model.look }

    var body: some View {
        let design: Font.Design = [.rounded: .rounded, .plain: .default, .serif: .serif, .mono: .monospaced][look.typeface]!
        let weight: Font.Weight = [.thin, .light, .regular, .medium][look.weight]
        let ink = look.dark ? Color(white: 0.96) : Color(white: 0.12)
        Button { model.choose(look.id) } label: {
            VStack(alignment: .leading, spacing: 5) {
                ZStack(alignment: .topLeading) {
                    Group {
                        if let t = model.thumbnail(look, model.backdrop(of: look)) { Image(nsImage: t).resizable() } else { LinearGradient(colors: look.sky.map(\.color), startPoint: .top, endPoint: .bottom) }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("9:41").font(.system(size: 22, weight: weight, design: design)).foregroundStyle(ink)
                        Text("Fri 4").font(.system(size: 9, weight: .semibold, design: design)).foregroundStyle(look.oneColour ? ink.opacity(0.7) : look.accent2.color)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 5)
                    .background {
                        let r = RoundedRectangle(cornerRadius: 8, style: .continuous)
                        switch look.card {
                        case .glass: r.fill(.white.opacity(look.dark ? 0.08 : 0.35)).overlay(r.strokeBorder(.white.opacity(look.dark ? 0.15 : 0.5)))
                        case .tinted: r.fill(look.background.color.opacity(0.8)).overlay(r.strokeBorder(look.accent.color.opacity(0.25)))
                        case .outline: r.strokeBorder(look.accent.color.opacity(0.6))
                        case .clear: EmptyView()
                        }
                    }
                    .padding(7)
                }
                .frame(height: 74)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: 3) {
                        Circle().fill(look.accent.color).frame(width: 8, height: 8)
                        if !look.oneColour { Circle().fill(look.accent2.color).frame(width: 8, height: 8) }
                    }
                    .padding(6)
                }
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.12)), lineWidth: chosen ? 2.5 : 1))
                Text(look.name).font(.callout.weight(chosen ? .semibold : .regular)).padding(.leading, 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(look.name), \(look.dark ? "dark" : "light"), \(look.oneColour ? "one colour" : "two colours")")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct LooksSettings: View {
    @ObservedObject var model: LooksModel
    @AppStorage("part.wallpaper") private var wallpaper = true
    @AppStorage("part.appearance") private var appearance = true
    @AppStorage("part.accent") private var accent = true
    @AppStorage("part.terminal") private var terminal = true
    @AppStorage("part.dock") private var dock = false
    @AppStorage("part.folders") private var folders = true
    @AppStorage("part.prompt") private var prompt = false
    @AppStorage("term.font") private var termFont = TerminalProfile.Options().font
    @AppStorage("term.size") private var termSize = 13.0
    @AppStorage("term.cursor") private var termCursor = 0
    @AppStorage("term.blink") private var termBlink = false
    @AppStorage("term.glass") private var termGlass = false
    @AppStorage("term.option") private var termOption = false

    private func grid(_ looks: [Look]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 10)], spacing: 12) { ForEach(looks) { LookTile(model: model, look: $0) } }
            .padding(.vertical, 2)
    }

    private var about: String {
        let l = model.chosen
        let letters = ["rounded": "Rounded", "plain": "Plain", "serif": "Serif", "mono": "Mono"][l.typeface.rawValue]!
        return "\(letters) letters, \(l.card.title.lowercased()) cards, \(l.oneColour ? "one colour" : "two colours"); widgets at the \(l.spot.title.lowercased())."
    }

    var body: some View {
        Section("Dark") { grid(Look.all.filter(\.dark)) }
        Section("Light") { grid(Look.all.filter { !$0.dark }) }
        Section {
            LabeledContent(model.chosen.name) { Text(about).foregroundStyle(.secondary).multilineTextAlignment(.trailing) }
            Picker("Wallpaper", selection: Binding(get: { model.backdrop }, set: { model.chooseBackdrop($0) })) {
                Text("As the look").tag("look")
                ForEach(Backdrop.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
            }
        } footer: {
            Text("Everything is drawn by Combo for the size of your screen; nothing is downloaded.").foregroundStyle(.secondary)
        }
        Section {
            Picker("Font", selection: $termFont) {
                ForEach(TerminalProfile.fonts + (TerminalProfile.fonts.contains(termFont) ? [] : [termFont]), id: \.self) { Text($0).tag($0) }
            }
            LabeledContent("Size") {
                HStack {
                    Slider(value: $termSize, in: 10...20, step: 1)
                    Text("\(Int(termSize)) pt").monospacedDigit().frame(width: 40, alignment: .trailing)
                }
            }
            Picker("Cursor", selection: $termCursor) { Text("Block").tag(0); Text("Underline").tag(1); Text("Bar").tag(2) }.pickerStyle(.segmented)
            Toggle("Blinking cursor", isOn: $termBlink)
            Toggle(isOn: $termGlass) { Text("Glass"); Text("See-through, with the wallpaper softly blurred behind") }
            Toggle(isOn: $termOption) { Text("Option key as Meta"); Text("For shortcuts of the shell, such as Option-B and Option-F to move by words") }
            Toggle(isOn: $prompt) {
                Text("A prompt in the colours of the look")
                Text("The folder, the Git branch and an arrow, for zsh. Adds one line to ~/.zshrc; Undo takes it out")
            }
        } header: {
            Text("Terminal")
        } footer: {
            Text("Used when the look is applied with Terminal colours on, and in Save as Files. New Terminal windows show it.").foregroundStyle(.secondary)
        }
        Section {
            Toggle("Wallpaper", isOn: $wallpaper)
            Toggle(model.chosen.dark ? "Dark mode" : "Light mode", isOn: $appearance)
            Toggle("Accent colour of macOS", isOn: $accent)
            Toggle(isOn: $terminal) { Text("Terminal colours"); Text("A profile for new Terminal windows, with 16 readable colours") }
            Toggle(isOn: $folders) { Text("Folders on the desktop"); Text("In the colour of the look; Git folders and folders with an icon of their own are left alone") }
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
            Text("The widgets and Combo always follow the look. Undo brings back the wallpaper, mode, accent, Terminal profile and prompt, folders and Dock you had before the first look. Dark mode asks once for permission to use System Events, and colouring folders once for the Desktop folder.").foregroundStyle(.secondary)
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

    /// Puts a look on the Mac with the parts chosen under Looks.
    func use(_ id: String) {
        model.choose(id)
        model.apply()
    }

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
