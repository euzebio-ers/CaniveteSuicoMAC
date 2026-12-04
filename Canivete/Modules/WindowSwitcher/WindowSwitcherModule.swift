import Cocoa

/// Fase 5 — alternador de janelas no ⌘Tab (substitui o nativo enquanto ligado).
///
/// Uso (igual ao nativo):
/// - segure ⌘ e aperte Tab: abre o painel e avança a seleção;
/// - ⇧Tab, ⌘` ou ← voltam; → avança;
/// - soltar ⌘ foca o item selecionado; Esc cancela;
/// - também dá para passar o mouse e clicar num ícone.
/// Um ⌘Tab rápido (apertar e soltar) volta para a janela anterior sem
/// nem mostrar o painel.
///
/// Desligar o módulo no menu devolve o ⌘Tab nativo do macOS.
///
/// Desempenho: o callback do event tap só mexe em estado simples. A lista de
/// janelas (chamadas de Acessibilidade, que podem ser lentas) é montada numa
/// fila de fundo; o foco também.
final class WindowSwitcherModule: FeatureModule {

    private enum KeyCode {
        static let tab: Int64 = 48
        static let grave: Int64 = 50      // tecla ` (⌘` volta, como no nativo)
        static let escape: Int64 = 53
        static let returnKey: Int64 = 36
        static let left: Int64 = 123
        static let right: Int64 = 124
    }

    /// Espera antes de mostrar o painel: um ⌘Tab rápido troca sem "piscar" o painel.
    /// Ajustável nas Preferências.
    private var showDelay: TimeInterval { Settings.switcherShowDelay }

    private let lister = WindowLister()
    /// Ordem de foco das janelas (inclusive minimizadas e trocas dentro do mesmo app).
    private let focusTracker = WindowFocusTracker()
    private let panel = SwitcherPanel()
    private let queue = DispatchQueue(label: "com.euzebio.canivete.windowSwitcher", qos: .userInteractive)

    // Estado da sessão atual do alternador (só na thread principal).
    private var isActive = false          // ⌘ ainda pressionado, alternador aberto
    private var commitPending = false     // ⌘ solto antes de a lista ficar pronta
    private var session = 0               // invalida listas de sessões antigas
    private var items: [SwitcherItem]?
    private var requestedOffset = 0       // seleção pedida antes de a lista chegar
    private var selected = 0
    private var startedAt = Date()
    private var swallowedKeyUps: Set<Int64> = []

    override var wantsKeyboardEvents: Bool { true }

    init() {
        super.init(id: "windowSwitcher", title: "Alternador de janelas (⌘Tab)")
        panel.onHover = { [weak self] index in self?.select(index) }
        panel.onClick = { [weak self] index in
            self?.select(index)
            self?.commit()
        }
    }

    override func didEnable() {
        // Diagnóstico: monta a lista uma vez e registra no log (debug).
        focusTracker.refreshObservers()
        let build = makeListBuilder()
        queue.async {
            let items = build()
            let summary = items.prefix(12).map { "\($0.appName)\($0.windowTitle.map { " — \($0)" } ?? "")\($0.isMinimized ? " (min)" : "")" }
            Log.modules.info("Alternador: \(items.count, privacy: .public) itens. Primeiros: \(summary.joined(separator: " | "), privacy: .public)")
        }
    }

    override func didDisable() {
        cancel()
    }

    // MARK: - Teclado (dentro do callback do event tap: precisa ser rápido)

    override func handle(_ event: CGEvent, type: CGEventType) -> EventDisposition {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        switch type {
        case .keyDown:
            if !isActive {
                // Só ⌘Tab (ou ⌘⇧Tab) abre o alternador; ⌃/⌥ juntos não.
                guard keyCode == KeyCode.tab,
                      flags.contains(.maskCommand),
                      flags.intersection([.maskControl, .maskAlternate]).isEmpty else {
                    return .passThrough
                }
                swallowedKeyUps.insert(keyCode)
                begin(backwards: flags.contains(.maskShift))
                return .consume
            }

            // Alternador aberto: todas as teclas são dele.
            swallowedKeyUps.insert(keyCode)
            switch keyCode {
            case KeyCode.tab:       move(by: flags.contains(.maskShift) ? -1 : 1)
            case KeyCode.grave:     move(by: -1)
            case KeyCode.left:      move(by: -1)
            case KeyCode.right:     move(by: 1)
            case KeyCode.escape:    cancel()
            case KeyCode.returnKey: commit()
            default:                break
            }
            return .consume

        case .keyUp:
            // Engole o "soltar" das teclas cujo "apertar" foi engolido.
            return swallowedKeyUps.remove(keyCode) != nil ? .consume : .passThrough

        case .flagsChanged:
            // Soltou ⌘: confirma a escolha. O evento segue normalmente
            // (o sistema precisa saber que o ⌘ foi solto).
            if isActive && !flags.contains(.maskCommand) {
                commit()
            }
            return .passThrough

        default:
            return .passThrough
        }
    }

    // MARK: - Sessão do alternador

    /// Copia (na thread principal) tudo o que a montagem da lista precisa e
    /// devolve uma função para rodar na fila de fundo.
    private func makeListBuilder() -> () -> [SwitcherItem] {
        let apps = lister.snapshotApps()
        let ranks = focusTracker.rankByWindowID()
        let includeMinimized = Settings.switcherIncludeMinimized
        return { WindowLister.buildItems(from: apps, focusRanks: ranks, includeMinimized: includeMinimized) }
    }

    private func begin(backwards: Bool) {
        isActive = true
        commitPending = false
        session += 1
        items = nil
        requestedOffset = backwards ? -1 : 1
        startedAt = Date()

        let currentSession = session
        let build = makeListBuilder()
        queue.async { [weak self] in
            let built = build()
            DispatchQueue.main.async {
                guard let self, self.session == currentSession else { return }
                self.itemsLoaded(built)
            }
        }
    }

    private func itemsLoaded(_ built: [SwitcherItem]) {
        items = built
        guard !built.isEmpty else {
            isActive = false
            return
        }
        selected = wrap(requestedOffset, count: built.count)

        if commitPending {
            // ⌘ já foi solto (⌘Tab rápido): troca direto, sem mostrar o painel.
            commitPending = false
            focus(built[selected])
            return
        }
        guard isActive else { return }

        // Mostra o painel só depois do pequeno atraso.
        let currentSession = session
        let wait = max(0, showDelay - Date().timeIntervalSince(startedAt))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self, self.isActive, self.session == currentSession, let items = self.items else { return }
            self.panel.show(items: items, selected: self.selected)
        }
    }

    private func move(by delta: Int) {
        if let items, !items.isEmpty {
            select(wrap(selected + delta, count: items.count))
        } else {
            requestedOffset += delta
        }
    }

    private func select(_ index: Int) {
        guard let items, items.indices.contains(index) else { return }
        selected = index
        panel.select(index)
    }

    private func commit() {
        guard isActive else { return }
        isActive = false
        panel.hide()
        if let items, items.indices.contains(selected) {
            focus(items[selected])
        } else {
            // A lista ainda não chegou: troca assim que chegar.
            commitPending = true
        }
    }

    private func cancel() {
        isActive = false
        commitPending = false
        session += 1
        items = nil
        panel.hide()
    }

    private func focus(_ item: SwitcherItem) {
        queue.async { WindowFocuser.focus(item) }
    }

    private func wrap(_ index: Int, count: Int) -> Int {
        ((index % count) + count) % count
    }
}
