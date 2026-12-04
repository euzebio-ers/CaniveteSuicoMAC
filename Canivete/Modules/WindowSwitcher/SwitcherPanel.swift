import Cocoa

/// Painel do alternador, com as medidas do ⌘Tab nativo do macOS
/// (tiradas de capturas de tela do nativo, para ícone de 104 pt):
///
/// - ícones com 104 pt VISÍVEIS e 30 pt de espaço entre eles;
/// - 35 pt da borda do painel até os ícones (laterais e topo);
/// - destaque do selecionado: 8 pt além do ícone, cinza com contorno sutil;
/// - nome do app só sob o selecionado, ~16 pt abaixo do ícone;
/// - cantos do painel bem arredondados (48 pt).
///
/// Os ícones de app do macOS têm uma margem transparente de ~10% em cada lado
/// (a forma visível ocupa ~80,5% da imagem). Para a parte visível ter 104 pt,
/// a imagem é desenhada maior que o "espaço" do ícone.
///
/// Todas as medidas escalam junto: com muitos itens, os ícones encolhem
/// (até 64 pt) e, se ainda não couber, quebram em mais de uma linha.
final class SwitcherPanel: NSPanel {

    /// Mouse passou sobre o item `index`.
    var onHover: ((Int) -> Void)?
    /// Clique no item `index`.
    var onClick: ((Int) -> Void)?

    // Medidas do nativo para ícone de 104 pt (escaladas por `k`).
    private enum Metric {
        static let icon: CGFloat = 104          // parte visível do ícone
        static let minIcon: CGFloat = 64
        static let gap: CGFloat = 30            // entre ícones (parte visível)
        static let sidePadding: CGFloat = 35    // borda do painel → ícone
        static let topPadding: CGFloat = 35
        static let labelBand: CGFloat = 36      // abaixo da fileira (onde fica o nome)
        static let labelOffset: CGFloat = 16    // ícone → topo do nome
        static let highlightInset: CGFloat = 8
        static let panelRadius: CGFloat = 48
        static let fontSize: CGFloat = 13.5
        /// Fração da imagem do ícone ocupada pela forma visível.
        static let iconVisibleFraction: CGFloat = 0.805
    }

    private let container = FlippedView()
    private let background: NSView
    private let nameLabel = NSTextField(labelWithString: "")
    private var itemViews: [SwitcherItemView] = []
    private var items: [SwitcherItem] = []
    private var scale: CGFloat = 1

    init() {
        // Fundo: "Liquid Glass" no macOS 26+, material translúcido de HUD antes disso.
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.contentView = container
            background = glass
        } else {
            let effect = NSVisualEffectView()
            effect.material = .hudWindow
            effect.blendingMode = .behindWindow
            effect.state = .active
            effect.wantsLayer = true
            effect.layer?.masksToBounds = true
            effect.addSubview(container)
            background = effect
        }

        super.init(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        contentView = background
        container.autoresizingMask = [.width, .height]

        nameLabel.textColor = .labelColor
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.maximumNumberOfLines = 1
        container.addSubview(nameLabel)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: - Mostrar / esconder

    func show(items: [SwitcherItem], selected: Int) {
        self.items = items
        itemViews.forEach { $0.removeFromSuperview() }
        itemViews.removeAll()
        guard !items.isEmpty else { return }

        // Tela onde está o mouse.
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        let visible = screen.visibleFrame
        let maxWidth = visible.width * 0.92

        // Encolhe o ícone (e todas as medidas junto) até caber numa linha.
        let count = items.count
        func rowWidth(_ n: Int, _ size: CGFloat) -> CGFloat {
            let k = size / Metric.icon
            return 2 * Metric.sidePadding * k + CGFloat(n) * size + CGFloat(max(0, n - 1)) * Metric.gap * k
        }
        var icon = Metric.icon
        while icon > Metric.minIcon && rowWidth(count, icon) > maxWidth { icon -= 2 }
        let k = icon / Metric.icon
        scale = k

        let gap = Metric.gap * k
        let side = Metric.sidePadding * k
        let top = Metric.topPadding * k
        let band = Metric.labelBand * k

        var columns = count
        while columns > 1 && rowWidth(columns, icon) > maxWidth { columns -= 1 }
        let rows = (count + columns - 1) / columns

        let width = rowWidth(columns, icon)
        let height = top + CGFloat(rows) * (icon + band)

        setFrame(NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2,
                        width: width, height: height), display: false)
        container.frame = NSRect(x: 0, y: 0, width: width, height: height)
        applyCornerRadius(Metric.panelRadius * k)
        nameLabel.font = .systemFont(ofSize: max(11, Metric.fontSize * k), weight: .semibold)

        // A view de cada item cobre a imagem inteira do ícone (maior que a parte visível).
        let imageSize = icon / Metric.iconVisibleFraction
        let imageMargin = (imageSize - icon) / 2

        for index in 0..<count {
            let row = index / columns
            let column = index % columns
            // A última linha, se incompleta, fica centralizada.
            let inThisRow = row == rows - 1 ? count - row * columns : columns
            let rowOffset = CGFloat(columns - inThisRow) * (icon + gap) / 2
            let iconX = side + rowOffset + CGFloat(column) * (icon + gap)
            let iconY = top + CGFloat(row) * (icon + band)

            let frame = NSRect(x: iconX - imageMargin, y: iconY - imageMargin,
                               width: imageSize, height: imageSize)
            let view = SwitcherItemView(frame: frame, index: index, icon: items[index].icon,
                                        visibleIconSize: icon,
                                        highlightInset: Metric.highlightInset * k)
            view.onHover = { [weak self] in self?.onHover?($0) }
            view.onClick = { [weak self] in self?.onClick?($0) }
            container.addSubview(view)
            itemViews.append(view)
        }

        select(selected)
        orderFrontRegardless()
    }

    func hide() {
        orderOut(nil)
        itemViews.forEach { $0.removeFromSuperview() }
        itemViews.removeAll()
        items.removeAll()
    }

    private func applyCornerRadius(_ radius: CGFloat) {
        if #available(macOS 26.0, *), let glass = background as? NSGlassEffectView {
            glass.cornerRadius = radius
        } else {
            background.layer?.cornerRadius = radius
        }
    }

    // MARK: - Seleção

    func select(_ index: Int) {
        guard items.indices.contains(index), itemViews.indices.contains(index) else { return }
        for view in itemViews { view.isSelected = (view.index == index) }

        nameLabel.stringValue = items[index].appName

        // Nome centralizado sob o ícone selecionado, sem sair do painel.
        let iconRect = itemViews[index].visibleIconFrameInSuperview
        let margin = Metric.sidePadding * scale * 0.5
        let maxLabelWidth = container.bounds.width - margin * 2

        nameLabel.sizeToFit()
        let labelWidth = min(nameLabel.frame.width, maxLabelWidth)
        var x = iconRect.midX - labelWidth / 2
        x = max(margin, min(x, container.bounds.width - margin - labelWidth))
        // Coordenadas viradas: y cresce para baixo.
        nameLabel.frame = NSRect(x: x, y: iconRect.maxY + Metric.labelOffset * scale,
                                 width: labelWidth, height: nameLabel.frame.height)
    }
}

/// View com y crescendo para baixo (facilita posicionar de cima para baixo).
private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Um ícone no painel. Quando selecionado, aparece atrás dele o destaque
/// cinza arredondado com contorno sutil, como no nativo.
private final class SwitcherItemView: NSView {

    let index: Int
    var onHover: ((Int) -> Void)?
    var onClick: ((Int) -> Void)?

    private let imageView = NSImageView()
    private let highlight = CALayer()
    private let visibleIconSize: CGFloat

    var isSelected = false {
        didSet { updateHighlight() }
    }

    /// Retângulo da parte visível do ícone, nas coordenadas do painel.
    var visibleIconFrameInSuperview: NSRect {
        let margin = (bounds.width - visibleIconSize) / 2
        return frame.insetBy(dx: margin, dy: margin)
    }

    init(frame: NSRect, index: Int, icon: NSImage, visibleIconSize: CGFloat, highlightInset: CGFloat) {
        self.index = index
        self.visibleIconSize = visibleIconSize
        super.init(frame: frame)
        wantsLayer = true

        // Destaque: um pouco maior que a parte visível do ícone, atrás da imagem.
        let highlightSize = visibleIconSize + 2 * highlightInset
        highlight.frame = CGRect(x: (frame.width - highlightSize) / 2,
                                 y: (frame.height - highlightSize) / 2,
                                 width: highlightSize, height: highlightSize)
        highlight.cornerRadius = highlightSize * 0.22
        highlight.cornerCurve = .continuous
        highlight.borderWidth = 1
        layer?.addSublayer(highlight)

        imageView.frame = bounds
        imageView.image = icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(imageView)
        updateHighlight()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) não é usado")
    }

    private func updateHighlight() {
        // Resolve as cores no visual atual (claro/escuro) antes de passar para a camada.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            highlight.backgroundColor = isSelected
                ? NSColor.labelColor.withAlphaComponent(0.15).cgColor
                : NSColor.clear.cgColor
            highlight.borderColor = isSelected
                ? NSColor.labelColor.withAlphaComponent(0.14).cgColor
                : NSColor.clear.cgColor
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        // Só "mouseMoved": o item sob um cursor parado não é selecionado
        // ao abrir o painel (igual ao nativo).
        addTrackingArea(NSTrackingArea(rect: bounds,
                                       options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseMoved(with event: NSEvent) {
        onHover?(index)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?(index)
    }
}
