import Cocoa
import ApplicationServices

/// Traz para a frente a janela (ou o app) escolhida no alternador.
///
/// Combina a API de Acessibilidade (para escolher a janela EXATA, inclusive
/// entre várias do mesmo app) com `NSRunningApplication.activate`.
enum WindowFocuser {

    /// Faz chamadas de Acessibilidade: chamar FORA da thread principal.
    static func focus(_ item: SwitcherItem) {
        guard let app = NSRunningApplication(processIdentifier: item.pid) else { return }

        if app.isHidden { app.unhide() }

        let axApp = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(axApp, 0.5)

        if let window = item.axWindow {
            AXUIElementSetMessagingTimeout(window, 0.5)
            if item.isMinimized {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            // Marca como janela principal do app e a coloca por cima das outras dele.
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }

        // Traz o app para a frente.
        AXUIElementSetAttributeValue(axApp, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        DispatchQueue.main.async {
            app.activate(options: [])
        }

        // Alguns apps reordenam as próprias janelas ao serem ativados:
        // levantamos a janela escolhida de novo logo em seguida.
        if let window = item.axWindow {
            DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.05) {
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
        }

        Log.modules.debug("Alternador: foco em \(item.appName, privacy: .public) — \(item.windowTitle ?? "(sem janela)", privacy: .public)")
    }
}
