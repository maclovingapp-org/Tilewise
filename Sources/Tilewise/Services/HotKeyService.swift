import AppKit
import Carbon.HIToolbox
import Observation
import TilewiseCore

/// System-wide shortcuts through Carbon's `RegisterEventHotKey`.
///
/// This registers specific key combinations with the window server; Tilewise is told only when one of its own
/// combinations is pressed. It never sees other keystrokes, and needs neither Input Monitoring nor
/// Accessibility.
@Observable
final class HotKeyService {
    /// Combinations macOS refused, by target, with the reason in plain words.
    private(set) var registrationErrors: [TileTarget: String] = [:]
    private(set) var isSuspended = false

    @ObservationIgnored var onTrigger: ((TileTarget) -> Void)?
    @ObservationIgnored private var hotKeys: [UInt32: EventHotKeyRef] = [:]
    @ObservationIgnored private var targetsByID: [UInt32: TileTarget] = [:]
    @ObservationIgnored private var handlerRef: EventHandlerRef?
    @ObservationIgnored private var current = ShortcutBook()

    private static let signature: OSType = 0x5457_4953 // 'TWIS'

    func install() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            guard result == noErr, hotKeyID.signature == HotKeyService.signature else { return OSStatus(eventNotHandledErr) }
            let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { service.fire(id: hotKeyID.id) }
            return noErr
        }, 1, &spec, context, &handlerRef)
        if status != noErr { Log.shortcuts.error("Could not install the hot key handler (\(status, privacy: .public))") }
    }

    /// Replaces all registrations with the book's.
    func apply(_ book: ShortcutBook) {
        guard book != current || hotKeys.isEmpty else { return }
        current = book
        guard !isSuspended else { return }
        register(book)
    }

    /// Unregisters everything while a shortcut is being recorded, so any combination can be typed.
    func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        unregisterAll()
    }

    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        register(current)
    }

    private func register(_ book: ShortcutBook) {
        unregisterAll()
        var errors: [TileTarget: String] = [:]
        var nextID: UInt32 = 1
        for (target, combo) in book.bindings.sorted(by: { $0.key.id < $1.key.id }) {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: Self.signature, id: nextID)
            let status = RegisterEventHotKey(UInt32(combo.keyCode), Self.carbonModifiers(combo.modifiers), id,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                hotKeys[nextID] = ref
                targetsByID[nextID] = target
            } else if status == OSStatus(eventHotKeyExistsErr) {
                errors[target] = "Another app already uses \(combo). Pick another shortcut, or change it in that app."
            } else {
                errors[target] = "macOS didn’t accept \(combo) (error \(status))."
            }
            nextID += 1
        }
        if errors != registrationErrors { registrationErrors = errors }
        Log.shortcuts.notice("Registered \(self.hotKeys.count, privacy: .public) shortcuts, \(errors.count, privacy: .public) refused")
    }

    private func unregisterAll() {
        for ref in hotKeys.values { UnregisterEventHotKey(ref) }
        hotKeys.removeAll()
        targetsByID.removeAll()
    }

    private func fire(id: UInt32) {
        guard let target = targetsByID[id] else { return }
        onTrigger?(target)
    }

    #if DEBUG
    /// QA: sends a genuine Carbon hot key event for `target` through the installed handler, exactly as a key
    /// press would arrive.
    func qaDeliver(_ target: TileTarget) {
        guard let id = targetsByID.first(where: { $0.value == target })?.key else { return }
        var event: EventRef?
        guard CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, EventAttributes(kEventAttributeNone), &event) == noErr,
              let event else { return }
        var hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &hotKeyID)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        ReleaseEvent(event)
    }
    #endif

    static func carbonModifiers(_ modifiers: KeyModifiers) -> UInt32 {
        var value = 0
        if modifiers.contains(.command) { value |= cmdKey }
        if modifiers.contains(.option) { value |= optionKey }
        if modifiers.contains(.control) { value |= controlKey }
        if modifiers.contains(.shift) { value |= shiftKey }
        return UInt32(value)
    }

    static func modifiers(fromCarbon value: Int) -> KeyModifiers {
        var m: KeyModifiers = []
        if value & cmdKey != 0 { m.insert(.command) }
        if value & optionKey != 0 { m.insert(.option) }
        if value & controlKey != 0 { m.insert(.control) }
        if value & shiftKey != 0 { m.insert(.shift) }
        return m
    }

    static func modifiers(from flags: NSEvent.ModifierFlags) -> KeyModifiers {
        var m: KeyModifiers = []
        if flags.contains(.command) { m.insert(.command) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.control) { m.insert(.control) }
        if flags.contains(.shift) { m.insert(.shift) }
        return m
    }

    /// Shortcuts macOS has turned on in Keyboard › Keyboard Shortcuts, for conflict messages.
    static func systemReservedShortcuts() -> [ReservedShortcut] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr, let array = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return array.compactMap { entry in
            guard (entry[kHISymbolicHotKeyEnabled as String] as? Bool) ?? false,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let mods = entry[kHISymbolicHotKeyModifiers as String] as? Int,
                  code >= 0, code < 0xFFFF
            else { return nil }
            return ReservedShortcut(combo: KeyCombo(keyCode: UInt16(code), modifiers: modifiers(fromCarbon: mods)),
                                    owner: "a shortcut in Keyboard settings")
        }
    }
}
