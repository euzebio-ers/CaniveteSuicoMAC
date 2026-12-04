import Cocoa

/// Ícone e menu do app na barra de menus.
///
/// O menu é remontado toda vez que é aberto (`menuNeedsUpdate`), então sempre
/// mostra o estado atual dos módulos e das permissões.
final class StatusBarController: NSObject, NSMenuDelegate {

    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let modules: [FeatureModule]

    init(modules: [FeatureModule]) {
        self.modules = modules
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.button?.toolTip = "Canivete"
        updateIcon()

        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu

        // Quando um módulo muda de estado (ex.: "não dormir" expira), atualiza o ícone.
        NotificationCenter.default.addObserver(self, selector: #selector(moduleStateChanged),
                                               name: FeatureModule.stateDidChange, object: nil)
    }

    // MARK: - Ícone

    /// Ícone padrão (logo do Canivete, asset "MenuBarIcon"), ou o ícone do
    /// primeiro módulo ativo que pede um (ex.: xícara de café quando o
    /// "não dormir" está ligado).
    private func updateIcon() {
        let image: NSImage?
        if let symbol = modules.lazy.compactMap(\.activeStatusSymbol).first {
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Canivete")
        } else {
            image = NSImage(named: "MenuBarIcon")
                ?? NSImage(systemSymbolName: "wrench.and.screwdriver", accessibilityDescription: "Canivete")
            image?.size = NSSize(width: 18, height: 18)
        }
        image?.isTemplate = true   // segue as cores da barra (claro/escuro)
        statusItem.button?.image = image
    }

    @objc private func moduleStateChanged() {
        updateIcon()
    }

    // MARK: - Montagem do menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        Log.app.debug("Menu aberto: remontando itens.")
        menu.removeAllItems()

        let header = NSMenuItem(title: "Canivete", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        // Aviso de permissão, se faltar.
        if !PermissionsManager.hasAccessibility {
            let warn = NSMenuItem(title: "⚠️ Falta permissão de Acessibilidade…",
                                  action: #selector(openAccessibility), keyEquivalent: "")
            warn.target = self
            menu.addItem(warn)
        } else if !EventTapManager.shared.isRunning {
            let warn = NSMenuItem(title: "⚠️ Event tap inativo", action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }

        menu.addItem(.separator())

        // Um item por módulo: o item próprio do módulo (ex.: submenu)
        // ou um liga/desliga simples.
        for (index, module) in modules.enumerated() {
            if let custom = module.makeMenuItem() {
                custom.isEnabled = module.isAvailable
                menu.addItem(custom)
                continue
            }
            let title = module.isAvailable ? module.title : "\(module.title) (indisponível)"
            let item = NSMenuItem(title: title, action: #selector(toggleModule(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.state = module.isEnabled ? .on : .off
            item.isEnabled = module.isAvailable
            menu.addItem(item)
        }

        menu.addItem(.separator())

        // Abrir no login.
        let login = NSMenuItem(title: "Abrir no login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItemManager.isEnabled ? .on : (LoginItemManager.needsApproval ? .mixed : .off)
        menu.addItem(login)

        // Submenu de permissões, com o estado de cada uma.
        let permsItem = NSMenuItem(title: "Permissões", action: nil, keyEquivalent: "")
        let perms = NSMenu()
        let ax = NSMenuItem(title: "Acessibilidade: \(PermissionsManager.hasAccessibility ? "concedida" : "não concedida")",
                            action: #selector(openAccessibility), keyEquivalent: "")
        ax.target = self
        perms.addItem(ax)
        let sr = NSMenuItem(title: "Gravação de Tela: \(PermissionsManager.hasScreenRecording ? "concedida" : "não concedida")",
                            action: #selector(openScreenRecording), keyEquivalent: "")
        sr.target = self
        perms.addItem(sr)
        permsItem.submenu = perms
        menu.addItem(permsItem)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Sair do Canivete", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    // MARK: - Ações

    @objc private func toggleModule(_ sender: NSMenuItem) {
        Log.app.debug("Clique no menu: '\(sender.title, privacy: .public)' (tag \(sender.tag, privacy: .public)).")
        guard modules.indices.contains(sender.tag) else { return }
        let module = modules[sender.tag]
        module.setEnabled(!module.isEnabled)
    }

    @objc private func toggleLogin() {
        LoginItemManager.setEnabled(!LoginItemManager.isEnabled)
    }

    @objc private func openAccessibility() {
        PermissionsManager.requestAccessibility()
        PermissionsManager.openSettings(.accessibility)
    }

    @objc private func openScreenRecording() {
        // Ainda não é usada; o pedido de verdade vem na fase das miniaturas.
        PermissionsManager.openSettings(.screenRecording)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
