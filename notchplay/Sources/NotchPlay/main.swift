import AppKit
import Combine
import NotchPlayCore
import ServiceManagement
import SwiftUI

/// Opens the island while the pointer is over it.
final class HoverView: NSHostingView<IslandView> {
    var onHover: ((Bool) -> Void)?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class IslandPanel: NSPanel {
    // the default keeps windows below the menu bar
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

@MainActor
final class App: NSObject, NSApplicationDelegate {
    private let now = NowPlaying()
    private var state: IslandState!
    private var panel: IslandPanel!
    private var item: NSStatusItem!
    private var login: NSMenuItem!
    private var watch: AnyCancellable?
    private var pending: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        state = IslandState(layout: Self.layout())
        panel = IslandPanel(contentRect: state.layout.closed, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let view = HoverView(rootView: IslandView(now: now, state: state))
        view.sizingOptions = []
        view.onHover = { [weak self] inside in self?.hover(inside) }
        panel.contentView = view

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "NotchPlay")
        let menu = NSMenu()
        menu.delegate = self
        login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit NotchPlay", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu

        watch = now.$track.map { $0 != nil }.removeDuplicates().sink { [weak self] visible in
            guard let self else { return }
            if visible { self.panel.orderFrontRegardless() } else { self.close(); self.panel.orderOut(nil) }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.relayout() }
        }
        now.start()
    }

    /// The screen with the notch if there is one, otherwise the screen with the menu bar.
    private static func layout() -> IslandLayout {
        let s = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
        guard let s else { return IslandLayout(screen: CGRect(x: 0, y: 0, width: 1280, height: 800), safeTop: 0, left: nil, right: nil, menuBarHeight: 24) }
        return IslandLayout(screen: s.frame, safeTop: s.safeAreaInsets.top, left: s.auxiliaryTopLeftArea, right: s.auxiliaryTopRightArea,
                      menuBarHeight: s.frame.maxY - s.visibleFrame.maxY)
    }

    private func relayout() {
        state.layout = Self.layout()
        state.open = false
        panel.setFrame(state.layout.closed, display: true)
    }

    private func hover(_ inside: Bool) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in if inside { self?.openUp() } else { self?.close() } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.12 : 0.25), execute: work)
    }

    private var animation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)
    }

    private func openUp() {
        guard now.track != nil, !state.open else { return }
        panel.setFrame(state.layout.open, display: true)      // grow the window first, then animate inside it
        withAnimation(animation) { state.open = true }
        now.refreshCurrent()
    }

    private func close() {
        guard state.open else { return }
        withAnimation(animation) { state.open = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, !self.state.open else { return }
            self.panel.setFrame(self.state.layout.closed, display: true)
        }
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert(error: error)
            a.runModal()
        }
    }
}

extension App: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) { login.state = SMAppService.mainApp.status == .enabled ? .on : .off }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
}
