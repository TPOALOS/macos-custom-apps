import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ComboCore
import Common
import SwiftUI

/// Puts the window in front at a place on the screen.
@MainActor
final class SnapSideFeature: NSObject, Feature {
    let name = "SnapSide"
    static let standard: [String: Any] = ["gap": 0, "again": true]
    private let store: Store
    private let hud = HUD()
    private(set) var keys: [(Snap, HotKey)] = []
    /// How windows were before they were first moved, the latest last.
    private var before: [(window: AXUIElement, frame: CGRect)] = []
    private var last: (window: AXUIElement, snap: Snap, frame: CGRect, turn: Int)?

    private static let shortcuts: [Snap: Int] = [.left: kVK_LeftArrow, .right: kVK_RightArrow, .top: kVK_UpArrow, .bottom: kVK_DownArrow, .topLeft: kVK_ANSI_U, .topRight: kVK_ANSI_I, .bottomLeft: kVK_ANSI_J,
                                                 .bottomRight: kVK_ANSI_K, .fill: kVK_Return, .centre: kVK_ANSI_E, .screen: kVK_ANSI_O, .restore: kVK_Delete]

    init(store: UserDefaults) { self.store = Store(store, Self.standard) }

    func start() {
        keys = Snap.allCases.map { s in
            (s, HotKey(store: "shortcut.\(s.rawValue)", in: store.defaults, standard: Shortcut(key: Self.shortcuts[s]!, modifiers: controlKey | optionKey), press: { [weak self] in self?.apply(s) }))
        }
    }

    func stop() {
        keys.forEach { $0.1.remove() }
        keys = []
        before = []
        last = nil
        hud.hide()
    }

    var shortcuts: [(String, HotKey)] { keys.map { ($0.0.title, $0.1) } }

    func fill(_ menu: NSMenu) {
        if !Paste.trusted { menu.addItem(ActionItem("Allow Moving Windows \u{2026}") { Paste.askForTrust() }) }
        for (s, k) in keys {
            let i = ActionItem(s.title) { [weak self] in DispatchQueue.main.async { self?.apply(s) } }
            k.shortcut?.show(in: i)
            menu.addItem(i)
            if s == .bottom || s == .bottomRight { menu.addItem(.separator()) }
        }
    }

    var settings: AnyView { AnyView(SnapSideSettings(keys: keys).defaultAppStorage(store.defaults)) }

    private func say(_ text: String, _ symbol: String) { hud.show(text, icon: .symbol(symbol), for: 2.5) }

    private func apply(_ snap: Snap) {
        guard Paste.trusted else {
            say("Allow Combo in System Settings, Privacy, Accessibility", "lock")
            Paste.askForTrust()
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(), let window = focused(app.processIdentifier), let now = frame(window) else {
            say("No window to move", "macwindow")
            return
        }
        if let full: Bool = value(window, "AXFullScreen"), full {
            say("Not in full screen", "macwindow")
            return
        }
        let main = NSScreen.screens.first?.frame.maxY ?? 0
        let areas = NSScreen.screens.map { Screens.flip($0.visibleFrame, mainHeight: main) }
        guard let i = Screens.index(of: now, in: areas) else { return }
        var turn = 0
        let target: CGRect
        switch snap {
        case .restore:
            guard let k = before.lastIndex(where: { CFEqual($0.window, window) }) else { return }
            target = before.remove(at: k).frame
        case .screen:
            guard areas.count > 1 else { say("There is only one screen", "display"); return }
            target = Screens.move(now, from: areas[i], to: areas[(i + 1) % areas.count])
        default:
            if store.bool(forKey: "again"), snap.isHalf, let l = last, l.snap == snap, CFEqual(l.window, window), abs(l.frame.minX - now.minX) < 2, abs(l.frame.width - now.width) < 2 { turn = l.turn + 1 }
            target = snap.frame(in: areas[i], window: now, gap: CGFloat(store.integer(forKey: "gap")), turn: turn) ?? now
        }
        if snap != .restore, !before.contains(where: { CFEqual($0.window, window) }) {
            before.append((window, now))
            if before.count > 40 { before.removeFirst() }
        }
        put(window, target)
        // some apps keep a smallest size: what counts is where the window really is
        last = frame(window).map { (window, snap, $0, turn) }
    }

    // MARK: windows of other apps

    private func focused(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)                 // an app that hangs must not hold up this one
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &v) == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let w = v as! AXUIElement
        AXUIElementSetMessagingTimeout(w, 0.5)
        return w
    }

    private func value<T>(_ e: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success else { return nil }
        return v as? T
    }

    private func frame(_ w: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?, origin = CGPoint.zero, size = CGSize.zero
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private func put(_ w: AXUIElement, _ r: CGRect) {
        var p = r.origin, s = r.size
        guard let position = AXValueCreate(.cgPoint, &p), let size = AXValueCreate(.cgSize, &s) else { return }
        // the size twice: a window is first held back by the edge of the screen it was on
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, size)
        AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, size)
    }
}

struct SnapSideSettings: View {
    let keys: [(Snap, HotKey)]
    @AppStorage("gap") private var gap = 0
    @AppStorage("again") private var again = true
    @State private var trusted = Paste.trusted

    var body: some View {
        Section("Windows") {
            if !trusted { LabeledContent("Moving windows needs the Accessibility permission") { Button("Allow \u{2026}") { Paste.askForTrust() } } }
            Picker("Space around windows", selection: $gap) { Text("None").tag(0); Text("Small").tag(6); Text("Medium").tag(12); Text("Large").tag(20) }
            Toggle(isOn: $again) {
                Text("A half chosen again changes its size")
                Text("Half, a third, two thirds")
            }
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in trusted = Paste.trusted }
        Section("Shortcuts") { ForEach(keys, id: \.0) { ShortcutRow($0.0.title, $0.1) } }
    }
}
