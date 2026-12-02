import AppKit
import Carbon.HIToolbox

/// Presses Command-V in the app that is in front. Needs the Accessibility permission.
@MainActor
public enum Paste {
    public static var trusted: Bool { AXIsProcessTrusted() }
    public static func askForTrust() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    /// A password field has the keyboard.
    public static var blocked: Bool { IsSecureEventInputEnabled() }

    /// Waits until the keys of the shortcut are up, so that they do not mix with Command-V.
    public static func press(then done: @escaping @MainActor () -> Void = {}) { press(tries: 20, done) }

    private static func press(tries: Int, _ done: @escaping @MainActor () -> Void) {
        if tries > 0, !CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: [.maskControl, .maskAlternate, .maskShift, .maskCommand]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { press(tries: tries - 1, done) }
            return
        }
        let key = CGKeyCode(Keyboard.key(for: "v") ?? kVK_ANSI_V)
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }
        done()
    }
}
