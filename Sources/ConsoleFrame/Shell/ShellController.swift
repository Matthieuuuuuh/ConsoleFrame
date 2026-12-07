import AppKit

/// Cœur de l'app : trouve la fenêtre du jeu, la place dans le trou de la coque,
/// garde la coque juste au-dessus d'elle et la masque quand il le faut.
@MainActor
final class ShellController: NSObject, ShellViewDelegate {
    private let settings: AppSettings
    private let panel: ShellPanel
    private let shellView: ShellView
    private let mover = GameWindowMover()
    private var clickFallback: ClickThroughFallback!

    private(set) var target: GameTarget?
    private var observer: GameWindowObserver?
    private(set) var artwork: ShellArtwork = DefaultShellArtwork(color: .violet)
    private(set) var geometry: ShellGeometry
    private var lastSnapshot: AppSettings.Snapshot

    /// Cadre (repère AX) que la fenêtre du jeu a réellement accepté lors de notre dernier placement.
    private(set) var acceptedGameFrameAX: CGRect?
    private(set) var requestedGameFrameAX: CGRect?
    private(set) var lastHiddenReason = "démarrage"
    private var isDragging = false
    private var tickCount = 0
    private var snapWorkItem: DispatchWorkItem?
    private var timer: Timer?
    private var didWarnSizeRefused = false
    private(set) var clickFallbackAutoEnabled = false

    /// Appelé quand l'état change (pour rafraîchir le menu).
    var onStateChange: (() -> Void)?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        panel = ShellPanel(shellFrame: NSRect(x: 0, y: 0, width: 400, height: 300))
        shellView = ShellView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        geometry = ShellGeometry(canvasSize: CGSize(width: 400, height: 300), holeRect: .zero, holeCornerRadius: 0)
        lastSnapshot = settings.snapshot
        super.init()
        panel.contentView = shellView
        panel.shellView = shellView
        shellView.delegate = self
        clickFallback = ClickThroughFallback(panel: panel) { [weak self] in self?.holeOnScreen }
    }

    // MARK: - Démarrage

    func start() {
        AX.configureTimeout()
        reloadArtwork(keepHoleCenter: false)

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(workspaceAppActivated(_:)),
                           name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceAppsChanged(_:)),
                           name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceAppsChanged(_:)),
                           name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceStateChanged(_:)),
                           name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceStateChanged(_:)),
                           name: NSWorkspace.didHideApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(workspaceStateChanged(_:)),
                           name: NSWorkspace.didUnhideApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged(_:)),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged(_:)),
                                               name: UserDefaults.didChangeNotification, object: nil)

        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        clickFallback.setEnabled(settings.clickThroughFallback)
        refreshTarget()
        updateVisibility()
    }

    // MARK: - Coque et géométrie

    var clearance: Clearance {
        Clearance(titleBar: settings.titleBarHeight, overlap: settings.overlap)
    }

    /// Trou en coordonnées écran AppKit.
    var holeOnScreen: CGRect? {
        guard geometry.holeRect.width > 0 else { return nil }
        return geometry.holeRect.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
    }

    var panelFrame: CGRect { panel.frame }
    var panelWindowNumber: Int { panel.windowNumber }
    var panelIsVisible: Bool { panel.isVisible }
    var panelLevelDescription: String { panel.level == .floating ? "flottant" : (panel.level == .normal ? "normal" : "\(panel.level.rawValue)") }

    /// Cadre voulu pour la fenêtre du jeu (repère AppKit).
    var desiredGameFrame: CGRect? {
        guard let hole = holeOnScreen else { return nil }
        return clearance.gameWindowFrame(forHole: hole)
    }

    func makeArtwork(for choice: ShellChoice) -> ShellArtwork {
        switch choice {
        case .builtin(let color):
            return DefaultShellArtwork(color: color)
        case .skin(let id):
            if let skin = SkinLibrary.skin(id: id) {
                do {
                    return try skin.makeArtwork()
                } catch {
                    Log.error("Skin \(id) illisible : \(error.localizedDescription)")
                }
            } else {
                Log.warn("Skin \(id) introuvable, retour à la coque par défaut")
            }
            return DefaultShellArtwork(color: .violet)
        }
    }

    /// Recharge la coque (couleur, skin, taille, réglages) en gardant le trou au même endroit.
    func reloadArtwork(keepHoleCenter: Bool = true) {
        let oldCenter = keepHoleCenter ? holeOnScreen?.center : nil
        artwork = makeArtwork(for: settings.shellChoice)
        geometry = artwork.geometry(scale: settings.scale, clearance: clearance)
        shellView.clearance = clearance
        shellView.artwork = artwork
        shellView.geometry = geometry

        let center = oldCenter ?? settings.holeCenter
        if let center, NSScreen.screens.contains(where: { $0.frame.contains(center) }) {
            setHoleCenter(center, persist: false)
            clampToScreen(persist: true)
        } else {
            // Pas encore de position mémorisée : on attend de trouver le jeu pour se placer autour.
            centerOnScreen(persist: false)
            clampToScreen(persist: false)
        }
        Log.info("Coque : \(artwork.displayName), ×\(settings.scale), fenêtre \(geometry.canvasSize.shortDescription), trou \(geometry.holeRect.size.shortDescription)")
        if panel.isVisible { placeGame() }
        onStateChange?()
    }

    private func setHoleCenter(_ center: CGPoint, persist: Bool) {
        let origin = CGPoint(x: (center.x - geometry.holeRect.midX).rounded(),
                             y: (center.y - geometry.holeRect.midY).rounded())
        panel.setFrame(CGRect(origin: origin, size: geometry.canvasSize), display: true)
        if persist, let hole = holeOnScreen { settings.holeCenter = hole.center }
    }

    private func centerOnScreen(persist: Bool) {
        let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else { return }
        let panelCenter = CGPoint(x: visible.midX, y: visible.midY)
        let holeOffset = CGPoint(x: geometry.holeRect.midX - geometry.canvasSize.width / 2,
                                 y: geometry.holeRect.midY - geometry.canvasSize.height / 2)
        setHoleCenter(CGPoint(x: panelCenter.x + holeOffset.x, y: panelCenter.y + holeOffset.y), persist: persist)
    }

    /// Garde le haut de la fenêtre du jeu sous la barre des menus (sinon macOS la décale) et la coque visible.
    private func clampToScreen(persist: Bool) {
        guard let hole = holeOnScreen,
              let screen = ScreenGeometry.screen(containing: hole.center) else { return }
        let visible = screen.visibleFrame
        var frame = panel.frame
        let gameTop = clearance.gameWindowFrame(forHole: hole).maxY
        if gameTop > visible.maxY { frame.origin.y -= gameTop - visible.maxY }
        // Au moins 80 pt de la coque restent à l'écran horizontalement et verticalement.
        frame.origin.x = min(max(frame.origin.x, visible.minX - frame.width + 80), visible.maxX - 80)
        frame.origin.y = max(frame.origin.y, visible.minY - frame.height + 80)
        if frame.origin != panel.frame.origin {
            panel.setFrameOrigin(frame.origin)
        }
        if persist, let hole = holeOnScreen { settings.holeCenter = hole.center }
    }

    /// « Replacer la console » : recentre la console sur l'écran et remet le jeu dans le trou.
    func recenter() {
        centerOnScreen(persist: true)
        clampToScreen(persist: true)
        placeGame()
        updateOrdering()
    }

    // MARK: - Cible

    private func refreshTarget() {
        guard AccessibilityPermission.isTrusted else { return }
        if let current = target {
            if current.app.isTerminated || AX.isInvalid(current.window) {
                Log.info("Fenêtre du jeu disparue (PID \(current.pid))")
                setTarget(nil)
            } else if let better = GameWindowLocator.locate(named: settings.targetAppName),
                      better.pid == current.pid,
                      !CFEqual(better.window, current.window),
                      Self.area(of: better.window) > Self.area(of: current.window) * 1.5 {
                // Ex. : un lanceur ou une fenêtre de connexion remplacée par la fenêtre de jeu.
                setTarget(better)
            }
            return
        }
        if let found = GameWindowLocator.locate(named: settings.targetAppName) {
            setTarget(found)
        }
    }

    private static func area(of window: AXUIElement) -> CGFloat {
        guard let frame = AX.frame(window) else { return 0 }
        return frame.width * frame.height
    }

    private func setTarget(_ newTarget: GameTarget?) {
        observer?.invalidate()
        observer = nil
        target = newTarget
        acceptedGameFrameAX = nil
        requestedGameFrameAX = nil
        didWarnSizeRefused = false
        if let newTarget {
            Log.info("Jeu trouvé : \(newTarget.app.localizedName ?? "?") PID \(newTarget.pid), fenêtre \(newTarget.windowID.map { String($0) } ?? "?"), via \(newTarget.matchReason)")
            observer = GameWindowObserver(target: newTarget) { [weak self] event in
                self?.handle(event)
            }
            // Premier lancement : la console apparaît autour de l'écran du jeu tel qu'il est.
            if settings.holeCenter == nil, let frameAX = AX.frame(newTarget.window) {
                let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
                let content = CGPoint(x: frame.midX, y: frame.midY - settings.titleBarHeight / 2)
                setHoleCenter(content, persist: true)
                clampToScreen(persist: true)
            }
        }
        updateVisibility(forcePlacement: true)
        onStateChange?()
    }

    private func handle(_ event: GameWindowEvent) {
        switch event {
        case .movedOrResized:
            scheduleSnapBack()
        case .minimizedChanged, .hiddenChanged:
            updateVisibility(forcePlacement: true)
        case .destroyed:
            setTarget(nil)
            refreshTarget()
        case .windowsChanged:
            refreshTarget()
            updateOrdering()
        case .activationChanged:
            updateOrdering()
        }
    }

    // MARK: - Visibilité

    /// Raison pour laquelle la coque doit être masquée, ou nil si elle peut s'afficher.
    private func hiddenReason() -> String? {
        if !settings.shellVisible { return "masquée par l'utilisateur" }
        if !AccessibilityPermission.isTrusted { return "autorisation d'accessibilité manquante" }
        guard let target else { return "jeu introuvable" }
        if target.app.isTerminated { return "jeu fermé" }
        if target.app.isHidden { return "jeu masqué (⌘H)" }
        if AX.bool(target.window, kAXMinimizedAttribute) == true { return "fenêtre du jeu réduite" }
        if AX.bool(target.window, AX.fullScreenAttribute) == true { return "jeu en plein écran" }
        if let id = target.windowID, let info = WindowList.info(for: id), !info.isOnscreen {
            return "fenêtre du jeu sur un autre bureau"
        }
        return nil
    }

    func updateVisibility(forcePlacement: Bool = false) {
        let reason = hiddenReason()
        if let reason {
            if panel.isVisible { panel.orderOut(nil) }
            if reason != lastHiddenReason {
                Log.info("Coque masquée : \(reason)")
                lastHiddenReason = reason
                onStateChange?()
            }
            return
        }
        let wasVisible = panel.isVisible
        if !wasVisible || forcePlacement {
            if !wasVisible {
                Log.info("Coque affichée")
                lastHiddenReason = ""
            }
            placeGame()
            updateOrdering()
            onStateChange?()
        }
    }

    // MARK: - Placement du jeu

    func placeGame(moveOnly: Bool = false) {
        guard let target, let desired = desiredGameFrame else { return }
        let desiredAX = ScreenGeometry.axRect(fromAppKit: desired)
        requestedGameFrameAX = desiredAX
        mover.setFrame(desiredAX, of: target.window, moveOnly: moveOnly) { [weak self] actual in
            guard let self, let actual else { return }
            self.acceptedGameFrameAX = actual
            if !moveOnly, !actual.isClose(to: desiredAX, tolerance: 2), !self.didWarnSizeRefused {
                self.didWarnSizeRefused = true
                Log.warn("Le jeu n'a pas accepté le cadre demandé : demandé \(desiredAX.shortDescription), obtenu \(actual.shortDescription)")
            }
        }
    }

    /// Le jeu a bougé sans nous (raccourci, gestionnaire de fenêtres…) : on le remet dans le trou.
    private func scheduleSnapBack() {
        guard !isDragging else { return }
        snapWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.snapBackIfNeeded() }
        }
        snapWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: item)
    }

    private func snapBackIfNeeded() {
        guard !isDragging, !mover.isBusy, panel.isVisible, let target,
              let current = AX.frame(target.window) else { return }
        let reference = acceptedGameFrameAX ?? requestedGameFrameAX
        if let reference, current.isClose(to: reference, tolerance: 1.5) { return }
        Log.info("Fenêtre du jeu déplacée (\(current.shortDescription)) : remise dans le trou")
        placeGame()
        updateOrdering()
    }

    // MARK: - Ordre des fenêtres

    private var gameIsFrontmost: Bool {
        guard let target else { return false }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid
    }

    func updateOrdering() {
        guard panel.isVisible || hiddenReason() == nil, let target else { return }
        if settings.alwaysOnTopFallback || gameIsFrontmost || target.windowID == nil {
            // Jeu au premier plan : niveau flottant, pour qu'un clic dans le trou ne fasse pas
            // passer la fenêtre du jeu (et sa barre de titre) devant la coque.
            if panel.level != .floating { panel.level = .floating }
            panel.orderFrontRegardless()
        } else if let windowID = target.windowID {
            // Autre app au premier plan : la coque se glisse juste au-dessus du jeu.
            if panel.level != .normal { panel.level = .normal }
            panel.order(.above, relativeTo: Int(windowID))
        }
    }

    /// Vérifie que la coque est bien juste au-dessus du jeu (sinon on la replace).
    private func verifyOrdering() {
        guard panel.isVisible, !settings.alwaysOnTopFallback, !gameIsFrontmost,
              let windowID = target?.windowID else { return }
        let above = WindowList.windows(option: [.optionOnScreenAboveWindow], relativeTo: windowID)
            .filter { $0.layer == 0 && $0.alpha > 0 }
        // La liste va du premier plan vers l'arrière : la dernière est celle juste au-dessus du jeu.
        if above.last?.number != CGWindowID(panel.windowNumber) || panel.level != .normal {
            updateOrdering()
        }
    }

    // MARK: - Souris sur la coque

    func shellMouseDown() {
        guard let target else { return }
        // Niveau flottant d'abord, pour que le jeu ne repasse pas devant la coque.
        panel.level = .floating
        panel.orderFrontRegardless()
        AX.bringToFront(app: target.appElement, window: target.window)
        if !gameIsFrontmost {
            target.app.activate(options: [])
        }
    }

    func shellDragged(by delta: CGSize) {
        isDragging = true
        clickFallback.isSuspended = true
        snapWorkItem?.cancel()
        var origin = panel.frame.origin
        origin.x += delta.width
        origin.y += delta.height
        // Le haut de la fenêtre du jeu ne doit pas passer sous la barre des menus.
        if let hole = holeOnScreen?.offsetBy(dx: origin.x - panel.frame.minX, dy: origin.y - panel.frame.minY),
           let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation) {
            let gameTop = clearance.gameWindowFrame(forHole: hole).maxY
            if gameTop > screen.visibleFrame.maxY { origin.y -= gameTop - screen.visibleFrame.maxY }
        }
        panel.setFrameOrigin(origin)
        placeGame(moveOnly: true)
    }

    func shellMouseUp(didDrag: Bool) {
        guard didDrag else { return }
        isDragging = false
        clickFallback.isSuspended = false
        clampToScreen(persist: true)
        placeGame()
        updateOrdering()
    }

    func shellReceivedClickInHole() {
        guard !settings.clickThroughFallback else { return }
        Log.warn("Clic reçu dans le trou : la transparence ne laisse pas passer les clics, repli activé automatiquement")
        clickFallbackAutoEnabled = true
        settings.clickThroughFallback = true
        clickFallback.setEnabled(true)
        onStateChange?()
    }

    // MARK: - Événements système

    @objc private func workspaceAppActivated(_ note: Notification) {
        updateOrdering()
    }

    @objc private func workspaceAppsChanged(_ note: Notification) {
        if let target, target.app.isTerminated { setTarget(nil) }
        refreshTarget()
        updateVisibility()
    }

    @objc private func workspaceStateChanged(_ note: Notification) {
        updateVisibility(forcePlacement: false)
        updateOrdering()
    }

    @objc private func screensChanged(_ note: Notification) {
        reloadArtwork(keepHoleCenter: true)
    }

    @objc private func defaultsChanged(_ note: Notification) {
        let snapshot = settings.snapshot
        guard snapshot != lastSnapshot else { return }
        let previous = lastSnapshot
        lastSnapshot = snapshot

        if snapshot.targetAppName != previous.targetAppName {
            setTarget(nil)
            refreshTarget()
        }
        if snapshot.clickThroughFallback != previous.clickThroughFallback {
            clickFallback.setEnabled(snapshot.clickThroughFallback)
            if !snapshot.clickThroughFallback { clickFallbackAutoEnabled = false }
        }
        if snapshot.scale != previous.scale || snapshot.shellChoice != previous.shellChoice
            || snapshot.titleBarHeight != previous.titleBarHeight || snapshot.overlap != previous.overlap {
            reloadArtwork(keepHoleCenter: true)
        }
        updateVisibility(forcePlacement: true)
        updateOrdering()
        onStateChange?()
    }

    private func tick() {
        tickCount += 1
        if target == nil {
            if tickCount % 4 == 0 { refreshTarget() }          // toutes les 2 s
        } else if tickCount % 6 == 0 {
            refreshTarget()                                     // toutes les 3 s : fenêtre toujours là ?
        }
        updateVisibility()
        if !isDragging { verifyOrdering() }
    }

    /// Appelé quand l'autorisation d'accessibilité vient d'être accordée.
    func accessibilityGranted() {
        refreshTarget()
        updateVisibility(forcePlacement: true)
    }
}
