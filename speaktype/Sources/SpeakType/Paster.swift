import AppKit
import Carbon.HIToolbox

/// Puts text where the cursor is, through the clipboard, and gives the clipboard back afterwards.
@MainActor
enum Paster {
    enum Result { case pasted, copied, refused }

    static var trusted: Bool { AXIsProcessTrusted() }

    static func askForTrust() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }

    static func paste(_ text: String) -> Result {
        if IsSecureEventInputEnabled() { return .refused }  // a password field has the keyboard
        let board = NSPasteboard.general
        guard trusted else {
            board.clearContents()
            board.setString(text, forType: .string)
            return .copied
        }
        let before = (board.pasteboardItems ?? []).map { old -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for t in old.types { if let d = old.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        board.clearContents()
        board.writeObjects([item])
        let mine = board.changeCount
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard board.changeCount == mine else { return } // somebody copied something new meanwhile
            board.clearContents()
            if !before.isEmpty { board.writeObjects(before) }
        }
        return .pasted
    }
}
