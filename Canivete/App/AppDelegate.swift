import Cocoa

/// Ciclo de vida do app: cria os módulos, o menu da barra e o event tap central.
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// Todos os módulos do app, na ordem em que aparecem no menu
    /// e em que recebem eventos de teclado.
    /// Novas funções (brilho, não dormir, limpeza, alternador) entram aqui.
    private(set) var modules: [FeatureModule] = []

    private var statusBar: StatusBarController?
    private var preferences: PreferencesWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.app.info("Canivete iniciado.")

        // Padrões das Preferências (antes de qualquer módulo ler um valor).
        Settings.registerDefaults()

        // A ordem importa: módulos que engolem teclas vêm antes do logger,
        // e o logger (debug) fica por último para ver só o que sobrou.
        // O modo limpeza vem antes do brilho: quando ativo, ele engole TODAS
        // as teclas antes que qualquer outro módulo as veja.
        modules = [
            KeepAwakeModule(),
            CleaningModeModule(),
            WindowSwitcherModule(),
            KeyboardBrightnessModule(),
        ]
        #if DEBUG
        // Diagnóstico de teclas: só nos builds de desenvolvimento.
        // A versão instalada (Release) não registra o que é digitado.
        modules.append(EventLoggerModule())
        #endif

        // O event tap só repassa eventos a módulos ligados que pedem teclado.
        EventTapManager.shared.modules = modules

        let preferences = PreferencesWindowController(modules: modules)
        self.preferences = preferences
        statusBar = StatusBarController(modules: modules)
        statusBar?.onOpenPreferences = { preferences.show() }

        // Restaura os módulos que estavam ligados na última execução.
        modules.forEach { $0.restoreSavedState() }

        // Verifica permissões e liga o tap (se faltar permissão, ele fica
        // tentando de novo até o usuário conceder).
        PermissionsManager.checkOnLaunch()
        EventTapManager.shared.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Libera tudo: nenhum módulo pode deixar o sistema em estado alterado
        // (teclado bloqueado, Mac impedido de dormir etc.).
        modules.forEach { $0.shutdown() }
        EventTapManager.shared.stop()
        Log.app.info("Canivete encerrado.")
    }
}
