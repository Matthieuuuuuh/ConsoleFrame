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

    private var dragStartMouse: NSPoint?
    private var didDrag = false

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
        Drawing.clearHole(context, geometry: geometry)
    }

    /// Le trou ne capture rien côté AppKit (sauf quand la copie vidéo y est affichée).
    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !mirrorIsVisible, let geometry, geometry.holeRect.insetBy(dx: 2, dy: 2).contains(local) { return nil }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        didDrag = false
        delegate?.shellMouseDown()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStartMouse else { return }
        let now = NSEvent.mouseLocation
        let delta = CGSize(width: now.x - start.x, height: now.y - start.y)
        if !didDrag && abs(delta.width) < 2 && abs(delta.height) < 2 { return }
        didDrag = true
        dragStartMouse = now
        delegate?.shellDragged(by: delta)
    }

    override func mouseUp(with event: NSEvent) {
        dragStartMouse = nil
        delegate?.shellMouseUp(didDrag: didDrag)
        didDrag = false
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.shellMouseDown()
    }

    /// Détecte un clic reçu dans le trou (la transparence n'a pas laissé passer le clic).
    func isInHole(windowPoint: NSPoint) -> Bool {
        guard !mirrorIsVisible, let geometry else { return false }
        let local = convert(windowPoint, from: nil)
        return geometry.holeRect.insetBy(dx: 3, dy: 3).contains(local)
    }
}
