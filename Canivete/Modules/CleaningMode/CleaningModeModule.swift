import Cocoa
import Carbon.HIToolbox   // IsSecureEventInputEnabled()

/// Fase 4 — modo limpeza (estilo KeyboardClean + Touchpad Clean).
///
/// Ao ativar:
/// - o TECLADO fica bloqueado: o event tap descarta keyDown, keyUp,
///   flagsChanged e systemDefined (mídia, brilho, volume);
/// - o TRACKPAD continua funcionando (eventos de mouse não passam pelo tap);
/// - cada monitor ganha um overlay escuro com um cadeado no centro.
///   Clicar e segurar o cadeado por 1 s desbloqueia. Não há atalho de teclado.
///
/// Segurança:
/// - Se o app fechar ou cair, o event tap morre junto e o teclado volta.
/// - Se o app travar, o macOS desativa o tap por timeout e o teclado volta.
/// - Só liga se o event tap estiver ativo e se nenhum app estiver com
///   "entrada segura" (campo de senha), que impediria o bloqueio.
/// - Nunca religa sozinho ao abrir o app.
/// - Reserva: o menu 🔧 tem "Encerrar modo limpeza" (acessível pelo trackpad
///   se, por algum motivo, o overlay não aparecer).
///
/// Limitações do hardware/sistema: o botão de ligar/Touch ID não pode ser
/// bloqueado, e a luz do Caps Lock pode acender mesmo com o evento descartado.
final class CleaningModeModule: FeatureModule {

    private var overlays: [CleaningOverlayWindow] = []
    private var blockedCount = 0

    override var wantsKeyboardEvents: Bool { true }
    /// É uma ação momentânea (menu), não um liga/desliga permanente.
    override var isUserToggleable: Bool { false }

    init() {
        super.init(id: "cleaningMode", title: "Modo limpeza")
    }

    /// Nunca religa sozinho: com "Abrir no login", isso travaria o teclado no login.
    override func restoreSavedState() {}

    // MARK: - Menu

    override func makeMenuItem() -> NSMenuItem? {
        let item: NSMenuItem
        if isEnabled {
            item = NSMenuItem(title: "Encerrar modo limpeza", action: #selector(stopFromMenu), keyEquivalent: "")
        } else {
            item = NSMenuItem(title: "Modo limpeza (bloquear teclado)…", action: #selector(startFromMenu), keyEquivalent: "")
        }
        item.target = self
        return item
    }

    @objc private func startFromMenu() {
        // Sem event tap ativo, o overlay apareceria mas o teclado NÃO ficaria bloqueado.
        guard EventTapManager.shared.isRunning else {
            showAlert("Não foi possível iniciar o modo limpeza",
                      "O bloqueio do teclado precisa da permissão de Acessibilidade. Confira em Permissões, no menu do Canivete.")
            return
        }
        // Com entrada segura ligada (ex.: um campo de senha em foco), o macOS
        // esconde as teclas do event tap, e o bloqueio não funcionaria.
        if IsSecureEventInputEnabled() {
            showAlert("Não foi possível iniciar o modo limpeza",
                      "Algum app está com a entrada segura ativa (por exemplo, um campo de senha em foco). Saia do campo de senha e tente de novo.")
            return
        }
        setEnabled(true)
    }

    @objc private func stopFromMenu() {
        setEnabled(false)
    }

    private func showAlert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.runModal()
    }

    // MARK: - Ligar / desligar

    override func didEnable() {
        blockedCount = 0
        showOverlays()
        // Monitor conectado/desconectado ou resolução alterada: refaz os overlays.
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        Log.modules.info("Modo limpeza: teclado bloqueado.")
    }

    override func didDisable() {
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        hideOverlays()
        Log.modules.info("Modo limpeza: teclado liberado (\(self.blockedCount, privacy: .public) eventos bloqueados).")
    }

    @objc private func screensChanged() {
        guard isEnabled else { return }
        Log.modules.info("Modo limpeza: monitores mudaram, refazendo overlays.")
        showOverlays()
    }

    // MARK: - Overlays

    private func showOverlays() {
        hideOverlays()
        overlays = NSScreen.screens.map { screen in
            CleaningOverlayWindow(screen: screen) { [weak self] in
                self?.setEnabled(false)
            }
        }
        for window in overlays {
            window.alphaValue = 0
            window.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            for window in overlays { window.animator().alphaValue = 1 }
        }
    }

    private func hideOverlays() {
        overlays.forEach { $0.orderOut(nil) }
        overlays.removeAll()
    }

    // MARK: - Bloqueio do teclado

    override func handle(_ event: CGEvent, type: CGEventType) -> EventDisposition {
        switch type {
        case .keyDown, .keyUp, .flagsChanged, kCGEventSystemDefined:
            blockedCount += 1
            return .consume
        default:
            return .passThrough
        }
    }
}
