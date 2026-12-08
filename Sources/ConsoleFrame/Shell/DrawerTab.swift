import AppKit

/// Actions sur l'onglet du haut de l'écran.
@MainActor
protocol DrawerTabDelegate: AnyObject {
    /// Clic sur l'onglet : ouvrir ou refermer la console (ou lancer le jeu s'il n'est pas ouvert).
    func drawerTabClicked()
    /// Glisser horizontal de l'onglet : décalage total depuis le clic.
    func drawerTabDragged(by offsetX: CGFloat, final: Bool)
}

/// Petit onglet accroché sous la barre des menus, avec l'icône de PokeMMO (celle de l'app installée sur le Mac,
/// comme dans le Dock). Il grossit au survol ; un clic ouvre ou referme la console.
@MainActor
final class DrawerTab {
    static let restSize = CGSize(width: 46, height: 26)
    static let hoverSize = CGSize(width: 64, height: 34)

    weak var delegate: DrawerTabDelegate? {
        didSet { view.delegate = delegate }
    }

    private let panel: DrawerTabPanel
    private let view: DrawerTabView
    private(set) var centerX: CGFloat = 0
    private(set) var top: CGFloat = 0

    init() {
        panel = DrawerTabPanel(contentRect: NSRect(origin: .zero, size: Self.restSize))
        view = DrawerTabView(frame: NSRect(origin: .zero, size: Self.restSize))
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        view.onHoverChange = { [weak self] in self?.applyFrame(animated: true) }
    }

    var frame: CGRect { panel.frame }
    var isVisible: Bool { panel.isVisible }

    /// Icône affichée (celle de PokeMMO, sinon une manette).
    var icon: NSImage? {
        get { view.icon }
        set { view.icon = newValue }
    }

    /// Le jeu est ouvert (sinon l'icône est grisée et un clic lance PokeMMO).
    var isAvailable: Bool {
        get { view.isAvailable }
        set { view.isAvailable = newValue }
    }

    /// La console est ouverte.
    var isOpen: Bool {
        get { view.isOpen }
        set { view.isOpen = newValue }
    }

    /// Place l'onglet : centré sur `centerX`, accroché sous `top` (bas de la barre des menus).
    func place(centerX: CGFloat, top: CGFloat) {
        guard abs(centerX - self.centerX) > 0.25 || abs(top - self.top) > 0.25 else { return }
        self.centerX = centerX
        self.top = top
        applyFrame(animated: false)
    }

    func show() {
        guard !panel.isVisible else { return }
        applyFrame(animated: false)
        panel.orderFrontRegardless()
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        view.resetHover()
    }

    private func applyFrame(animated: Bool) {
        let size = view.isHovered ? Self.hoverSize : Self.restSize
        let frame = CGRect(x: (centerX - size.width / 2).rounded(), y: top - size.height,
                           width: size.width, height: size.height)
        guard !panel.frame.isClose(to: frame, tolerance: 0.25) else { return }
        if animated && panel.isVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }
}

/// Fenêtre de l'onglet : sans bordure, non activante, sur tous les bureaux, au-dessus de la console.
final class DrawerTabPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        title = "ConsoleFrame — onglet"
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Dessin de l'onglet (forme de languette arrondie en bas) et gestion de la souris.
final class DrawerTabView: NSView {
    weak var delegate: DrawerTabDelegate?
    var onHoverChange: (() -> Void)?

    var icon: NSImage? { didSet { needsDisplay = true } }
    var isAvailable = true { didSet { if isAvailable != oldValue { needsDisplay = true; updateToolTip() } } }
    var isOpen = false { didSet { if isOpen != oldValue { needsDisplay = true; updateToolTip() } } }
    private(set) var isHovered = false

    private var mouseDownX: CGFloat?
    private var didDrag = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        updateToolTip()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var isOpaque: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func updateToolTip() {
        if !isAvailable {
            toolTip = "Lancer PokeMMO"
        } else {
            toolTip = isOpen ? "Refermer la console (⌃⌥⌘C)" : "Ouvrir la console (⌃⌥⌘C)\nGlisser : déplacer l'onglet"
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard mouseDownX == nil else { return }   // pendant un glisser, on garde la grande taille
        setHovered(false)
    }

    func resetHover() {
        isHovered = false
        needsDisplay = true
    }

    private func setHovered(_ hovered: Bool) {
        guard hovered != isHovered else { return }
        isHovered = hovered
        needsDisplay = true
        onHoverChange?()
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds
        let radius = min(r.height * 0.5, r.width * 0.5)
        // Languette : coins carrés en haut (collée à la barre des menus), arrondis en bas.
        let path = NSBezierPath()
        path.move(to: NSPoint(x: r.minX, y: r.maxY))
        path.line(to: NSPoint(x: r.maxX, y: r.maxY))
        path.line(to: NSPoint(x: r.maxX, y: r.minY + radius))
        path.appendArc(withCenter: NSPoint(x: r.maxX - radius, y: r.minY + radius), radius: radius,
                       startAngle: 0, endAngle: 270, clockwise: true)
        path.line(to: NSPoint(x: r.minX + radius, y: r.minY))
        path.appendArc(withCenter: NSPoint(x: r.minX + radius, y: r.minY + radius), radius: radius,
                       startAngle: 270, endAngle: 180, clockwise: true)
        path.close()
        let base: CGFloat = isOpen ? 0.16 : 0.06
        NSColor(white: base + (isHovered ? 0.06 : 0), alpha: isHovered ? 0.97 : 0.88).setFill()
        path.fill()

        let side = max(10, r.height - (isHovered ? 9 : 8))
        let iconRect = NSRect(x: r.midX - side / 2, y: r.minY + (r.height - side) / 2 + 1, width: side, height: side)
        let image = icon ?? Self.fallbackIcon
        image?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: isAvailable ? 1 : 0.4)
    }

    /// Manette blanche si l'icône de PokeMMO est introuvable.
    private static let fallbackIcon: NSImage? = {
        let configuration = NSImage.SymbolConfiguration(paletteColors: [.white])
        return NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: "PokeMMO")?
            .withSymbolConfiguration(configuration)
    }()

    override func mouseDown(with event: NSEvent) {
        mouseDownX = NSEvent.mouseLocation.x
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownX else { return }
        let offset = NSEvent.mouseLocation.x - start
        if !didDrag && abs(offset) < 4 { return }
        didDrag = true
        delegate?.drawerTabDragged(by: offset, final: false)
    }

    override func mouseUp(with event: NSEvent) {
        guard let start = mouseDownX else { return }
        mouseDownX = nil
        if didDrag {
            delegate?.drawerTabDragged(by: NSEvent.mouseLocation.x - start, final: true)
        } else {
            delegate?.drawerTabClicked()
        }
        didDrag = false
        // La souris a pu quitter l'onglet pendant le glisser.
        if let window, !window.frame.contains(NSEvent.mouseLocation) { setHovered(false) }
    }
}
