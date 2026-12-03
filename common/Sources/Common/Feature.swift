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
    /// What can be done with one click from the menu of Combo.
    var quick: [Quick] { get }
    /// Too many settings for a window that shows them all.
    var scrolls: Bool { get }
    /// Its global shortcuts, with what they do.
    var shortcuts: [(String, HotKey)] { get }
}

public extension Feature {
    var quick: [Quick] { [] }
    var scrolls: Bool { false }
    var shortcuts: [(String, HotKey)] { [] }
}

public struct Quick {
    public let title: String
    public let symbol: String
    public let shortcut: Shortcut?
    public let on: Bool
    public let action: () -> Void
    public init(_ title: String, symbol: String, shortcut: Shortcut? = nil, on: Bool = false, action: @escaping () -> Void) {
        (self.title, self.symbol, self.shortcut, self.on, self.action) = (title, symbol, shortcut, on, action)
    }
}

/// A menu item that runs a closure.
public final class ActionItem: NSMenuItem {
    private let run: () -> Void
    public init(_ title: String, symbol: String? = nil, action run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(go), keyEquivalent: "")
        target = self
        image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
    }

    required init(coder: NSCoder) { fatalError("not used") }
    @objc private func go() { run() }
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

private struct SoloForm: View {
    let settings: AnyView, scrolls: Bool
    var body: some View {
        if scrolls {
            Form { rows }.formStyle(.grouped).scrollContentBackground(.hidden).frame(width: 480, height: 620)
        } else {
            SettingsForm { rows }
        }
    }

    @ViewBuilder private var rows: some View {
        settings
        ThemeSection()
    }
}

/// Runs one feature as an app.
@MainActor
final class Solo: NSObject, NSApplicationDelegate {
    let feature: Feature
    private lazy var window = SettingsWindow("\(feature.name) Settings") { [unowned self] in AnyView(SoloForm(settings: feature.settings, scrolls: feature.scrolls)) }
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
