import Cocoa

/// Tipo de evento "systemDefined" (NX_SYSDEFINED = 14): teclas de mídia, volume,
/// brilho etc. Não existe um caso pronto em `CGEventType` para ele.
let kCGEventSystemDefined = CGEventType(rawValue: 14)!

/// Dono do ÚNICO `CGEvent` tap do app.
///
/// Recebe todos os eventos de teclado do sistema e os repassa, em ordem, aos
/// módulos ligados que pediram teclado. O primeiro módulo que responder
/// `.consume` engole o evento.
///
/// Decisões importantes:
/// - O tap roda no run loop PRINCIPAL. Se o app travar, o callback não responde,
///   o macOS desativa o tap por timeout e o teclado volta a funcionar sozinho.
///   Se o app fechar ou cair, o tap some junto com o processo.
/// - Quando o macOS desativa o tap (`tapDisabledByTimeout` / `tapDisabledByUserInput`),
///   ele é reativado na hora.
/// - Criar um tap que pode modificar eventos exige permissão de Acessibilidade.
///   Sem ela, `tapCreate` devolve `nil`; nesse caso tentamos de novo periodicamente.
final class EventTapManager {
    static let shared = EventTapManager()

    /// Módulos que podem receber eventos (definido pelo AppDelegate).
    var modules: [FeatureModule] = []

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryTimer: Timer?

    /// Eventos que o tap escuta.
    private let eventMask: CGEventMask =
        (1 << CGEventType.keyDown.rawValue) |
        (1 << CGEventType.keyUp.rawValue) |
        (1 << CGEventType.flagsChanged.rawValue) |
        (1 << kCGEventSystemDefined.rawValue)

    var isRunning: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    private init() {}

    // MARK: - Ligar / desligar

    /// Tenta criar o tap. Se ainda não houver permissão, tenta de novo a cada 2 s.
    func start() {
        guard tap == nil else { return }
        if createTap() { return }

        Log.eventTap.notice("Não foi possível criar o event tap (falta Acessibilidade?). Tentando de novo a cada 2 s.")
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if self.createTap() {
                timer.invalidate()
                self.retryTimer = nil
            }
        }
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        Log.eventTap.info("Event tap parado.")
    }

    private func createTap() -> Bool {
        // `refcon` leva um ponteiro para este objeto até o callback em C.
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,       // eventos da sessão do usuário
            place: .headInsertEventTap,    // antes de qualquer outro tap
            options: .defaultTap,          // pode modificar/descartar eventos
            eventsOfInterest: eventMask,
            callback: eventTapCallback,
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)

        tap = newTap
        runLoopSource = source
        Log.eventTap.info("Event tap criado e ativo.")
        return true
    }

    // MARK: - Tratamento dos eventos

    /// Chamado pelo callback em C para cada evento. Deve ser rápido.
    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // O macOS desativa o tap se o callback demorar ou por ação do usuário:
        // reativamos imediatamente.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            Log.eventTap.notice("Event tap foi desativado pelo sistema (\(type == .tapDisabledByTimeout ? "timeout" : "entrada do usuário", privacy: .public)). Reativando.")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        for module in modules where module.isEnabled && module.wantsKeyboardEvents {
            if module.handle(event, type: type) == .consume {
                return nil   // evento descartado
            }
        }
        return Unmanaged.passUnretained(event)
    }
}

/// Callback em C exigido pelo `CGEvent.tapCreate`. Só repassa ao gerenciador.
private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<EventTapManager>.fromOpaque(refcon).takeUnretainedValue()
    return manager.handle(type: type, event: event)
}
