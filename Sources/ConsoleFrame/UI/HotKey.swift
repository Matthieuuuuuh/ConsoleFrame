import AppKit
import Carbon.HIToolbox

/// Raccourci clavier global (API Carbon RegisterEventHotKey : aucune autorisation requise).
/// ⌃⌥⌘C affiche / masque la console, ⌃⌥⌘P montre / range la vraie fenêtre du jeu.
/// Chaque raccourci a son propre identifiant : le gestionnaire ne réagit qu'au sien.
@MainActor
final class HotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void
    fileprivate let id: UInt32
    private let displayString: String

    static let signature = OSType(0x4346_524D) // 'CFRM'
    static let displayString = "⌃⌥⌘C"
    static let peekDisplayString = "⌃⌥⌘P"

    init?(keyCode: UInt32 = UInt32(kVK_ANSI_C),
          modifiers: UInt32 = UInt32(controlKey | optionKey | cmdKey),
          id: UInt32 = 1,
          displayString: String = HotKey.displayString,
          action: @escaping () -> Void) {
        self.action = action
        self.id = id
        self.displayString = displayString

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), hotKeyEventHandler, 1, &eventType, userData, &handlerRef)
        guard status == noErr else {
            Log.warn("InstallEventHandler a échoué (\(status))")
            return nil
        }
        let hotKeyID = EventHotKeyID(signature: HotKey.signature, id: id)
        let registerStatus = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard registerStatus == noErr else {
            Log.warn("Raccourci \(displayString) indisponible (\(registerStatus)), peut-être déjà utilisé par une autre app")
            if let handlerRef { RemoveEventHandler(handlerRef) }
            return nil
        }
    }

    fileprivate func fire() {
        action()
    }
}

/// Rappel C (fonction globale, sans isolation) relayé sur le fil principal.
private func hotKeyEventHandler(_ callRef: EventHandlerCallRef?, _ event: EventRef?, _ userData: UnsafeMutableRawPointer?) -> OSStatus {
    guard let userData else { return OSStatus(eventNotHandledErr) }
    var pressed = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
    guard status == noErr else { return OSStatus(eventNotHandledErr) }
    return MainActor.assumeIsolated { () -> OSStatus in
        let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
        guard pressed.signature == HotKey.signature, pressed.id == hotKey.id else {
            return OSStatus(eventNotHandledErr)    // raccourci d'une autre instance : on laisse passer
        }
        hotKey.fire()
        return noErr
    }
}
