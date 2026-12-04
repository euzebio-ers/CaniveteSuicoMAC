import Cocoa

/// Janela que cobre um monitor inteiro durante o modo limpeza.
///
/// - Sem borda, fundo preto semitransparente (escurecimento leve).
/// - Nível `.screenSaver`: fica por cima de tudo, inclusive barra de menus e Dock.
/// - Absorve os cliques e a rolagem fora do cadeado (não chegam aos apps).
/// - Não vira janela ativa: o teclado já está bloqueado pelo event tap.
final class CleaningOverlayWindow: NSWindow {

    init(screen: NSScreen, onUnlock: @escaping () -> Void) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)

        level = .screenSaver
        isOpaque = false
        // Fundo não pode ser 100% transparente: em janelas sem borda,
        // cliques em pixels totalmente transparentes atravessam a janela.
        // Intensidade ajustável nas Preferências (0,2 a 0,8).
        backgroundColor = NSColor.black.withAlphaComponent(Settings.cleaningDimOpacity)
        hasShadow = false
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Aparece em todos os Spaces e por cima de apps em tela cheia.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let size = screen.frame.size
        let content = ClickAbsorbingView(frame: NSRect(origin: .zero, size: size))
        contentView = content

        // Cadeado no centro.
        let lockSize: CGFloat = 140
        let lock = LockButtonView(frame: NSRect(x: (size.width - lockSize) / 2,
                                                y: (size.height - lockSize) / 2,
                                                width: lockSize, height: lockSize))
        lock.onUnlock = onUnlock
        content.addSubview(lock)

        // Textos abaixo do cadeado.
        let title = makeLabel("Teclado bloqueado para limpeza", size: 22, weight: .semibold, alpha: 1)
        let hint = makeLabel("Clique e segure o cadeado por \(Self.describeSeconds(Settings.cleaningHoldDuration)) para desbloquear",
                             size: 15, weight: .regular, alpha: 0.8)
        for (label, offset) in [(title, 40.0), (hint, 72.0)] {
            label.sizeToFit()
            label.setFrameOrigin(NSPoint(x: (size.width - label.frame.width) / 2,
                                         y: lock.frame.minY - CGFloat(offset)))
            content.addSubview(label)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Ex.: 1 → "1 segundo", 1.5 → "1,5 segundo", 2 → "2 segundos".
    private static func describeSeconds(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.maximumFractionDigits = 2
        let number = formatter.string(from: NSNumber(value: value)) ?? "\(value)"
        return value >= 2 ? "\(number) segundos" : "\(number) segundo"
    }

    private func makeLabel(_ text: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = NSColor.white.withAlphaComponent(alpha)
        label.alignment = .center
        return label
    }
}

/// Fundo da janela: engole cliques e rolagem para que nada chegue aos apps abaixo.
private final class ClickAbsorbingView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func rightMouseDown(with event: NSEvent) {}
    override func otherMouseDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}
