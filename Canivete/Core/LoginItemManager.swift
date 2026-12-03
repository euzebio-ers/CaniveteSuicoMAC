import AppKit
import ServiceManagement

/// Liga/desliga "Abrir no login" usando `SMAppService` (macOS 13+).
///
/// O app aparece em Ajustes do Sistema > Geral > Itens de Início.
/// Observação: funciona melhor com o app numa pasta fixa (ex.: /Applications);
/// se o .app mudar de lugar, pode ser preciso desligar e ligar de novo.
enum LoginItemManager {

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// O usuário precisa aprovar em Itens de Início (o macOS pode pedir).
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            Log.app.info("Abrir no login: \(enabled ? "ligado" : "desligado", privacy: .public)")
        } catch {
            Log.app.error("Falha ao alterar 'Abrir no login': \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
