import AppKit

/// Actions souris transmises par la coque.
@MainActor
protocol ShellViewDelegate: AnyObject {
    func shellMouseDown()
    /// Glisser en cours : décalage total de la souris depuis le clic (pas depuis l'événement précédent).
    func shellDragged(by totalOffset: CGSize)
    func shellMouseUp(didDrag: Bool)
    /// Des fichiers (skins) ont été déposés sur la console.
    func shellReceivedFiles(_ urls: [URL])
    /// Double-clic sur la console : montrer ou ranger la vraie fenêtre du jeu.
    func shellDoubleClicked()
    /// Début d'un redimensionnement par un coin (la souris a bougé depuis le clic).
    /// `anchor` : coin opposé, en fraction de la console (0…1) ; `startMouse` : position du clic à l'écran.
    func shellResizeBegan(anchor: CGPoint, startMouse: CGPoint)
    /// Redimensionnement en cours (position de la souris à l'écran).
    func shellResized(toMouse point: CGPoint, final: Bool)
    /// Pincement sur le trackpad.
    func shellMagnified(by magnification: CGFloat, final: Bool)
}

/// Fenêtre de la coque : sans bordure, transparente, non activante (ne vole jamais le focus clavier).
final class ShellPanel: NSPanel {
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
        title = "PokéPad"
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// La console peut glisser depuis le haut de l'écran (animation d'ouverture) : pas de recadrage par macOS.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Vue de la coque : dessine la coque, découpe le trou, gère clic et glisser.
final class ShellView: NSView {
    weak var delegate: ShellViewDelegate?

    var artwork: ShellArtwork? { didSet { needsDisplay = true } }
    var geometry: ShellGeometry? { didSet { needsDisplay = true } }
    var clearance = Clearance(titleBar: 28, overlap: 8) { didSet { needsDisplay = true } }

    /// Vrai quand la copie vidéo du jeu est affichée dans l'écran.
    var mirrorIsVisible = false

    /// L'écran est opaque (noir, avec un message éventuel, sous la copie du jeu) au lieu d'être un trou.
    var holeIsOpaque = false { didSet { if holeIsOpaque != oldValue { needsDisplay = true } } }
    var holeMessage: String? { didSet { if holeMessage != oldValue { needsDisplay = true } } }

    private var dragStartMouse: NSPoint?
    private var didDrag = false
    private var isResizing = false
    /// Clic dans un coin : le redimensionnement ne commence que si la souris bouge (un simple clic,
    /// par exemple sur un bouton dessiné par le skin, ne change jamais la taille).
    private var pendingResize: (anchor: CGPoint, mouse: NSPoint)?

    /// L'écran capte les clics (copie vidéo affichée ou mini console).
    private var holeCapturesClicks: Bool { mirrorIsVisible || holeIsOpaque }

    /// Coin de redimensionnement sous le point (repère de la vue) : renvoie le coin opposé, en fraction.
    private func resizeAnchor(at point: NSPoint) -> CGPoint? {
        let inset: CGFloat = 14
        let body = bounds.insetBy(dx: inset, dy: inset)
        let zone = max(22, min(body.width, body.height) * 0.10)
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
        installStage()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stageLayer.addSublayer(mirrorLayer)
        CATransaction.commit()
    }

    // MARK: - Animation d'ouverture et de fermeture

    /// Calque qui porte la copie vidéo du jeu et, pendant l'animation, une image de la coque :
    /// c'est lui qui grandit ou rapetisse (Core Animation, fluide même pour une grande console).
    private let stageLayer = CALayer()
    private var snapshotLayer: CALayer?
    private var presentationID = 0
    private var finishedPresentationID = -1
    /// Animation en cours : le dessin normal est remplacé par l'image de la coque qui change de taille.
    private(set) var isPresenting = false

    /// Taille de la console au début de l'ouverture et à la fin de la fermeture (un point sur l'icône).
    static let closedScale: CGFloat = 0.03

    private func installStage() {
        guard stageLayer.superlayer == nil, let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stageLayer.masksToBounds = false
        layer.addSublayer(stageLayer)
        CATransaction.commit()
        syncStageGeometry()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        syncStageGeometry()
    }

    private func syncStageGeometry() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stageLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        stageLayer.position = CGPoint(x: stageLayer.anchorPoint.x * bounds.width, y: stageLayer.anchorPoint.y * bounds.height)
        snapshotLayer?.frame = stageLayer.bounds
        CATransaction.commit()
    }

    /// La console sort de `anchor` en grandissant (ouverture) ou y rentre en rapetissant (fermeture).
    /// Si une animation est en cours, la nouvelle repart de là où en est la console.
    func animatePresentation(opening: Bool, anchor: CGPoint, completion: @escaping () -> Void) {
        installStage()
        // Demi-tour pendant une animation : on repart de la taille et de l'opacité affichées à l'instant.
        let reversing = isPresenting
        let current = stageLayer.presentation() ?? stageLayer
        let fromScale = reversing ? current.transform.m11 : (opening ? Self.closedScale : 1)
        let fromOpacity = reversing ? current.opacity : (opening ? 0 : 1)
        let toScale = opening ? 1 : Self.closedScale
        let toOpacity: Float = opening ? 1 : 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if !isPresenting {
            guard let image = snapshot() else {
                CATransaction.commit()
                completion()
                return
            }
            let imageLayer = CALayer()
            imageLayer.contents = image
            imageLayer.contentsGravity = .resize
            imageLayer.contentsScale = window?.backingScaleFactor ?? 2
            imageLayer.frame = stageLayer.bounds
            stageLayer.insertSublayer(imageLayer, at: 0)
            snapshotLayer = imageLayer
            isPresenting = true
            needsDisplay = true
            display()
        }
        presentationID += 1
        let id = presentationID
        // L'échelle s'applique autour de l'icône.
        stageLayer.anchorPoint = CGPoint(x: anchor.x / max(bounds.width, 1), y: anchor.y / max(bounds.height, 1))
        stageLayer.position = anchor
        stageLayer.removeAllAnimations()
        stageLayer.transform = CATransform3DMakeScale(toScale, toScale, 1)
        stageLayer.opacity = toOpacity

        var duration: CFTimeInterval = opening ? 0.45 : 0.3
        let scale = CABasicAnimation(keyPath: "transform")
        scale.fromValue = NSValue(caTransform3D: CATransform3DMakeScale(fromScale, fromScale, 1))
        scale.toValue = NSValue(caTransform3D: CATransform3DMakeScale(toScale, toScale, 1))
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        if reversing {
            // Demi-tour : durée à la mesure du chemin qui reste et départ tout en douceur,
            // sinon la console fait un bond au moment du changement de sens.
            let remaining = Double(abs(toScale - fromScale) / (1 - Self.closedScale))
            duration = max(0.16, duration * remaining)
            scale.timingFunction = opening ? CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
                                           : CAMediaTimingFunction(controlPoints: 0.4, 0, 0.7, 0.4)
            fade.values = opening ? [fromOpacity, 1, 1] : [fromOpacity, fromOpacity, 0]
            fade.keyTimes = (opening ? [0, 0.5, 1] : [0, 0.5, 1]).map { NSNumber(value: $0) }
        } else {
            // Ouverture : part vite de l'icône puis ralentit en douceur ; fermeture : accélère vers l'icône.
            scale.timingFunction = opening ? CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
                                           : CAMediaTimingFunction(controlPoints: 0.5, 0, 0.8, 0.3)
            fade.values = opening ? [fromOpacity, 1, 1] : [fromOpacity, fromOpacity, 0]
            fade.keyTimes = (opening ? [0, 0.2, 1] : [0, 0.6, 1]).map { NSNumber(value: $0) }
        }
        scale.duration = duration
        fade.duration = duration
        // Fin de l'animation : signalée par Core Animation, avec un filet de sécurité au cas où le signal manque.
        let finish = { [weak self] in
            guard let self, self.presentationID == id, self.isPresenting, self.finishedPresentationID != id else { return }
            self.finishedPresentationID = id
            completion()
        }
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated { finish() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.2) {
            MainActor.assumeIsolated { finish() }
        }
        stageLayer.add(scale, forKey: "presentationScale")
        stageLayer.add(fade, forKey: "presentationOpacity")
        CATransaction.commit()
    }

    /// Fin de l'animation : la coque est de nouveau dessinée normalement, à sa taille.
    func endPresentation() {
        presentationID += 1
        guard isPresenting else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stageLayer.removeAllAnimations()
        stageLayer.transform = CATransform3DIdentity
        stageLayer.opacity = 1
        isPresenting = false
        needsDisplay = true
        display()
        let oldSnapshot = snapshotLayer
        snapshotLayer = nil
        CATransaction.commit()
        // L'image reste un instant par-dessus (identique au dessin normal), le temps que celui-ci s'affiche.
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                oldSnapshot?.removeFromSuperlayer()
                CATransaction.commit()
            }
        }
    }

    /// Image de la coque telle qu'elle est dessinée maintenant (sans la copie vidéo, qui est animée à part).
    private func snapshot() -> CGImage? {
        guard bounds.width >= 1, bounds.height >= 1, let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: rep)
        return rep.cgImage
    }

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        guard !isPresenting, let artwork, let geometry else { return }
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
        guard !isPresenting else { return }
        didDrag = false
        if let anchor = resizeAnchor(at: convert(event.locationInWindow, from: nil)) {
            pendingResize = (anchor, NSEvent.mouseLocation)
            dragStartMouse = nil
        } else {
            pendingResize = nil
            dragStartMouse = NSEvent.mouseLocation
        }
        delegate?.shellMouseDown()
    }

    override func mouseDragged(with event: NSEvent) {
        if isResizing {
            delegate?.shellResized(toMouse: NSEvent.mouseLocation, final: false)
            return
        }
        if let pending = pendingResize {
            let now = NSEvent.mouseLocation
            guard abs(now.x - pending.mouse.x) >= 3 || abs(now.y - pending.mouse.y) >= 3 else { return }
            pendingResize = nil
            isResizing = true
            delegate?.shellResizeBegan(anchor: pending.anchor, startMouse: pending.mouse)
            delegate?.shellResized(toMouse: now, final: false)
            return
        }
        guard let start = dragStartMouse else { return }
        let now = NSEvent.mouseLocation
        // Décalage total depuis le clic : la console reste collée à la souris
        // (additionner des petits décalages arrondis la faisait dériver).
        let offset = CGSize(width: now.x - start.x, height: now.y - start.y)
        if !didDrag && abs(offset.width) < 3 && abs(offset.height) < 3 { return }
        didDrag = true
        delegate?.shellDragged(by: offset)
    }

    override func mouseUp(with event: NSEvent) {
        if isResizing {
            isResizing = false
            delegate?.shellResized(toMouse: NSEvent.mouseLocation, final: true)
            return
        }
        pendingResize = nil
        dragStartMouse = nil
        delegate?.shellMouseUp(didDrag: didDrag)
        didDrag = false
    }

    override func rightMouseDown(with event: NSEvent) {
        delegate?.shellMouseDown()
    }

    override func magnify(with event: NSEvent) {
        guard !isPresenting else { return }
        let final = event.phase == .ended || event.phase == .cancelled
        delegate?.shellMagnified(by: event.magnification, final: final)
    }
}
