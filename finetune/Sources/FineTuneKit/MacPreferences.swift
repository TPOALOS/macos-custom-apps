import Foundation
import FineTuneCore

/// The settings of this user.
final class MacPreferences: Preferences {
    private func place(_ d: Domain) -> (CFString, CFString) {
        switch d {
        case .app(let id): (id as CFString, kCFPreferencesAnyHost)
        case .global: (kCFPreferencesAnyApplication, kCFPreferencesAnyHost)
        case .thisMac: (kCFPreferencesAnyApplication, kCFPreferencesCurrentHost)
        }
    }

    func read(_ d: Domain, _ key: String) -> Value? {
        let (app, host) = place(d)
        CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, host)
        guard let v = CFPreferencesCopyValue(key as CFString, app, kCFPreferencesCurrentUser, host) else { return nil }
        if CFGetTypeID(v) == CFBooleanGetTypeID() { return .bool(CFBooleanGetValue((v as! CFBoolean))) }
        if let n = v as? NSNumber { return CFNumberIsFloatType(n) ? .double(n.doubleValue) : .int(n.intValue) }
        if let s = v as? String { return .string(Self.short(s)) }
        return nil
    }

    func write(_ d: Domain, _ key: String, _ value: Value?) -> Bool {
        let (app, host) = place(d)
        let v: CFPropertyList? = switch value {
        case .bool(let b): b as CFBoolean
        case .int(let i): i as CFNumber
        case .double(let x): x as CFNumber
        case .string(let s): (s.hasPrefix("~/") ? NSHomeDirectory() + s.dropFirst() : s) as CFString
        case nil: nil
        }
        CFPreferencesSetValue(key as CFString, v, app, kCFPreferencesCurrentUser, host)
        return CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, host)
    }

    private static func short(_ s: String) -> String {
        let home = NSHomeDirectory() + "/"
        return s.hasPrefix(home) ? "~/" + s.dropFirst(home.count) : s
    }
}
