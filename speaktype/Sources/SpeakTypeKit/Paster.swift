import AppKit
import Common

/// Puts text where the cursor is, through the clipboard, and gives the clipboard back afterwards.
@MainActor
enum Paster {
    enum Result { case pasted, copied, refused }

    static func deliver(_ text: String, type: Bool) -> Result {
        let board = NSPasteboard.general
        guard type, Paste.trusted else {
            board.clearContents()
            board.setString(text, forType: .string)
            return .copied
        }
        if Paste.blocked { return .refused }                // a password field has the keyboard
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
        Paste.press {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard board.changeCount == mine else { return } // somebody copied something new meanwhile
                board.clearContents()
                if !before.isEmpty { board.writeObjects(before) }
            }
        }
        return .pasted
    }
}
