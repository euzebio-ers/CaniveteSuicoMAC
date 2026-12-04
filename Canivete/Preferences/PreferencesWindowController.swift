import Cocoa
import SwiftUI

/// Janela de Preferências (AppKit) que hospeda a tela em SwiftUI.
///
/// O Canivete é um app de barra de menus (sem Dock), então ao abrir a janela
/// é preciso ativar o app para ela vir para a frente e receber o teclado.
final class PreferencesWindowController: NSWindowController, NSWindowDelegate {

    private let model: PreferencesModel

    init(modules: [FeatureModule]) {
        model = PreferencesModel(modules: modules)
        let hosting = NSHostingController(rootView: PreferencesView(model: model))
        let window = PreferencesWindow(contentViewController: hosting)
        window.title = "Preferências do Canivete"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) não é usado")
    }

    func show() {
        model.refresh()
        if window?.isVisible != true { window?.center() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Ao voltar para a janela (ex.: depois de dar a permissão nos Ajustes),
    /// relê o estado da permissão e do item de login.
    func windowDidBecomeKey(_ notification: Notification) {
        model.refresh()
    }
}

/// Sem menu principal (app de barra de menus), ⌘W não chega sozinho à janela;
/// tratamos aqui.
private final class PreferencesWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
