import Cocoa
import ApplicationServices

/// Um item do alternador: uma janela.
struct SwitcherItem {
    let pid: pid_t
    let appName: String
    let icon: NSImage
    /// Título da janela (pode faltar em algumas janelas).
    let windowTitle: String?
    /// Elemento de Acessibilidade da janela.
    let axWindow: AXUIElement?
    let isMinimized: Bool
    let isAppHidden: Bool
}

/// Monta a lista de itens do alternador, na ordem de uso recente.
///
/// Entram: as janelas dos apps abertos, inclusive as minimizadas.
/// Não entram: apps sem nenhuma janela (ex.: Finder sem janelas abertas)
/// e apps ocultos (⌘H).
///
/// Ordem:
/// 1. janelas que já receberam foco (registradas pelo `WindowFocusTracker`),
///    da mais recente para a mais antiga, inclusive as minimizadas;
/// 2. janelas visíveis ainda sem registro de foco, de cima para baixo na pilha;
/// 3. o resto, pela ordem em que os apps foram usados.
final class WindowLister {

    /// Dados de um app, copiados na thread principal antes de montar a lista.
    struct AppSnapshot {
        let pid: pid_t
        let name: String
        let icon: NSImage
        let isHidden: Bool
        /// Posição na ordem de uso (0 = mais recente).
        let recency: Int
    }

    /// PIDs dos apps, do usado mais recentemente para o mais antigo.
    private var appOrder: [pid_t] = []

    init() {
        if let front = NSWorkspace.shared.frontmostApplication {
            appOrder = [front.processIdentifier]
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc private func appActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let pid = app.processIdentifier
        appOrder.removeAll { $0 == pid }
        appOrder.insert(pid, at: 0)
    }

    /// Copia os dados dos apps abertos (rápido; chamar na thread principal).
    /// Só apps "normais" (com ícone no Dock), exceto o próprio Canivete.
    func snapshotApps() -> [AppSnapshot] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != ownPID && !$0.isTerminated
        }
        // Limpa PIDs de apps que já fecharam.
        let alive = Set(apps.map(\.processIdentifier))
        appOrder.removeAll { !alive.contains($0) }

        return apps.map { app in
            AppSnapshot(pid: app.processIdentifier,
                        name: app.localizedName ?? "App",
                        icon: app.icon ?? NSWorkspace.shared.icon(for: .application),
                        isHidden: app.isHidden,
                        // App ainda sem registro de uso: vai para o fim.
                        recency: appOrder.firstIndex(of: app.processIdentifier) ?? appOrder.count)
        }
    }

    /// Monta a lista ordenada. Faz chamadas de Acessibilidade (que podem
    /// demorar se um app estiver lento): chamar FORA da thread principal.
    ///
    /// - focusRanks: ordem de foco das janelas (de `WindowFocusTracker`), 0 = mais recente.
    /// - includeMinimized: se as janelas minimizadas entram na lista (Preferências).
    static func buildItems(from apps: [AppSnapshot],
                           focusRanks: [CGWindowID: Int],
                           includeMinimized: Bool) -> [SwitcherItem] {
        // Posição de cada janela visível na pilha (0 = a de cima).
        let zOrder = visibleWindowStackOrder()

        // Chave de ordenação: (grupo, posição principal, posição secundária).
        // Sem contas (multiplicações) para não haver estouro de inteiro.
        var ranked: [(group: Int, rank: Int, subRank: Int, item: SwitcherItem)] = []

        // Apps ocultos (⌘H) ficam fora da lista.
        for app in apps where !app.isHidden {
            let axApp = AXUIElementCreateApplication(app.pid)
            // Não deixa um app travado segurar o alternador.
            AXUIElementSetMessagingTimeout(axApp, 0.25)

            // App sem janelas não entra (nenhum item é criado).
            let windows = standardWindows(of: axApp)

            for (localIndex, window) in windows.enumerated() {
                let minimized = boolAttribute(window, kAXMinimizedAttribute) ?? false
                if minimized && !includeMinimized { continue }
                let title = stringAttribute(window, kAXTitleAttribute)
                let item = SwitcherItem(pid: app.pid, appName: app.name, icon: app.icon,
                                        windowTitle: (title?.isEmpty == false) ? title : nil,
                                        axWindow: window,
                                        isMinimized: minimized, isAppHidden: app.isHidden)

                let id = AXPrivate.windowID(of: window)
                if let id, let rank = focusRanks[id] {
                    // 1º: janelas que já receberam foco, da mais recente para a mais antiga.
                    ranked.append((0, rank, 0, item))
                } else if !minimized, let id, let z = zOrder[id] {
                    // 2º: janelas visíveis ainda sem registro de foco, pela pilha.
                    ranked.append((1, z, 0, item))
                } else {
                    // 3º: o resto, pela ordem de uso do app.
                    ranked.append((2, app.recency, localIndex, item))
                }
            }
        }

        return ranked
            .sorted { ($0.group, $0.rank, $0.subRank) < ($1.group, $1.rank, $1.subRank) }
            .map(\.item)
    }

    // MARK: - Auxiliares

    /// Janelas normais visíveis na tela atual, na ordem da pilha (de cima para baixo).
    /// Não precisa de Gravação de Tela: usamos só número, dono e camada.
    private static func visibleWindowStackOrder() -> [CGWindowID: Int] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [:] }
        var order: [CGWindowID: Int] = [:]
        var index = 0
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int else { continue }
            order[CGWindowID(number)] = index
            index += 1
        }
        return order
    }

    /// Janelas "de verdade" do app (descarta painéis, popovers, barras flutuantes).
    private static func standardWindows(of axApp: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return [] }
        return windows.filter { stringAttribute($0, kAXSubroleAttribute) == kAXStandardWindowSubrole }
    }

    private static func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func boolAttribute(_ element: AXUIElement, _ name: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }
}
