import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

/// The settings of an app: a grouped form in a small window.
@MainActor
public final class SettingsWindow: NSObject, NSWindowDelegate {
    private let title: String
    private let make: () -> AnyView
    private var window: NSWindow?
    private let observers = Observers()

    public init(_ title: String, view: @escaping () -> AnyView) {
        self.title = title
        make = { AnyView(view().modifier(Themed())) }
    }

    public func show() {
        if window == nil {
            let host = NSHostingController(rootView: make())
            host.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController: host)
            w.styleMask = [.titled, .closable]
            w.titlebarAppearsTransparent = true
            w.backgroundColor = Theme.background
            w.title = title
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
            Theme.apply(to: w)
            observers.add(Theme.changed) { [weak w] in if let w { Theme.apply(to: w) } }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    public func windowWillClose(_ notification: Notification) {
        observers.removeAll()
        DispatchQueue.main.async { [weak self] in self?.window = nil }      // not while it is still closing; made anew the next time
    }
}

public struct SettingsForm<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .frame(width: 440)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Click, then press the new keys. Escape cancels, Delete removes the shortcut.
public struct ShortcutRow: View {
    private let title: String
    @ObservedObject private var hotKey: HotKey
    @State private var recording = false
    @State private var monitor: Any?
    @State private var note: String?

    private let clash: String?

    /// `clash`: another shortcut of these apps that is the same.
    public init(_ title: String, _ hotKey: HotKey, clash: String? = nil) {
        self.title = title
        self.hotKey = hotKey
        self.clash = clash
    }

    public var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                Button(recording ? "Press keys" : hotKey.shortcut?.text ?? "None") { recording ? stop() : start() }
                    .monospacedDigit()
                    .accessibilityLabel("\(title): \(hotKey.shortcut?.text ?? "none")")
                if hotKey.shortcut != hotKey.standard {
                    Button { hotKey.set(hotKey.standard) } label: { Image(systemName: "arrow.uturn.backward") }
                        .buttonStyle(.borderless)
                        .help("Back to \(hotKey.standard.text)")
                        .accessibilityLabel("Back to \(hotKey.standard.text)")
                }
            }
        } label: {
            Text(title)
            if let n = note ?? clash.map({ "Also the shortcut of \($0)" }) ?? (hotKey.refused ? "Used by another app" : recording ? "Escape cancels, Delete removes it" : nil) { Text(n) }
        }
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        note = nil
        recording = true
        hotKey.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let s = Shortcut(event: e)
            if Int(e.keyCode) == kVK_Escape, s.modifiers == 0 { stop() }
            else if Int(e.keyCode) == kVK_Delete, s.modifiers == 0 { stop(); hotKey.set(nil) }
            else if s.isUsable { stop(); hotKey.set(s) }
            else { note = "Use at least two of \u{2303} \u{2325} \u{21E7} \u{2318}" }
            return nil
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        note = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hotKey.resume()
    }
}

public struct LoginRow: View {
    @State private var on = SMAppService.mainApp.status == .enabled
    @State private var problem: String?
    @Environment(\.embedded) private var embedded
    public init() {}
    public var body: some View { if !embedded { toggle } }

    private var toggle: some View {
        Toggle(isOn: Binding(get: { on }, set: { change($0) })) {
            Text("Open at login")
            if let problem { Text(problem) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in on = SMAppService.mainApp.status == .enabled }
    }

    private func change(_ new: Bool) {
        problem = nil
        do {
            if new { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { problem = error.localizedDescription }
        on = SMAppService.mainApp.status == .enabled
        if new, SMAppService.mainApp.status == .requiresApproval { problem = "Allow it in System Settings, General, Login Items" }
    }
}

/// What every app does at its start and in its menu.
@MainActor
public enum Agent {
    /// Runs as a menu bar app. The hidden main menu is there for the shortcuts in the settings window: close, copy, paste.
    public static func run(_ delegate: NSApplicationDelegate) {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.mainMenu = mainMenu()
        withExtendedLifetime(delegate) { app.run() }
    }

    static func mainMenu() -> NSMenu {
        let main = NSMenu()
        for (title, items) in [("App", [("Close", #selector(NSWindow.performClose(_:)), "w"), ("Quit", #selector(NSApplication.terminate(_:)), "q")]),
                               ("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
                                         ("Select All", #selector(NSText.selectAll(_:)), "a")])] {
            let top = NSMenuItem(), sub = NSMenu(title: title)
            for (t, action, key) in items { sub.addItem(NSMenuItem(title: t, action: action, keyEquivalent: key)) }
            top.submenu = sub
            main.addItem(top)
        }
        return main
    }

    public static func item(_ title: String, _ target: AnyObject?, _ action: Selector?, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = target
        return i
    }

    static var showSettings: () -> Void = {}
    private final class Target: NSObject { @MainActor @objc func show() { Agent.showSettings() } }
    private static let target = Target()

    /// Settings and Quit, at the end of each menu.
    public static func addFooter(to menu: NSMenu, name: String, settings: (() -> Void)? = nil) {
        if let settings { showSettings = settings }
        menu.addItem(.separator())
        menu.addItem(item("Settings \u{2026}", target, #selector(Target.show), key: ","))
        menu.addItem(item("Quit \(name)", NSApp, #selector(NSApplication.terminate(_:)), key: "q"))
    }
}
