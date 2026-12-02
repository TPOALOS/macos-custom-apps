import AppKit
import Carbon.HIToolbox

/// A key with modifiers, as Carbon counts them.
public struct Shortcut: Codable, Equatable, Sendable {
    public let key: Int
    public let modifiers: Int
    public init(key: Int, modifiers: Int) {
        self.key = key
        self.modifiers = modifiers
    }

    public init(event: NSEvent) {
        self.init(key: Int(event.keyCode), flags: event.modifierFlags)
    }

    init(key: Int, flags: NSEvent.ModifierFlags) {
        var m = 0
        for (flag, carbon) in Self.pairs where flags.contains(flag) { m |= carbon }
        self.init(key: key, modifiers: m)
    }

    private static let pairs: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
    static let functionKeys: [Int: String] = [kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
                                              kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19"]
    static let named: [Int: String] = [kVK_Space: "Space", kVK_Return: "\u{21A9}", kVK_Tab: "\u{21E5}", kVK_Delete: "\u{232B}", kVK_ForwardDelete: "\u{2326}", kVK_Escape: "\u{238B}", kVK_LeftArrow: "\u{2190}",
                                       kVK_RightArrow: "\u{2192}", kVK_UpArrow: "\u{2191}", kVK_DownArrow: "\u{2193}", kVK_Home: "\u{2196}", kVK_End: "\u{2198}", kVK_PageUp: "\u{21DE}", kVK_PageDown: "\u{21DF}"]

    /// A global shortcut takes the key away from every app, so one modifier is not enough, except for function keys.
    public var isUsable: Bool {
        Self.functionKeys[key] != nil || Self.pairs.filter { modifiers & $0.1 != 0 }.count >= 2
    }

    var flags: NSEvent.ModifierFlags {
        Self.pairs.reduce(into: []) { f, p in if modifiers & p.1 != 0 { f.insert(p.0) } }
    }

    var modifierText: String {
        zip(["\u{2303}", "\u{2325}", "\u{21E7}", "\u{2318}"], Self.pairs).map { modifiers & $1.1 != 0 ? $0 : "" }.joined()
    }

    @MainActor public var text: String {
        modifierText + (Self.functionKeys[key] ?? Self.named[key] ?? Keyboard.character(key).map { $0.uppercased() } ?? "?")
    }

    /// Shows the shortcut next to a menu item.
    @MainActor public func show(in item: NSMenuItem) {
        guard Self.functionKeys[key] == nil, Self.named[key] == nil, let c = Keyboard.character(key) else { return }
        item.keyEquivalent = c.lowercased()
        item.keyEquivalentModifierMask = flags
    }
}

/// The keyboard layout in use: the key that types V is not in the same place everywhere.
@MainActor
public enum Keyboard {
    public static func character(_ key: Int) -> String? {
        for source in [TISCopyCurrentKeyboardLayoutInputSource(), TISCopyCurrentASCIICapableKeyboardLayoutInputSource()] {
            guard let source = source?.takeRetainedValue(), let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { continue }
            let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
            var dead: UInt32 = 0, length = 0
            var chars = [UniChar](repeating: 0, count: 4)
            let status = data.withUnsafeBytes { b in
                UCKeyTranslate(b.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(key), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
            }
            let s = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            if status == noErr, !s.isEmpty { return s }
        }
        return nil
    }

    public static func key(for character: String) -> Int? { (0..<51).first { self.character($0)?.lowercased() == character } }
}

/// A system-wide shortcut that can be changed. Registered with Carbon, which needs no permission and sees no other keys.
@MainActor
public final class HotKey: ObservableObject {
    private static var all: [UInt32: HotKey] = [:]
    private static var installed = false
    @Published public private(set) var shortcut: Shortcut?
    /// macOS refused it, normally because another app has it.
    @Published public private(set) var refused = false
    public let standard: Shortcut
    private let store: String
    private let defaults: UserDefaults
    private let id: UInt32
    private static var next: UInt32 = 1
    private let press: () -> Void
    private let release: () -> Void
    private var ref: EventHotKeyRef?

    public init(store: String = "shortcut", in defaults: UserDefaults = .standard, standard: Shortcut, press: @escaping () -> Void, release: @escaping () -> Void = {}) {
        (self.store, self.standard, self.press, self.release) = (store, standard, press, release)
        self.defaults = defaults
        id = Self.next
        Self.next += 1
        shortcut = Self.load(defaults.data(forKey: store), standard: standard)
        Self.all[id] = self
        Self.install()
        resume()
    }

    /// Nothing stored: the standard one. Empty: the user wants none.
    nonisolated static func load(_ data: Data?, standard: Shortcut) -> Shortcut? {
        guard let data else { return standard }
        guard !data.isEmpty else { return nil }
        guard let s = try? JSONDecoder().decode(Shortcut.self, from: data), s.isUsable else { return standard }
        return s
    }

    public func set(_ s: Shortcut?) {
        pause()
        shortcut = s
        defaults.set(s.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: store)
        resume()
    }

    /// Gives the keys back for good.
    public func remove() {
        pause()
        Self.all[id] = nil
    }

    public func pause() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    public func resume() {
        pause()
        guard Self.all[id] != nil, let s = shortcut else { refused = false; return }
        let hk = EventHotKeyID(signature: 0x5450_4F41, id: id)
        refused = RegisterEventHotKey(UInt32(s.key), UInt32(s.modifiers), hk, GetApplicationEventTarget(), 0, &ref) != noErr
    }

    private static func install() {
        guard !installed else { return }
        var specs = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            MainActor.assumeIsolated {
                guard let h = HotKey.all[hk.id] else { return }
                if pressed { h.press() } else { h.release() }
            }
            return noErr
        }, specs.count, &specs, nil, nil) == noErr
    }
}
