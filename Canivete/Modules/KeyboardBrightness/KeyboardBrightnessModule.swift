import Cocoa

/// Fase 2 — brilho do teclado com fn+F1 (diminui) e fn+F2 (aumenta).
///
/// Com fn pressionado, o macOS manda F1/F2 "puros": keyCode 122 (F1) e 120 (F2).
/// O módulo captura esses eventos, ajusta o brilho em passos de 1/16 (ou 1/32)
/// e engole o evento para ele não chegar ao app em primeiro plano.
/// O HUD aparece no alto da tela; com o mouse em cima, vira um slider.
///
/// ⚠️ Usa API privada (CoreBrightness) por meio de `KeyboardBrightnessClient`.
/// Se ela não existir neste macOS, o módulo aparece como indisponível.
///
/// Observação: o macOS não diferencia "fn+F1" de "F1" quando a opção
/// "Usar F1, F2 etc. como teclas de função padrão" está ligada. Nesse caso,
/// F1/F2 sozinhos também ajustam o brilho enquanto o módulo estiver ligado.
final class KeyboardBrightnessModule: FeatureModule {

    private enum KeyCode {
        static let f1: Int64 = 122
        static let f2: Int64 = 120
    }

    /// Tamanho de cada passo: 1/16 (igual ao do sistema) ou 1/32 (Preferências).
    private var step: Float { 1.0 / Float(Settings.brightnessSteps) }

    /// Modificadores que, se pressionados, fazem a tecla seguir normalmente
    /// (assim ⌘F1, ⌥F2 etc. continuam disponíveis para outros apps).
    private let blockingModifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    /// Fila própria para conversar com o CoreBrightness, fora do callback do
    /// event tap (que precisa responder rápido).
    private let queue = DispatchQueue(label: "com.euzebio.canivete.keyboardBrightness")

    /// Criado uma vez; `nil` se a API privada não estiver disponível.
    private let client = KeyboardBrightnessClient.make()

    override var wantsKeyboardEvents: Bool { true }
    override var isAvailable: Bool { client != nil }

    init() {
        super.init(id: "keyboardBrightness", title: "Brilho do teclado (fn+F1 / fn+F2)")
        // Ajuste pelo slider do HUD (mouse em cima do aviso).
        BrightnessHUD.shared.onUserChange = { [weak self] value in self?.set(value) }
    }

    /// Define um nível exato (vindo do slider do HUD), fora da thread principal.
    private func set(_ value: Float) {
        guard let client, isEnabled else { return }
        queue.async {
            if !client.setBrightness(value) {
                Log.modules.error("CoreBrightness: setBrightness falhou (alvo \(value, privacy: .public)).")
            }
        }
    }

    override func handle(_ event: CGEvent, type: CGEventType) -> EventDisposition {
        guard type == .keyDown || type == .keyUp else { return .passThrough }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == KeyCode.f1 || keyCode == KeyCode.f2 else { return .passThrough }
        guard event.flags.intersection(blockingModifiers).isEmpty else {
            Log.modules.debug("Brilho: F\(keyCode == KeyCode.f1 ? 1 : 2, privacy: .public) ignorada (tem ⌘/⌥/⌃/⇧).")
            return .passThrough
        }

        // keyUp também é engolido, para o app não receber um "soltar" sem "apertar".
        if type == .keyDown {
            adjust(by: keyCode == KeyCode.f2 ? step : -step)
        }
        return .consume
    }

    /// Ajusta o brilho fora do callback e mostra o HUD na thread principal.
    private func adjust(by delta: Float) {
        guard let client else { return }
        queue.async { [step] in
            // Arredonda para o passo mais próximo antes de somar,
            // para sempre cair nos níveis exatos (16 ou 32).
            let raw = client.brightness
            let current = (raw / step).rounded() * step
            let target = min(max(current + delta, 0), 1)
            let ok = client.setBrightness(target)
            let after = client.brightness
            Log.modules.debug("Brilho: \(raw, privacy: .public) → alvo \(target, privacy: .public) (ok=\(ok, privacy: .public), lido depois=\(after, privacy: .public))")
            if !ok {
                Log.modules.error("CoreBrightness: setBrightness falhou (alvo \(target, privacy: .public)).")
            }
            DispatchQueue.main.async {
                BrightnessHUD.shared.show(level: target)
            }
        }
    }
}
