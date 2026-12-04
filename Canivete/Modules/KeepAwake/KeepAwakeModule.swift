import Cocoa
import IOKit.pwr_mgt

/// Fase 3 — modo "não dormir" (estilo Amphetamine).
///
/// Enquanto ativo, segura uma "power assertion" do IOKit que impede o Mac de
/// dormir por inatividade. Opcionalmente, segura uma segunda que impede a tela
/// de apagar.
///
/// - Durações: indefinido, 30 min, 1 h, 2 h, 4 h. Ao expirar, desliga sozinho.
/// - As assertions são liberadas ao expirar, ao desligar e ao fechar o app.
///   Se o app cair, o próprio macOS as libera (elas pertencem ao processo).
/// - Ao abrir o app, o modo NÃO religa sozinho (de propósito).
/// - Fora do escopo: manter acordado com a tampa fechada.
///
/// Para conferir no Terminal:  pmset -g assertions | grep -i canivete
final class KeepAwakeModule: FeatureModule {

    /// Durações oferecidas no menu.
    enum Duration: Int, CaseIterable {
        case indefinite, minutes30, hour1, hours2, hours4

        var seconds: TimeInterval? {
            switch self {
            case .indefinite: return nil
            case .minutes30:  return 30 * 60
            case .hour1:      return 60 * 60
            case .hours2:     return 2 * 60 * 60
            case .hours4:     return 4 * 60 * 60
            }
        }

        var title: String {
            switch self {
            case .indefinite: return "Indefinidamente"
            case .minutes30:  return "30 minutos"
            case .hour1:      return "1 hora"
            case .hours2:     return "2 horas"
            case .hours4:     return "4 horas"
            }
        }
    }

    /// Assertion que impede o sistema de dormir por inatividade.
    private var systemAssertion: IOPMAssertionID?
    /// Assertion que impede a tela de apagar (opcional).
    private var displayAssertion: IOPMAssertionID?

    private var expiryTimer: Timer?
    /// Duração escolhida e, se houver limite, quando termina.
    private var currentDuration: Duration = .indefinite
    private(set) var endDate: Date?

    /// Opção "Manter a tela ligada também" (fica salva; também nas Preferências).
    private var keepDisplayOn: Bool {
        get { Settings.keepAwakeDisplayOn }
        set { Settings.keepAwakeDisplayOn = newValue }
    }

    override var activeStatusSymbol: String? { isEnabled ? "cup.and.saucer.fill" : nil }

    /// É uma ação com duração (submenu), não um liga/desliga simples.
    override var isUserToggleable: Bool { false }

    init() {
        super.init(id: "keepAwake", title: "Não dormir")
        // Se a opção da tela mudar nas Preferências com o modo ativo, aplica na hora.
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc private func defaultsChanged() {
        // A notificação pode vir de outra thread; o estado só é mexido na principal.
        DispatchQueue.main.async { [weak self] in self?.syncDisplayAssertion() }
    }

    /// Cria ou libera a assertion da tela conforme a opção atual.
    private func syncDisplayAssertion() {
        guard isEnabled else { return }
        if keepDisplayOn { createDisplayAssertion() } else { release(&displayAssertion) }
    }

    /// Não religa ao abrir o app: deixar o Mac sem dormir sem o usuário pedir
    /// seria uma surpresa ruim.
    override func restoreSavedState() {}

    // MARK: - Ligar / desligar

    /// Liga (ou troca a duração, se já estiver ligado).
    func activate(for duration: Duration) {
        currentDuration = duration
        if isEnabled {
            scheduleExpiry()
            notifyStateChanged()
        } else {
            setEnabled(true)
        }
    }

    /// Atalho do clique direito no ícone da barra:
    /// - desligado → liga sem limite de tempo e com a tela ligada;
    /// - ligado (de qualquer jeito) → desliga o modo e a opção da tela.
    func toggleQuickMode() {
        if isEnabled {
            keepDisplayOn = false
            setEnabled(false)
            Log.modules.info("Não dormir: desligado pelo clique direito.")
        } else {
            keepDisplayOn = true          // antes de ligar, para criar as duas assertions
            activate(for: .indefinite)
            Log.modules.info("Não dormir: ligado pelo clique direito (sem limite, tela ligada).")
        }
    }

    override func didEnable() {
        systemAssertion = createAssertion(type: kIOPMAssertionTypePreventUserIdleSystemSleep,
                                          reason: "Canivete: impedir o Mac de dormir")   // sem acentos: o pmset não os exibe bem
        if keepDisplayOn { createDisplayAssertion() }
        scheduleExpiry()
    }

    override func didDisable() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        endDate = nil
        release(&systemAssertion)
        release(&displayAssertion)
    }

    // MARK: - Timer

    private func scheduleExpiry() {
        expiryTimer?.invalidate()
        expiryTimer = nil
        guard let seconds = currentDuration.seconds else {
            endDate = nil
            Log.modules.info("Não dormir: sem limite de tempo.")
            return
        }
        let end = Date().addingTimeInterval(seconds)
        endDate = end
        // Timer baseado em data: se o Mac dormir mesmo assim (ex.: tampa fechada),
        // ele dispara assim que acordar, caso o prazo já tenha passado.
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
            Log.modules.info("Não dormir: tempo esgotado.")
            self?.setEnabled(false)
        }
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
        Log.modules.info("Não dormir: ativo por \(self.currentDuration.title, privacy: .public).")
    }

    // MARK: - Assertions (IOKit)

    private func createAssertion(type: String, reason: String) -> IOPMAssertionID? {
        var id = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(type as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 reason as CFString,
                                                 &id)
        guard result == kIOReturnSuccess else {
            Log.modules.error("Não dormir: falha ao criar assertion \(type, privacy: .public) (código \(result, privacy: .public)).")
            return nil
        }
        Log.modules.debug("Não dormir: assertion \(type, privacy: .public) criada (id \(id, privacy: .public)).")
        return id
    }

    private func createDisplayAssertion() {
        guard displayAssertion == nil else { return }
        displayAssertion = createAssertion(type: kIOPMAssertionTypePreventUserIdleDisplaySleep,
                                           reason: "Canivete: manter a tela ligada")
    }

    private func release(_ assertion: inout IOPMAssertionID?) {
        guard let id = assertion else { return }
        IOPMAssertionRelease(id)
        Log.modules.debug("Não dormir: assertion \(id, privacy: .public) liberada.")
        assertion = nil
    }

    // MARK: - Menu

    override func makeMenuItem() -> NSMenuItem? {
        let item = NSMenuItem(title: isEnabled ? "Não dormir (ativo)" : "Não dormir", action: nil, keyEquivalent: "")
        item.state = isEnabled ? .on : .off
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        if isEnabled {
            let status = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
            status.isEnabled = false
            submenu.addItem(status)

            let off = NSMenuItem(title: "Desligar", action: #selector(turnOff), keyEquivalent: "")
            off.target = self
            submenu.addItem(off)
            submenu.addItem(.separator())
        }

        for duration in Duration.allCases {
            let d = NSMenuItem(title: duration.title, action: #selector(chooseDuration(_:)), keyEquivalent: "")
            d.target = self
            d.tag = duration.rawValue
            d.state = (isEnabled && duration == currentDuration) ? .on : .off
            submenu.addItem(d)
        }

        submenu.addItem(.separator())
        let hint = NSMenuItem(title: "Dica: clique direito no ícone liga/desliga sem limite e com a tela ligada",
                              action: nil, keyEquivalent: "")
        hint.isEnabled = false
        submenu.addItem(hint)
        let display = NSMenuItem(title: "Manter a tela ligada também", action: #selector(toggleDisplay), keyEquivalent: "")
        display.target = self
        display.state = keepDisplayOn ? .on : .off
        submenu.addItem(display)

        item.submenu = submenu
        return item
    }

    /// Ex.: "Ativo até 23:45 (faltam 1 h 12 min)" ou "Ativo sem limite de tempo".
    private func statusText() -> String {
        guard let endDate else { return "Ativo sem limite de tempo" }
        let time = DateFormatter.localizedString(from: endDate, dateStyle: .none, timeStyle: .short)
        let remaining = max(0, endDate.timeIntervalSinceNow)
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = remaining >= 3600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .abbreviated
        let left = formatter.string(from: max(remaining, 60)) ?? ""
        return "Ativo até \(time) (faltam \(left))"
    }

    @objc private func chooseDuration(_ sender: NSMenuItem) {
        guard let duration = Duration(rawValue: sender.tag) else { return }
        activate(for: duration)
    }

    @objc private func turnOff() {
        setEnabled(false)
    }

    @objc private func toggleDisplay() {
        keepDisplayOn.toggle()
        Log.modules.info("Não dormir: manter a tela ligada = \(self.keepDisplayOn, privacy: .public)")
        // Aplica na hora se o modo já estiver ativo.
        syncDisplayAssertion()
    }
}
