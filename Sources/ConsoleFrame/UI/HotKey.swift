import AppKit
import Carbon.HIToolbox

/// Raccourci clavier global (API Carbon RegisterEventHotKey : aucune autorisation requise).
/// Par défaut ⌃⌥⌘C pour afficher / masquer la console.
@MainActor
final class HotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let action: () -> Void

    static let displayString = "⌃⌥⌘C"

    init?(keyCode: UInt32 = UInt32(kVK_ANSI_C),
          modifiers: UInt32 = UInt32(controlKey | optionKey | cmdKey),
          action: @escaping () -> Void) {
        self.action = action

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), hotKeyEventHandler, 1, &eventType, userData, &handlerRef)
        guard status == noErr else {
            Log.warn("InstallEventHandler a échoué (\(status))")
            return nil
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x4346_524D), id: 1) // 'CFRM'
        let registerStatus = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        guard registerStatus == noErr else {
            Log.warn("Raccourci \(HotKey.displayString) indisponible (\(registerStatus)), peut-être déjà utilisé par une autre app")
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
    let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated {
        hotKey.fire()
    }
    return noErr
}
