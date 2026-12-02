import Carbon.HIToolbox

/// A system-wide shortcut. Registered with Carbon, which needs no permission and sees no other keys.
@MainActor
final class HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false
    private var ref: EventHotKeyRef?

    /// nil when another app already uses the shortcut.
    init?(id: UInt32, key: Int, modifiers: Int, action: @escaping () -> Void) {
        if !Self.installed {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                MainActor.assumeIsolated { HotKey.actions[hk.id]?() }
                return noErr
            }, 1, &spec, nil, nil)
            guard status == noErr else { return nil }
            Self.installed = true
        }
        let hk = EventHotKeyID(signature: 0x5450_4F41, id: id)
        guard RegisterEventHotKey(UInt32(key), UInt32(modifiers), hk, GetApplicationEventTarget(), 0, &ref) == noErr else { return nil }
        Self.actions[id] = action
    }
}
