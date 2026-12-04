import Cocoa

/// Aviso visual (HUD) do brilho do teclado, no mesmo estilo do HUD de brilho
/// da tela do macOS 26:
/// - pílula escura de vidro, centralizada no alto da tela, logo abaixo do notch
///   (barra de menus);
/// - nível em "tracinhos" (um por passo: 16 ou 32);
/// - ao passar o mouse por cima, vira um slider contínuo com botão, e dá para
///   clicar ou arrastar para ajustar o brilho;
/// - some sozinho depois de um instante sem uso (e não some com o mouse em cima).
final class BrightnessHUD: NSObject {

    static let shared = BrightnessHUD()

    /// Chamado quando o usuário ajusta o brilho pelo slider do HUD (0.0 a 1.0).
    var onUserChange: ((Float) -> Void)?

    private enum Metric {
        static let width: CGFloat = 307
        static let height: CGFloat = 64
        static let iconCenterX: CGFloat = 36
        static let barX: CGFloat = 62
        static let barRightPadding: CGFloat = 31
        static let gapBelowMenuBar: CGFloat = 10
        static let hideDelay: TimeInterval = 1.5
    }

    private let panel: HUDPanel
    private let icon = NSImageView()
    private let bar: BrightnessBarView
    private var hideWorkItem: DispatchWorkItem?
    private var isHovering = false
    /// Confere a posição do mouse enquanto o HUD está visível. Mais confiável
    /// que eventos de entrar/sair num painel que não vira janela ativa.
    private var hoverTimer: Timer?

    private override init() {
        let size = NSSize(width: Metric.width, height: Metric.height)
        panel = HUDPanel(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: true)
        bar = BrightnessBarView(frame: NSRect(x: Metric.barX, y: 0,
                                              width: Metric.width - Metric.barX - Metric.barRightPadding,
                                              height: Metric.height))
        super.init()

        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)     // sempre escuro, como o do sistema
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false

        // Conteúdo (ícone + barra) sobre o fundo de vidro.
        let content = NSView(frame: NSRect(origin: .zero, size: size))

        icon.frame = NSRect(x: Metric.iconCenterX - 16, y: (Metric.height - 32) / 2, width: 32, height: 32)
        icon.contentTintColor = .white
        icon.symbolConfiguration = .init(pointSize: 22, weight: .medium)
        content.addSubview(icon)

        bar.onChange = { [weak self] value in
            self?.updateIcon(level: value)
            self?.onUserChange?(value)
        }
        content.addSubview(bar)

        let radius = Metric.height / 2
        if #available(macOS 26.0, *) {
            // "Liquid Glass" escurecido, igual ao HUD do sistema.
            let glass = NSGlassEffectView(frame: content.frame)
            glass.cornerRadius = radius
            glass.tintColor = NSColor.black.withAlphaComponent(0.45)
            glass.contentView = content
            panel.contentView = glass
        } else {
            let effect = NSVisualEffectView(frame: content.frame)
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.cornerRadius = radius
            effect.layer?.masksToBounds = true
            effect.addSubview(content)
            panel.contentView = effect
        }
    }

    /// Mostra o HUD com o nível dado (0.0 a 1.0). Chame na thread principal.
    func show(level: Float) {
        bar.steps = Settings.brightnessSteps
        bar.level = level
        updateIcon(level: level)

        if !panel.isVisible || panel.alphaValue < 1 {
            position()
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        startHoverTracking()
        scheduleHide()
    }

    // MARK: - Posição

    /// Centralizado no alto da tela embutida do Mac (a do teclado), logo abaixo
    /// da barra de menus, ou seja, abaixo do notch. Com a tampa fechada, usa a tela ativa.
    private func position() {
        guard let screen = Self.builtInScreen() ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let frame = screen.frame
        // Altura da barra de menus; se ela estiver escondida (tela cheia),
        // usa a área do notch ou uma altura padrão.
        let menuBar = max(frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top, 24)
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2,
                                     y: frame.maxY - menuBar - Metric.gapBelowMenuBar - size.height))
    }

    private static func builtInScreen() -> NSScreen? {
        NSScreen.screens.first { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            return CGDisplayIsBuiltin(CGDirectDisplayID(number.uint32Value)) != 0
        }
    }

    // MARK: - Mouse em cima: vira slider

    private func startHoverTracking() {
        guard hoverTimer == nil else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self else { return }
            let inside = NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false)
            if inside != self.isHovering { self.hoverChanged(inside) }
        }
        RunLoop.main.add(timer, forMode: .common)   // .common: segue rodando durante o arraste
        hoverTimer = timer
    }

    private func stopHoverTracking() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        isHovering = false
    }

    private func hoverChanged(_ inside: Bool) {
        isHovering = inside
        bar.isSliderMode = inside
        if inside {
            hideWorkItem?.cancel()
            panel.alphaValue = 1
        } else {
            scheduleHide()
        }
    }

    private func updateIcon(level: Float) {
        let symbol = level <= 0.001 ? "light.min" : "light.max"
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Brilho do teclado")
    }

    // MARK: - Sumir

    private func scheduleHide() {
        hideWorkItem?.cancel()
        guard !isHovering else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isHovering else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.3
                self.panel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self, !self.isHovering, self.panel.alphaValue == 0 else { return }
                self.panel.orderOut(nil)
                self.stopHoverTracking()
                self.bar.isSliderMode = false
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Metric.hideDelay, execute: work)
    }
}

// MARK: - Janela

/// Painel que recebe cliques sem roubar o foco do app em uso.
private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Barra

/// A barra do nível: "tracinhos" normalmente; slider com botão com o mouse em cima.
private final class BrightnessBarView: NSView {

    var steps = 16 { didSet { needsDisplay = true } }
    var level: Float = 0 { didSet { needsDisplay = true } }
    var isSliderMode = false { didSet { if oldValue != isSliderMode { needsDisplay = true } } }

    /// Chamado ao clicar ou arrastar no modo slider.
    var onChange: ((Float) -> Void)?

    private let lineHeight: CGFloat = 4
    private let dashGap: CGFloat = 2
    private let knobSize = NSSize(width: 20, height: 14)

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let midY = bounds.midY
        let dim = NSColor.white.withAlphaComponent(0.25)
        let lit = NSColor.white

        if isSliderMode {
            // Trilho inteiro apagado + parte acesa até o nível + botão.
            let track = NSRect(x: 0, y: midY - lineHeight / 2, width: bounds.width, height: lineHeight)
            dim.setFill()
            NSBezierPath(roundedRect: track, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()

            let knobX = min(max(CGFloat(level) * bounds.width, knobSize.width / 2), bounds.width - knobSize.width / 2)
            var filled = track
            filled.size.width = knobX
            lit.setFill()
            NSBezierPath(roundedRect: filled, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()

            let knob = NSRect(x: knobX - knobSize.width / 2, y: midY - knobSize.height / 2,
                              width: knobSize.width, height: knobSize.height)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
            shadow.shadowBlurRadius = 3
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.set()
            lit.setFill()
            NSBezierPath(roundedRect: knob, xRadius: knobSize.height / 2, yRadius: knobSize.height / 2).fill()
            NSGraphicsContext.restoreGraphicsState()
        } else {
            // Um tracinho por passo.
            let count = max(steps, 1)
            let width = (bounds.width - dashGap * CGFloat(count - 1)) / CGFloat(count)
            let filled = Int((level * Float(count)).rounded())
            for i in 0..<count {
                let rect = NSRect(x: CGFloat(i) * (width + dashGap), y: midY - lineHeight / 2,
                                  width: width, height: lineHeight)
                (i < filled ? lit : dim).setFill()
                NSBezierPath(roundedRect: rect, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()
            }
        }
    }

    // MARK: Mouse (só no modo slider)

    override func mouseDown(with event: NSEvent) { track(event) }
    override func mouseDragged(with event: NSEvent) { track(event) }

    private func track(_ event: NSEvent) {
        guard isSliderMode else { return }
        let x = convert(event.locationInWindow, from: nil).x
        level = Float(min(max(x / bounds.width, 0), 1))
        onChange?(level)
    }
}
