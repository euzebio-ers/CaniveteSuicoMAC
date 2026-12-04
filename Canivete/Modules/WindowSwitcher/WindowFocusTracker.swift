import Cocoa
import ApplicationServices

/// Lembra a ordem em que as janelas receberam foco (a mais recente primeiro).
///
/// Como funciona:
/// - ao trocar de app, registra a janela em foco do app ativado;
/// - dentro de cada app, um `AXObserver` avisa quando a janela em foco ou a
///   principal muda (ex.: ⌘` ou clique noutra janela do mesmo app).
///
/// Assim, janelas minimizadas e trocas dentro do mesmo app entram na ordem certa.
/// Ao iniciar, a ordem começa pela pilha de janelas visíveis.
///
/// Limitação: janelas de outros Spaces não aparecem para a API pública de
/// Acessibilidade, então ficam fora do alternador.
///
/// Tudo roda na thread principal; as chamadas de Acessibilidade têm timeout
/// curto para um app travado não segurar o Canivete.
final class WindowFocusTracker {

    /// IDs de janela, do foco mais recente para o mais antigo.
    private(set) var order: [CGWindowID] = []
    private let maxEntries = 500

    private var observers: [pid_t: AXObserver] = [:]
    /// Última tentativa sem sucesso por app (para não insistir toda hora).
    private var failedAttempts: [pid_t: Date] = [:]

    init() {
        seedFromVisibleWindows()

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appActivated(_:)),
                           name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appLaunched(_:)),
                           name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appTerminated(_:)),
                           name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        refreshObservers()
    }

    /// Posição de cada janela na ordem de uso (0 = mais recente).
    func rankByWindowID() -> [CGWindowID: Int] {
        var ranks: [CGWindowID: Int] = [:]
        for (index, id) in order.enumerated() where ranks[id] == nil {
            ranks[id] = index
        }
        return ranks
    }

    /// Garante um observador para cada app aberto (barato quando já existem).
    /// Útil também depois que a permissão de Acessibilidade é concedida.
    func refreshObservers() {
        guard AXIsProcessTrusted() else { return }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && app.processIdentifier != ownPID {
            observe(app.processIdentifier)
        }
    }

    // MARK: - Registro de foco

    fileprivate func recordFocus(of window: AXUIElement) {
        guard let id = AXPrivate.windowID(of: window) else { return }
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
        if order.count > maxEntries { order.removeLast(order.count - maxEntries) }
    }

    private func recordFocusedWindow(of pid: pid_t) {
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return }
        recordFocus(of: value as! AXUIElement)
    }

    /// Começa a ordem pela pilha atual de janelas visíveis (de cima para baixo).
    private func seedFromVisibleWindows() {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return }
        order = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let number = info[kCGWindowNumber as String] as? Int else { return nil }
            return CGWindowID(number)
        }
    }

    // MARK: - Observadores por app

    private func observe(_ pid: pid_t) {
        guard observers[pid] == nil else { return }
        if let failed = failedAttempts[pid], Date().timeIntervalSince(failed) < 30 { return }

        var created: AXObserver?
        guard AXObserverCreate(pid, focusCallback, &created) == .success, let observer = created else {
            failedAttempts[pid] = Date()
            return
        }
        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let focused = AXObserverAddNotification(observer, axApp, kAXFocusedWindowChangedNotification as CFString, refcon)
        let main = AXObserverAddNotification(observer, axApp, kAXMainWindowChangedNotification as CFString, refcon)
        guard focused == .success || main == .success else {
            // Alguns apps ainda estão abrindo ou não aceitam observadores.
            failedAttempts[pid] = Date()
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        failedAttempts[pid] = nil
    }

    private func stopObserving(_ pid: pid_t) {
        if let observer = observers.removeValue(forKey: pid) {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        failedAttempts[pid] = nil
    }

    // MARK: - Notificações do sistema

    @objc private func appActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        observe(app.processIdentifier)
        recordFocusedWindow(of: app.processIdentifier)
    }

    @objc private func appLaunched(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.activationPolicy == .regular else { return }
        // Dá um tempo para o app terminar de abrir antes de observar.
        let pid = app.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.observe(pid) }
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        stopObserving(app.processIdentifier)
    }
}

/// Callback em C do `AXObserver`: a janela em foco (ou principal) mudou.
private func focusCallback(_ observer: AXObserver, _ element: AXUIElement,
                           _ notification: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let tracker = Unmanaged<WindowFocusTracker>.fromOpaque(refcon).takeUnretainedValue()
    tracker.recordFocus(of: element)
}
