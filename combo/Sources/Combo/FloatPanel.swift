import AppKit
import Common
import SwiftUI

/// A small window that takes the keyboard without bringing Combo to the front: closing it leaves everything as it was.
final class FloatPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    @MainActor static func make(_ title: String, size: NSSize, min: NSSize, onTop: Bool = true) -> FloatPanel {
        let p = FloatPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        p.title = title
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = false
        p.minSize = min
        p.level = onTop ? .floating : .normal
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.center()
        p.setFrameAutosaveName(title)
        p.onEscape = { [weak p] in p?.orderOut(nil) }
        Theme.paint(p)
        return p
    }

    /// Back where it can be seen, if its screen is gone.
    func showOnScreen() {
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) { center() }
        makeKeyAndOrderFront(nil)
    }
}

extension View {
    /// The colours of Combo in a window of its own.
    func themed() -> some View { modifier(Themed()) }
}
