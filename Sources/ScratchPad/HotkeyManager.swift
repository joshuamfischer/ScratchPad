import Carbon
import Foundation

final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    private static weak var sharedInstance: HotkeyManager?

    init() {
        HotkeyManager.sharedInstance = self
        installHandler()
    }

    deinit {
        unregister()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    func register(preset: HotkeyPreset, handler: @escaping () -> Void) {
        unregister()
        self.onTrigger = handler

        let (keyCode, modifiers) = carbonParams(for: preset)
        let hotKeyID = EventHotKeyID(signature: OSType(0x53504144), id: 1) // 'SPAD'

        RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, _ -> OSStatus in
                DispatchQueue.main.async {
                    HotkeyManager.sharedInstance?.onTrigger?()
                }
                return noErr
            },
            1,
            &eventSpec,
            nil,
            &eventHandlerRef
        )
    }

    private func carbonParams(for preset: HotkeyPreset) -> (UInt32, UInt32) {
        switch preset {
        case .ctrlOptSpace:
            return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        case .ctrlOptN:
            return (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey))
        case .cmdOptN:
            return (UInt32(kVK_ANSI_N), UInt32(cmdKey | optionKey))
        case .ctrlShiftSpace:
            return (UInt32(kVK_Space), UInt32(controlKey | shiftKey))
        }
    }
}
