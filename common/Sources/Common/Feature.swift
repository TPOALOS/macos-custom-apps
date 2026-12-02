import AppKit
import SwiftUI

/// What one app does. It runs by itself or, embedded, as a part of Combo.
@MainActor
public protocol Feature: AnyObject {
    var name: String { get }
    func start()
    /// Lets go of everything: the feature is not started again.
    func stop()
    /// The items of its menu, without Settings and Quit.
    func fill(_ menu: NSMenu)
    var settings: AnyView { get }
}

/// Settings with their standard values. Combo gives each feature a store of its own, because the names repeat.
public struct Store {
    public let defaults: UserDefaults
    let standard: [String: Any]
    public init(_ defaults: UserDefaults, _ standard: [String: Any]) {
        self.defaults = defaults
        self.standard = standard
    }

    public func bool(forKey k: String) -> Bool { defaults.object(forKey: k) == nil ? standard[k] as? Bool ?? false : defaults.bool(forKey: k) }
    public func string(forKey k: String) -> String? { defaults.string(forKey: k) ?? standard[k] as? String }
    public func integer(forKey k: String) -> Int { defaults.object(forKey: k) == nil ? standard[k] as? Int ?? 0 : defaults.integer(forKey: k) }
    public func double(forKey k: String) -> Double { defaults.object(forKey: k) == nil ? standard[k] as? Double ?? 0 : defaults.double(forKey: k) }
    public func set(_ v: Any?, forKey k: String) { defaults.set(v, forKey: k) }
}

/// Observers that end together.
@MainActor
public final class Observers {
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    public init() {}

    public func add(_ name: Notification.Name, in center: NotificationCenter = .default, _ action: @escaping @MainActor () -> Void) {
        tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { action() } }))
    }

    /// For those that need the notification itself.
    public func add(_ token: NSObjectProtocol, in center: NotificationCenter) { tokens.append((center, token)) }
    public func settings(_ action: @escaping @MainActor () -> Void) { add(UserDefaults.didChangeNotification, action) }

    public func removeAll() {
        tokens.forEach { $0.0.removeObserver($0.1) }
        tokens = []
    }
}

private struct EmbeddedKey: EnvironmentKey { static let defaultValue = false }
public extension EnvironmentValues {
    /// Shown inside Combo, which has its own icon and its own place for opening at login.
    var embedded: Bool {
        get { self[EmbeddedKey.self] }
        set { self[EmbeddedKey.self] = newValue }
    }
}

/// Runs one feature as an app.
@MainActor
final class Solo: NSObject, NSApplicationDelegate {
    let feature: Feature
    private lazy var window = SettingsWindow("\(feature.name) Settings") { [unowned self] in feature.settings }
    init(_ feature: Feature) { self.feature = feature }

    func applicationDidFinishLaunching(_ notification: Notification) { feature.start() }
    func applicationWillTerminate(_ notification: Notification) { feature.stop() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.show()
        return false
    }
    func showSettings() { window.show() }
}

public extension Agent {
    static func run(_ feature: Feature) {
        let solo = Solo(feature)
        showSettings = { solo.showSettings() }
        run(solo)
    }

    /// The whole menu of an app that runs by itself.
    static func fillSolo(_ menu: NSMenu, _ feature: Feature) {
        menu.removeAllItems()
        feature.fill(menu)
        addFooter(to: menu, name: feature.name)
    }
}
