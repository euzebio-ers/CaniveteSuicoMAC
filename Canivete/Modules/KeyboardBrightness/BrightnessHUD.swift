import Cocoa

/// Pequeno aviso visual (HUD) com o nível do brilho do teclado, no estilo
/// do aviso de volume/brilho do sistema: aparece na parte de baixo da tela
/// ativa e some sozinho depois de um instante.
final class BrightnessHUD {

    static let shared = BrightnessHUD()

    private let steps = 16
    private let panel: NSPanel
    private let icon = NSImageView()
    private var segments: [NSView] = []
    private var hideWorkItem: DispatchWorkItem?

    private init() {
        let size = NSSize(width: 240, height: 64)
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true                 // não atrapalha cliques
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false

        // Fundo com o material translúcido de HUD do sistema.
        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true
        panel.contentView = background

        icon.frame = NSRect(x: 16, y: 18, width: 28, height: 28)
        icon.contentTintColor = .labelColor
        icon.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        background.addSubview(icon)

        // Barra com 16 segmentos (um por passo de 1/16).
        let barX: CGFloat = 56, barWidth: CGFloat = 168, gap: CGFloat = 2
        let segWidth = (barWidth - gap * CGFloat(steps - 1)) / CGFloat(steps)
        for i in 0..<steps {
            let seg = NSView(frame: NSRect(x: barX + CGFloat(i) * (segWidth + gap), y: 28,
                                           width: segWidth, height: 8))
            seg.wantsLayer = true
            seg.layer?.cornerRadius = 2
            background.addSubview(seg)
            segments.append(seg)
        }
    }

    /// Mostra o HUD com o nível dado (0.0 a 1.0). Chame na thread principal.
    func show(level: Float) {
        let filled = Int((level * Float(steps)).rounded())
        for (i, seg) in segments.enumerated() {
            seg.layer?.backgroundColor = (i < filled
                ? NSColor.labelColor
                : NSColor.labelColor.withAlphaComponent(0.2)).cgColor
        }
        let symbol = filled == 0 ? "light.min" : "light.max"
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Brilho do teclado")

        // Centraliza na parte de baixo da tela onde está o mouse.
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + 120))
        }

        panel.alphaValue = 1
        panel.orderFrontRegardless()

        // Esconde depois de 1,2 s sem novas mudanças.
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.3
                self?.panel.animator().alphaValue = 0
            }, completionHandler: {
                self?.panel.orderOut(nil)
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }
}
