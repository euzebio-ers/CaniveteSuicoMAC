import Cocoa
import ApplicationServices

/// Verifica as permissões de sistema de que o app precisa e orienta o usuário.
///
/// - Acessibilidade: necessária para o event tap (teclado) e para focar janelas.
/// - Gravação de Tela: só será necessária na fase das miniaturas do alternador
///   e para ler títulos de janelas de outros apps.
enum PermissionsManager {

    enum Pane {
        case accessibility
        case screenRecording

        var url: URL {
            switch self {
            case .accessibility:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
            case .screenRecording:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
            }
        }
    }

    // MARK: - Acessibilidade

    static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Pede a permissão: o macOS mostra o próprio aviso e adiciona o app à lista
    /// em Ajustes > Privacidade e Segurança > Acessibilidade (desligado).
    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Gravação de Tela

    static var hasScreenRecording: Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    // MARK: - Ajustes do Sistema

    static func openSettings(_ pane: Pane) {
        NSWorkspace.shared.open(pane.url)
    }

    // MARK: - Primeiro uso

    /// Se faltar Acessibilidade, explica por que e oferece abrir os Ajustes.
    static func checkOnLaunch() {
        if hasAccessibility {
            Log.permissions.info("Acessibilidade: concedida.")
            return
        }
        Log.permissions.notice("Acessibilidade: NÃO concedida.")

        // App de barra de menus fica em segundo plano: trazemos para a frente
        // para o alerta aparecer por cima.
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "O Canivete precisa de permissão de Acessibilidade"
        alert.informativeText = """
        Ela é usada para ler os atalhos de teclado (brilho, alternador de janelas, \
        modo limpeza) e para focar janelas de outros apps.

        Em Ajustes do Sistema > Privacidade e Segurança > Acessibilidade, \
        ative o Canivete. O app passa a funcionar sozinho assim que a permissão \
        for dada, sem precisar reabrir.
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Abrir Ajustes")
        alert.addButton(withTitle: "Agora não")

        if alert.runModal() == .alertFirstButtonReturn {
            requestAccessibility()
            openSettings(.accessibility)
        }
    }
}
