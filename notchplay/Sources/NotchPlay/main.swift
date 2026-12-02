import AppKit
import Combine
import Common
import NotchPlayCore
import SwiftUI

/// Lies on the closed island and notices the pointer.
final class TriggerView: NSView {
    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    var onClick: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { onEnter?() }
    override func mouseExited(with event: NSEvent) { onExit?() }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class IslandHost: NSHostingView<IslandView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class IslandPanel: NSPanel {
    init(_ rect: NSRect, level: Int, view: NSView) {
        super.init(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        self.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + level)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        contentView = view
    }

    // the default keeps windows below the menu bar
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let now = NowPlaying()
    private lazy var settings = SettingsWindow("NotchPlay Settings") { SettingsView() }
    private var state: IslandState!
    private var panel: IslandPanel!
    private var trigger: IslandPanel!
    private var item: NSStatusItem!
    private var watch: AnyCancellable?
    private var opening: DispatchWorkItem?
    private var hiding: DispatchWorkItem?
    private var hidden = false                                  // a paused song that was put away
    private var pointer: Timer?
    private var outside: Date?
    private var players = Set<Player>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: Prefs.standard)
        state = IslandState(layout: Self.layout())
        let host = IslandHost(rootView: IslandView(now: now, state: state))
        host.sizingOptions = []
        panel = IslandPanel(state.layout.window, level: 3, view: host)
        panel.ignoresMouseEvents = true                         // while closed, clicks around the island are for others
        let t = TriggerView()
        t.onEnter = { [weak self] in self?.entered() }
        t.onExit = { [weak self] in self?.opening?.cancel() }
        t.onClick = { [weak self] in self?.openUp() }
        trigger = IslandPanel(state.layout.closed, level: 2, view: t)
        trigger.backgroundColor = NSColor.black.withAlphaComponent(0.01)      // a fully clear window would let clicks through

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "NotchPlay")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.isVisible = Prefs.menuIcon

        players = Prefs.players
        watch = now.$track.map { $0.map(\.playing) }.removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in self?.trackChanged() }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout() }
        }
        Agent.onSettingsChange { [weak self] in self?.apply() }
        now.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings.show()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let t = now.track
        menu.addItem(Agent.item(t.map { $0.artist.isEmpty ? $0.title : "\($0.title) \u{2013} \($0.artist)" }.map { $0.count > 60 ? $0.prefix(59) + "\u{2026}" : $0 } ?? "Nothing is playing", nil, nil))
        Agent.addFooter(to: menu, name: "NotchPlay", target: self, settings: #selector(openSettings))
    }

    @objc private func openSettings() { settings.show() }

    private func apply() {
        if item.isVisible != Prefs.menuIcon { item.isVisible = Prefs.menuIcon }
        if players != Prefs.players {
            players = Prefs.players
            now.choose()
        }
        relayout()
        trackChanged()
    }

    /// The screen with the notch if there is one, otherwise the screen with the menu bar.
    private static func layout() -> IslandLayout {
        let notched = Prefs.mainScreen ? nil : NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
        guard let s = notched ?? NSScreen.screens.first else {
            return IslandLayout(screen: CGRect(x: 0, y: 0, width: 1280, height: 800), safeTop: 0, left: nil, right: nil, menuBarHeight: 24)
        }
        return IslandLayout(screen: s.frame, safeTop: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea, right: s.auxiliaryTopRightArea,
                            menuBarHeight: s.frame.maxY - s.visibleFrame.maxY, size: Prefs.size)
    }

    private func relayout() {
        let l = Self.layout()
        guard l != state.layout else { return }
        close(animated: false)
        state.layout = l
        panel.setFrame(l.window, display: true)
        trigger.setFrame(l.closed, display: true)
    }

    // MARK: showing and hiding

    private var animation: Animation? { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .smooth(duration: 0.36) }

    private func trackChanged() {
        hiding?.cancel()
        let paused = now.track.map { !$0.playing } ?? false
        if !paused { hidden = false }
        if paused, let wait = Prefs.hideAfter, !hidden {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hidden = true
                self.updateShown()
            }
            hiding = work
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
        }
        if Prefs.hideAfter == nil { hidden = false }
        updateShown()
    }

    private func updateShown() {
        let show = now.track != nil && !(hidden && !state.open)
        guard show != state.shown else { return }
        if show {
            panel.setFrame(state.layout.window, display: true)
            panel.orderFrontRegardless()
            trigger.orderFrontRegardless()
            panel.orderFrontRegardless()
            withAnimation(animation) { state.shown = true }
        } else {
            close(animated: true)
            trigger.orderOut(nil)
            withAnimation(animation) { state.shown = false }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, !self.state.shown else { return }
                self.panel.orderOut(nil)
            }
        }
    }

    // MARK: opening and closing

    private func entered() {
        guard !Prefs.opensOnClick else { return }
        opening?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state.layout.closed.insetBy(dx: -1, dy: -2).contains(NSEvent.mouseLocation) else { return }
            self.openUp()
        }
        opening = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Prefs.hoverDelay, execute: work)
    }

    private func openUp() {
        opening?.cancel()
        guard now.track != nil, state.shown, !state.open else { return }
        panel.ignoresMouseEvents = false
        withAnimation(animation) { state.open = true }
        now.refreshCurrent()
        outside = nil
        // Whether the pointer has left is looked up: the event for it is lost when a menu opens or the space changes.
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        RunLoop.main.add(t, forMode: .common)
        pointer = t
    }

    private func look() {
        if state.layout.holds(NSEvent.mouseLocation) || NSEvent.pressedMouseButtons != 0 { outside = nil; return }
        guard let since = outside else { outside = Date(); return }
        if Date().timeIntervalSince(since) > 0.25 { close(animated: true) }
    }

    private func close(animated: Bool) {
        opening?.cancel()
        pointer?.invalidate()
        pointer = nil
        guard state.open else { return }
        panel.ignoresMouseEvents = true
        if animated { withAnimation(animation) { state.open = false } } else { state.open = false }
        if hidden { updateShown() }
    }
}

MainActor.assumeIsolated { Agent.run(App()) }
