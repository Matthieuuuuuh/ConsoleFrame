import AppKit

/// Actions souris transmises par la coque.
@MainActor
protocol ShellViewDelegate: AnyObject {
    func shellMouseDown()
    func shellDragged(by delta: CGSize)
    func shellMouseUp(didDrag: Bool)
    /// Un clic est arrivé dans le trou : le passage des clics par transparence ne fonctionne pas.
    func shellReceivedClickInHole()
    /// Des fichiers (skins) ont été déposés sur la console.
    func shellReceivedFiles(_ urls: [URL])
    /// Double-clic sur la console : passer de la mini console au grand écran et inversement.
    func shellDoubleClicked()
    /// Début d'un redimensionnement par un coin. `anchor` : coin opposé, en fraction de la console (0…1).
    func shellResizeBegan(anchor: CGPoint)
    /// Redimensionnement en cours (position de la souris à l'écran).
    func shellResized(toMouse point: CGPoint, final: Bool)
    /// Pincement sur le trackpad.
    func shellMagnified(by magnification: CGFloat, final: Bool)
}

/// Fenêtre de la coque : sans bordure, transparente, non activante (ne vole jamais le focus clavier).
final class ShellPanel: NSPanel {
    /// Vue de la coque, pour détecter un clic arrivé dans le trou.
    weak var shellView: ShellView?

    init(shellFrame: NSRect) {
        super.init(contentRect: shellFrame,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .normal
        hidesOnDeactivate = false
        isFloatingPanel = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.moveToActiveSpace, .ignoresCycle]
        title = "ConsoleFrame"
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Si un clic arrive dans le trou, c'est que la transparence ne laisse pas passer les clics.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown,
           let view = shellView, view.isInHole(windowPoint: event.locationInWindow) {
            view.delegate?.shellReceivedClickInHole()
            return
        }
        super.sendEvent(event)
    }
}

/// Vue de la coque : dessine la coque, découpe le trou, gère clic et glisser.
final class ShellView: NSView {
    weak var delegate: ShellViewDelegate?

    var artwork: ShellArtwork? { didSet { needsDisplay = true } }
    var geometry: ShellGeometry? { didSet { needsDisplay = true } }
    var clearance = Clearance(titleBar: 28, overlap: 8) { didSet { needsDisplay = true } }

    /// Vrai quand la copie vidéo du jeu est affichée dans l'écran (mode flottant, jeu en arrière-plan).
    /// Un clic dans l'écran sert alors à reprendre la main sur le vrai jeu.
    var mirrorIsVisible = false

    /// Mini console : l'écran est opaque (noir, avec un message éventuel) au lieu d'être un trou.
    var holeIsOpaque = false { didSet { if holeIsOpaque != oldValue { needsDisplay = true } } }
    var holeMessage: String? { didSet { if holeMessage != oldValue { needsDisplay = true } } }

    private var dragStartMouse: NSPoint?
    private var didDrag = false
    private var isResizing = false

    /// L'écran capte les clics (copie vidéo affichée ou mini console).
    private var holeCapturesClicks: Bool { mirrorIsVisible || holeIsOpaque }

    /// Coin de redimensionnement sous le point (repère de la vue) : renvoie le coin opposé, en fraction.
    private func resizeAnchor(at point: NSPoint) -> CGPoint? {
        let inset: CGFloat = 14
        let body = bounds.insetBy(dx: inset, dy: inset)
        let zone = max(26, min(body.width, body.height) * 0.14)
        let nearLeft = point.x < body.minX + zone
        let nearRight = point.x > body.maxX - zone
        let nearBottom = point.y < body.minY + zone
        let nearTop = point.y > body.maxY - zone
        guard (nearLeft || nearRight) && (nearBottom || nearTop) else { return nil }
        if let geometry, geometry.holeRect.contains(point) { return nil }
        return CGPoint(x: nearLeft ? 1 : 0, y: nearBottom ? 1 : 0)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
    }

    // MARK: - Glisser-déposer de skins

    private func skinURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        return urls.filter { ["deltaskin", "zip"].contains($0.pathExtension.lowercased()) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        skinURLs(from: sender).isEmpty ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        skinURLs(from: sender).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = skinURLs(from: sender)
        guard !urls.isEmpty else { return false }
        // Import après la fin du glisser (l'import peut afficher une alerte).
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.delegate?.shellReceivedFiles(urls) }
        }
        return true
    }

    /// Ajoute le calque de la copie vidéo au-dessus du dessin de la coque.
    func installMirrorLayer(_ mirrorLayer: CALayer) {
        layer?.addSublayer(mirrorLayer)
    }

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        guard let artwork, let geometry else { return }
        context.saveGState()
        artwork.draw(in: context, geometry: geometry, clearance: clearance)
        context.restoreGState()
        if holeIsOpaque {
            drawOpaqueScreen(context, geometry: geometry)
        } else {
            Drawing.clearHole(context, geometry: geometry)
        }
    }

    /// Écran noir de la mini console, avec un message centré (chargement, autorisation…).
    private func drawOpaqueScreen(_ context: CGContext, geometry: ShellGeometry) {
        let hole = geometry.holeRect
        context.setFillColor(Drawing.color(0, 0, 0, 1))
        context.addPath(Drawing.roundedRect(hole, radius: geometry.holeCornerRadius))
        context.fillPath()
        guard let holeMessage, !holeMessage.isEmpty else { return }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let fontSize = max(9, min(15, hole.height / 12))
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: NSColor(white: 1, alpha: 0.8),
            .paragraphStyle: style,
        ]
        let text = NSAttributedString(string: holeMessage, attributes: attributes)
        let box = hole.insetBy(dx: 12, dy: 8)
        let needed = text.boundingRect(with: box.size, options: [.usesLineFragmentOrigin], context: nil)
        let rect = CGRect(x: box.minX, y: box.midY - needed.height / 2, width: box.width, height: needed.height)
        text.draw(with: rect, options: [.usesLineFragmentOrigin], context: nil)
    }

    /// Le trou ne capture rien côté AppKit (sauf quand la copie vidéo y est affichée).
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !holeCapturesClicks, let geometry, geometry.holeRect.insetBy(dx: 2, dy: 2).contains(local) { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            dragStartMouse = nil
            delegate?.shellDoubleClicked()
            return
        }
        if let anchor = resizeAnchor(at: convert(event.locationInWindow, from: nil)) {
            isResizing = true
            dragStartMouse = nil
            delegate?.shellResizeBegan(anchor: anchor)
            return
        }
        dragStartMouse = NSEvent.mouseLocation
        didDrag = false
        delegate?.shellMouseDown()
    }

    override func mouseDragged(with event: NSEvent) {
        if isResizing {
            delegate?.shellResized(toMouse: NSEvent.mouseLocation, final: false)
            return
        }
        guard let start = dragStartMouse else { return }
        let now = NSEvent.mouseLocation
        let delta = CGSize(width: now.x - start.x, height: now.y - start.y)
        if !didDrag && abs(delta.width) < 2 && abs(delta.height) < 2 { return }
        didDrag = true
        dragStartMouse = now
        delegate?.shellDragged(by: delta)
    }

    override func mouseUp(with event: NSEvent) {
        if isResizing {
            isResizing = false
            delegate?.shellResized(toMouse: NSEvent.mouseLocation, final: true)
            return
        }
        dragStartMouse = nil
        delegate?.shellMouseUp(didDrag: didDrag)
        didDrag = false
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.shellMouseDown()
    }

    override func magnify(with event: NSEvent) {
        let final = event.phase == .ended || event.phase == .cancelled
        delegate?.shellMagnified(by: event.magnification, final: final)
    }

    /// Détecte un clic reçu dans le trou (la transparence n'a pas laissé passer le clic).
    func isInHole(windowPoint: NSPoint) -> Bool {
        guard !holeCapturesClicks, let geometry else { return false }
        let local = convert(windowPoint, from: nil)
        return geometry.holeRect.insetBy(dx: 3, dy: 3).contains(local)
    }
}
