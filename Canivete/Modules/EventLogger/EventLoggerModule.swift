import Cocoa

/// Módulo de diagnóstico (Fase 1): registra no console cada evento de teclado
/// que passa pelo event tap, sem alterar nada (sempre `.passThrough`).
///
/// Útil para descobrir keyCodes (ex.: fn+F1 = 122, fn+F2 = 120) e o que as
/// teclas de mídia/brilho enviam como eventos "systemDefined".
final class EventLoggerModule: FeatureModule {

    override var wantsKeyboardEvents: Bool { true }

    init() {
        super.init(id: "eventLogger", title: "Registrar eventos no console (debug)")
    }

    override func handle(_ event: CGEvent, type: CGEventType) -> EventDisposition {
        switch type {
        case .keyDown, .keyUp:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            Log.events.debug("\(type == .keyDown ? "keyDown" : "keyUp  ", privacy: .public) keyCode=\(keyCode, privacy: .public)\(isRepeat ? " (repetição)" : "", privacy: .public) flags=\(Self.describe(event.flags), privacy: .public)")

        case .flagsChanged:
            Log.events.debug("flagsChanged flags=\(Self.describe(event.flags), privacy: .public)")

        case kCGEventSystemDefined:
            // Teclas especiais chegam aqui com subtype 8 ("aux control buttons").
            // O código da tecla fica nos 16 bits altos de data1.
            if let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 {
                let data1 = nsEvent.data1
                let keyCode = (data1 & 0xFFFF_0000) >> 16
                let isDown = ((data1 & 0xFF00) >> 8) == 0x0A
                Log.events.debug("systemDefined tecla especial=\(keyCode, privacy: .public) \(isDown ? "down" : "up", privacy: .public)")
            } else {
                Log.events.debug("systemDefined (outro subtipo)")
            }

        default:
            break
        }
        return .passThrough
    }

    /// Converte os modificadores em texto legível, ex.: "⌥⇧fn".
    private static func describe(_ flags: CGEventFlags) -> String {
        var s = ""
        if flags.contains(.maskControl)     { s += "⌃" }
        if flags.contains(.maskAlternate)   { s += "⌥" }
        if flags.contains(.maskShift)       { s += "⇧" }
        if flags.contains(.maskCommand)     { s += "⌘" }
        if flags.contains(.maskSecondaryFn) { s += "fn" }
        if flags.contains(.maskAlphaShift)  { s += "⇪" }
        return s.isEmpty ? "-" : s
    }
}
