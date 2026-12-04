import Cocoa

/// Botão circular com cadeado do modo limpeza.
///
/// Para desbloquear é preciso CLICAR E SEGURAR por `holdDuration`
/// (1 s por padrão, ajustável nas Preferências).
/// Um anel em volta vai se completando; soltar antes, ou arrastar para fora
/// do círculo, cancela. Isso evita desbloqueio acidental quando o pano
/// encosta no trackpad (um toque rápido não basta).
final class LockButtonView: NSView {

    /// Chamado quando o anel completa.
    var onUnlock: (() -> Void)?

    /// Tempo de segurar (Preferências → Modo limpeza; padrão 1 s).
    private let holdDuration: TimeInterval = Settings.cleaningHoldDuration
    private let lineWidth: CGFloat = 6

    private let trackLayer = CAShapeLayer()   // anel de fundo (apagado)
    private let ringLayer = CAShapeLayer()    // anel de progresso
    private let iconView = NSImageView()

    private var pressStart: Date?
    private var timer: Timer?
    private var finished = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) não é usado")
    }

    /// Recebe o clique mesmo com a janela não sendo a ativa.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = bounds.width / 2
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor

        // Caminho do anel: começa no topo e anda no sentido horário.
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = bounds.width / 2 - lineWidth
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius,
                    startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi, clockwise: true)

        for shape in [trackLayer, ringLayer] {
            shape.path = path
            shape.fillColor = nil
            shape.lineWidth = lineWidth
            shape.lineCap = .round
            layer?.addSublayer(shape)
        }
        trackLayer.strokeColor = NSColor.white.withAlphaComponent(0.25).cgColor
        ringLayer.strokeColor = NSColor.white.cgColor
        ringLayer.strokeEnd = 0

        iconView.frame = bounds.insetBy(dx: bounds.width * 0.28, dy: bounds.height * 0.28)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.contentTintColor = .white
        iconView.symbolConfiguration = .init(pointSize: 44, weight: .semibold)
        setIcon("lock.fill")
        addSubview(iconView)
    }

    private func setIcon(_ name: String) {
        iconView.image = NSImage(systemSymbolName: name, accessibilityDescription: "Cadeado")
    }

    private func setProgress(_ value: CGFloat, animated: Bool) {
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.2)
        } else {
            CATransaction.setDisableActions(true)
        }
        ringLayer.strokeEnd = value
        CATransaction.commit()
    }

    private func isInsideCircle(_ point: NSPoint) -> Bool {
        hypot(point.x - bounds.midX, point.y - bounds.midY) <= bounds.width / 2
    }

    // MARK: - Mouse / trackpad

    override func mouseDown(with event: NSEvent) {
        guard !finished else { return }
        pressStart = Date()
        timer?.invalidate()
        // Modo .common: o timer continua rodando enquanto o botão está pressionado.
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !isInsideCircle(point) { cancel() }
    }

    override func mouseUp(with event: NSEvent) {
        if !finished { cancel() }
    }

    private func tick() {
        guard let start = pressStart else { return }
        let progress = min(1, Date().timeIntervalSince(start) / holdDuration)
        setProgress(progress, animated: false)
        if progress >= 1 { complete() }
    }

    private func cancel() {
        timer?.invalidate()
        timer = nil
        pressStart = nil
        setProgress(0, animated: true)
    }

    private func complete() {
        finished = true
        timer?.invalidate()
        timer = nil
        setIcon("lock.open.fill")
        // Pequena pausa para o usuário ver o cadeado abrindo.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.onUnlock?()
        }
    }
}
