import Carbon
import Foundation

/// A system-wide hotkey via Carbon's RegisterEventHotKey (needs no permission).
final class Hotkey {
    private var ref: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void
    private static var instances: [UInt32: Hotkey] = [:]
    private static var nextID: UInt32 = 1
    private let id: UInt32

    /// Defaults: Control-Option-Space. Override with
    /// `defaults write com.entropinia.spill hotkeyKeyCode -int 49` and `hotkeyModifiers -int <carbon mask>`.
    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        self.action = action
        id = Hotkey.nextID
        Hotkey.nextID += 1
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { Hotkey.instances[hk.id]?.action() }
            return noErr
        }, 1, &spec, nil, &handlerRef)
        guard status == noErr else { return nil }
        let hkID = EventHotKeyID(signature: OSType(0x5350_494C), id: id) // 'SPIL'
        guard RegisterEventHotKey(keyCode, modifiers, hkID, GetApplicationEventTarget(), 0, &ref) == noErr else { return nil }
        Hotkey.instances[id] = self
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    static var defaultKeyCode: UInt32 { UInt32(kVK_Space) }
    static var defaultModifiers: UInt32 { UInt32(controlKey | optionKey) }
}
