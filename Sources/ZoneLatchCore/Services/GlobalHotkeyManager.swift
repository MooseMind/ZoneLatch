import Carbon
import Foundation

public enum ZoneHotkeyAction: UInt32 {
    case zone1 = 1
    case zone2 = 2
    case zone3 = 3
    case zone4 = 4
    case zone5 = 5
    case zone6 = 6
    case zone7 = 7
    case zone8 = 8
    case zone9 = 9
    case nextZone = 20
    case previousZone = 21
    case maximize = 22
    case restore = 23
    case openLayoutEditor = 24
    case cycleLayout = 25
    case nextDisplay = 26
}

/// Registers system-wide keyboard shortcuts via Carbon `RegisterEventHotKey` (requires zero Input Monitoring prompts).
public final class GlobalHotkeyManager {
    public static let shared = GlobalHotkeyManager()

    public var onAction: ((ZoneHotkeyAction) -> Void)?

    private let signature: OSType = 0x5A4E4C54 // 'ZNLT'
    private var eventHandlerRef: EventHandlerRef?
    private var registeredHotKeys: [EventHotKeyRef] = []

    private init() {
        installCarbonHandler()
    }

    public func reload(from config: ZoneLatchConfig) {
        unregisterAll()
        guard config.isEnabled && config.enableGlobalHotkeys else { return }

        let mods = config.hotkeyChord.carbonModifiers

        let numberKeyCodes: [(ZoneHotkeyAction, Int)] = [
            (.zone1, kVK_ANSI_1),
            (.zone2, kVK_ANSI_2),
            (.zone3, kVK_ANSI_3),
            (.zone4, kVK_ANSI_4),
            (.zone5, kVK_ANSI_5),
            (.zone6, kVK_ANSI_6),
            (.zone7, kVK_ANSI_7),
            (.zone8, kVK_ANSI_8),
            (.zone9, kVK_ANSI_9)
        ]
        for (action, keyCode) in numberKeyCodes {
            register(action: action, keyCode: UInt32(keyCode), modifiers: mods)
        }

        register(action: .nextZone, keyCode: UInt32(kVK_RightArrow), modifiers: mods)
        register(action: .previousZone, keyCode: UInt32(kVK_LeftArrow), modifiers: mods)
        register(action: .maximize, keyCode: UInt32(kVK_UpArrow), modifiers: mods)
        register(action: .restore, keyCode: UInt32(kVK_DownArrow), modifiers: mods)
        register(action: .openLayoutEditor, keyCode: UInt32(kVK_ANSI_Grave), modifiers: mods)
        register(action: .cycleLayout, keyCode: UInt32(kVK_ANSI_Backslash), modifiers: mods)
        register(action: .nextDisplay, keyCode: UInt32(kVK_Tab), modifiers: mods)
    }

    public func unregisterAll() {
        for hk in registeredHotKeys {
            UnregisterEventHotKey(hk)
        }
        registeredHotKeys.removeAll()
    }

    deinit {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    private func register(action: ZoneHotkeyAction, keyCode: UInt32, modifiers: UInt32) {
        let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            registeredHotKeys.append(ref)
        }
    }

    private func installCarbonHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                var hkID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hkID
                )
                guard status == noErr,
                      hkID.signature == manager.signature,
                      let action = ZoneHotkeyAction(rawValue: hkID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                DispatchQueue.main.async {
                    manager.onAction?(action)
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }
}
