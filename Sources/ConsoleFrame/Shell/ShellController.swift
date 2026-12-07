import AppKit

/// Cœur de l'app. Principe : **la console suit la fenêtre du jeu**.
/// La fenêtre de PokeMMO garde sa taille (donc toute son interface) ; la coque se cale autour de son
/// cadre réel à chaque déplacement ou changement de taille. Glisser la coque déplace le jeu.
@MainActor
final class ShellController: NSObject, ShellViewDelegate {
    private let settings: AppSettings
    private let panel: ShellPanel
    private let shellView: ShellView
    private let mover = GameWindowMover()
    let mirror: GameMirror
    private var clickFallback: ClickThroughFallback!

    private(set) var target: GameTarget?
    private var observer: GameWindowObserver?
    private(set) var artwork: ShellArtwork = DefaultShellArtwork(color: .violet)
    private(set) var geometry: ShellGeometry
    private var lastSnapshot: AppSettings.Snapshot

    /// Dernier cadre connu de la fenêtre du jeu (repère AppKit).
    private(set) var gameFrame: CGRect?
    private(set) var lastHiddenReason = "démarrage"
    private(set) var lastSizeWarning: String?
    private(set) var clickFallbackAutoEnabled = false
    /// Vrai quand la coque doit être affichée (jeu trouvé, visible, sur ce bureau).
    private var isShown = false
    private var isDragging = false
    private var tickCount = 0
    private var syncWorkItem: DispatchWorkItem?
    private var timer: Timer?

    /// Appelé quand l'état change (pour rafraîchir le menu).
    var onStateChange: (() -> Void)?

    init(settings: AppSettings = .shared) {
        self.settings = settings
        panel = ShellPanel(shellFrame: NSRect(x: 0, y: 0, width: 400, height: 300))
        shellView = ShellView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        geometry = ShellGeometry(canvasSize: CGSize(width: 400, height: 300), holeRect: .zero, holeCornerRadius: 0)
        lastSnapshot = settings.snapshot
        mirror = GameMirror()
        super.init()
        panel.contentView = shellView
        panel.shellView = shellView
        shellView.delegate = self
        shellView.installMirrorLayer(mirror.containerLayer)
        mirror.onVisibilityChange = { [weak self] visible in
            self?.shellView.mirrorIsVisible = visible
            self?.clickFallback.update()
        }
        clickFallback = ClickThroughFallback(panel: panel) { [weak self] in self?.clickThroughHole }
    }

    // MARK: - Démarrage

    func start() {
        AX.configureTimeout()
        reloadArtwork()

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
        if settings.windowMode == .floating && !GameMirror.hasPermission {
            Log.warn("Mode flottant sans autorisation d'enregistrement de l'écran : pas de copie du jeu")
        }
        refreshTarget()
        updateVisibility()
    }

    // MARK: - Géométrie

    /// Hauteur de barre de titre utilisée (mesurée automatiquement ou réglée à la main).
    var effectiveTitleBar: CGFloat {
        settings.titleBarAuto ? TitleBar.standardHeight : settings.titleBarManual
    }

    var clearance: Clearance {
        Clearance(titleBar: effectiveTitleBar, overlap: settings.overlap)
    }

    /// Écran du jeu en coordonnées écran AppKit.
    var holeOnScreen: CGRect? {
        guard geometry.holeRect.width > 0 else { return nil }
        return geometry.holeRect.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
    }

    /// Zone où les clics doivent traverser la coque (aucune quand la copie vidéo est affichée).
    private var clickThroughHole: CGRect? {
        mirror.isVisible ? nil : holeOnScreen
    }

    var panelFrame: CGRect { panel.frame }
    var panelWindowNumber: Int { panel.windowNumber }
    var panelIsVisible: Bool { panel.isVisible }
    var panelLevelDescription: String {
        panel.level == .floating ? "flottant" : (panel.level == .normal ? "normal" : "\(panel.level.rawValue)")
    }

    /// Écran du jeu correspondant à un cadre de fenêtre (le contenu, moins le recouvrement).
    private func screenRect(forGameFrame frame: CGRect) -> CGRect {
        let c = clearance
        return CGRect(x: frame.minX + c.overlap,
                      y: frame.minY + c.overlap,
                      width: frame.width - 2 * c.overlap,
                      height: frame.height - c.titleBar - 2 * c.overlap)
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
                Log.warn("Skin \(id) introuvable, retour à la coque intégrée")
            }
            return DefaultShellArtwork(color: .violet)
        }
    }

    /// Recharge la coque (couleur, skin, réglages) et la recale sur le jeu.
    func reloadArtwork() {
        artwork = makeArtwork(for: settings.shellChoice)
        shellView.clearance = clearance
        shellView.artwork = artwork
        if target != nil {
            placeGame(center: nil)
        } else {
            rebuildGeometry(holeSize: CGSize(width: 960, height: 640))
        }
        Log.info("Coque : \(artwork.displayName)")
        onStateChange?()
    }

    private func rebuildGeometry(holeSize: CGSize) {
        geometry = artwork.geometry(holeSize: holeSize, clearance: clearance)
        shellView.clearance = clearance
        shellView.geometry = geometry
    }

    /// Recale la console sur le cadre réel de la fenêtre du jeu.
    func syncToGame(force: Bool = false) {
        guard let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        if !force, let gameFrame, gameFrame.isClose(to: frame, tolerance: 0.5) { return }
        gameFrame = frame
        let hole = screenRect(forGameFrame: frame)
        guard hole.width > 40, hole.height > 40 else { return }

        let sizeChanged = abs(geometry.holeRect.width - hole.width) > 0.5 || abs(geometry.holeRect.height - hole.height) > 0.5
        if force || sizeChanged {
            rebuildGeometry(holeSize: hole.size)
        }
        let panelFrame = CGRect(x: hole.minX - geometry.holeRect.minX,
                                y: hole.minY - geometry.holeRect.minY,
                                width: geometry.canvasSize.width,
                                height: geometry.canvasSize.height)
        if !panel.frame.isClose(to: panelFrame, tolerance: 0.25) {
            panel.setFrame(panelFrame, display: true)
        }
        if !isDragging && Self.hasMoved(from: settings.holeCenter, to: hole.center) {
            settings.holeCenter = hole.center
        }
        updateMirror()
    }

    /// Déplace et/ou redimensionne la fenêtre du jeu (taille imposée, recentrage, retour dans l'écran),
    /// puis recale la console sur le résultat réel.
    func placeGame(center requestedCenter: CGPoint?) {
        guard let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        let c = clearance
        let currentHole = screenRect(forGameFrame: frame)
        var center = requestedCenter ?? currentHole.center
        let screen = ScreenGeometry.screen(containing: center) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? frame

        var holeSize = currentHole.size
        switch settings.gameSize {
        case .follow:
            break
        case .fit:
            holeSize = fittedHoleSize(in: visible)
            if requestedCenter == nil {
                // La console entière est centrée sur l'écran.
                let geo = artwork.geometry(holeSize: holeSize, clearance: c)
                center = CGPoint(x: visible.midX + geo.holeRect.midX - geo.canvasSize.width / 2,
                                 y: visible.midY + geo.holeRect.midY - geo.canvasSize.height / 2)
            }
        default:
            let width = settings.gameSize.width ?? holeSize.width
            holeSize = CGSize(width: width, height: (width / artwork.preferredAspect).rounded())
            // La fenêtre du jeu doit tenir dans l'écran du Mac.
            let maxWidth = visible.width - 2 * c.overlap
            let maxHeight = visible.height - c.titleBar - 2 * c.overlap
            let shrink = min(1, maxWidth / holeSize.width, maxHeight / holeSize.height)
            if shrink < 1 {
                holeSize = CGSize(width: (holeSize.width * shrink).rounded(), height: (holeSize.height * shrink).rounded())
            }
        }
        let hole = keepOnScreen(hole: CGRect(center: center, size: holeSize), in: visible)
        let desired = c.gameWindowFrame(forHole: hole)
        if desired.isClose(to: frame, tolerance: 0.5) {
            syncToGame(force: true)
            return
        }
        let sizeUnchanged = abs(desired.width - frame.width) < 0.5 && abs(desired.height - frame.height) < 0.5
        let desiredAX = ScreenGeometry.axRect(fromAppKit: desired)
        mover.setFrame(desiredAX, of: target.window, moveOnly: sizeUnchanged) { [weak self] actual in
            guard let self else { return }
            if let actual, !actual.isClose(to: desiredAX, tolerance: 2) {
                self.lastSizeWarning = "demandé \(desiredAX.shortDescription), obtenu \(actual.shortDescription)"
                Log.warn("Le jeu n'a pas accepté le cadre demandé : \(self.lastSizeWarning ?? "")")
            } else {
                self.lastSizeWarning = nil
            }
            self.syncToGame(force: true)
            self.updateOrdering()
        }
    }

    /// Plus grand écran de jeu (aux proportions de la coque) pour lequel toute la console tient dans `visible`.
    private func fittedHoleSize(in visible: CGRect) -> CGSize {
        let aspect = artwork.preferredAspect
        var size = CGSize(width: visible.height * aspect, height: visible.height)
        for _ in 0..<5 {
            let canvas = artwork.geometry(holeSize: size, clearance: clearance).canvasSize
            // L'ombre peut déborder un peu de l'écran : on ne compte pas les marges d'ombre.
            let usedWidth = max(canvas.width - 2 * Self.shadowAllowance, 1)
            let usedHeight = max(canvas.height - 2 * Self.shadowAllowance, 1)
            let ratio = min(visible.width / usedWidth, visible.height / usedHeight)
            size = CGSize(width: size.width * ratio, height: size.height * ratio)
            if abs(ratio - 1) < 0.002 { break }
        }
        return CGSize(width: floor(size.width), height: floor(size.height))
    }

    /// Marge d'ombre tolérée hors de l'écran.
    private static let shadowAllowance: CGFloat = 20

    /// Décale l'écran du jeu pour que la console (sinon au moins la fenêtre du jeu) reste dans l'écran du Mac,
    /// le haut de la fenêtre du jeu toujours sous la barre des menus.
    private func keepOnScreen(hole: CGRect, in visible: CGRect) -> CGRect {
        let geo = artwork.geometry(holeSize: hole.size, clearance: clearance)
        let console = CGRect(x: hole.minX - geo.holeRect.minX, y: hole.minY - geo.holeRect.minY,
                             width: geo.canvasSize.width, height: geo.canvasSize.height)
            .insetBy(dx: Self.shadowAllowance, dy: Self.shadowAllowance)
        let game = clearance.gameWindowFrame(forHole: hole)
        let dx = Self.shift(console.minX, console.maxX, game.minX, game.maxX, visible.minX, visible.maxX)
        var dy = Self.shift(console.minY, console.maxY, game.minY, game.maxY, visible.minY, visible.maxY)
        if game.maxY + dy > visible.maxY { dy = visible.maxY - game.maxY }
        let moved = hole.offsetBy(dx: dx, dy: dy)
        return CGRect(x: moved.minX.rounded(), y: moved.minY.rounded(), width: moved.width, height: moved.height)
    }

    /// Décalage sur un axe : la console entière si elle tient, sinon la fenêtre du jeu, sinon rien.
    private static func shift(_ outerMin: CGFloat, _ outerMax: CGFloat, _ innerMin: CGFloat, _ innerMax: CGFloat,
                              _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        for (a, b) in [(outerMin, outerMax), (innerMin, innerMax)] where b - a <= upper - lower {
            if a < lower { return lower - a }
            if b > upper { return upper - b }
            return 0
        }
        return 0
    }

    /// Vrai si la console dépasse de l'écran du Mac (proposer « Ajuster à l'écran »).
    var consoleOverflowsScreen: Bool {
        guard panel.isVisible, let screen = ScreenGeometry.screen(containing: panel.frame.center) else { return false }
        let console = panel.frame.insetBy(dx: Self.shadowAllowance, dy: Self.shadowAllowance)
        return !screen.visibleFrame.insetBy(dx: -1, dy: -1).contains(console)
    }

    /// « Replacer la console » : recentre la console sur l'écran où se trouve la souris.
    func recenter() {
        guard target != nil else { return }
        let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let offset = CGPoint(x: geometry.holeRect.midX - geometry.canvasSize.width / 2,
                             y: geometry.holeRect.midY - geometry.canvasSize.height / 2)
        placeGame(center: CGPoint(x: visible.midX + offset.x, y: visible.midY + offset.y))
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

    private static func hasMoved(from saved: CGPoint?, to point: CGPoint) -> Bool {
        guard let saved else { return true }
        return abs(saved.x - point.x) > 0.5 || abs(saved.y - point.y) > 0.5
    }

    private static func area(of window: AXUIElement) -> CGFloat {
        guard let frame = AX.frame(window) else { return 0 }
        return frame.width * frame.height
    }

    private func setTarget(_ newTarget: GameTarget?) {
        observer?.invalidate()
        observer = nil
        mirror.stop()
        target = newTarget
        gameFrame = nil
        lastSizeWarning = nil
        if let newTarget {
            Log.info("Jeu trouvé : \(newTarget.app.localizedName ?? "?") PID \(newTarget.pid), fenêtre \(newTarget.windowID.map { String($0) } ?? "?"), via \(newTarget.matchReason)")
            observer = GameWindowObserver(target: newTarget) { [weak self] event in
                self?.handle(event)
            }
            // Taille choisie, et console ramenée dans l'écran si elle dépasse.
            placeGame(center: nil)
        }
        updateVisibility(forcePlacement: true)
        onStateChange?()
    }

    private func handle(_ event: GameWindowEvent) {
        switch event {
        case .movedOrResized:
            scheduleSync()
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

    /// Le jeu a bougé ou changé de taille : la console le suit.
    private func scheduleSync() {
        guard !isDragging else { return }
        syncWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isDragging, !self.mover.isBusy else { return }
                self.syncToGame()
            }
        }
        syncWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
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
        if let reason = hiddenReason() {
            isShown = false
            if panel.isVisible { panel.orderOut(nil) }
            if mirror.isRunning { mirror.stop() }
            if reason != lastHiddenReason {
                Log.info("Coque masquée : \(reason)")
                lastHiddenReason = reason
                onStateChange?()
            }
            return
        }
        let wasVisible = panel.isVisible
        isShown = true
        if !wasVisible || forcePlacement {
            if !wasVisible {
                Log.info("Coque affichée")
                lastHiddenReason = ""
            }
            syncToGame(force: true)
            updateOrdering()
            onStateChange?()
        }
    }

    // MARK: - Ordre des fenêtres

    private var gameIsFrontmost: Bool {
        guard let target else { return false }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid
    }

    func updateOrdering() {
        guard isShown, let target else { return }
        if settings.windowMode == .floating || gameIsFrontmost || target.windowID == nil {
            // Flottante : toujours devant. Posée : devant aussi tant qu'on joue, pour qu'un clic dans
            // l'écran ne fasse pas passer la fenêtre du jeu (et sa barre de titre) devant la coque.
            if panel.level != .floating { panel.level = .floating }
            panel.orderFrontRegardless()
        } else if let windowID = target.windowID {
            // Posée sur le bureau, autre app au premier plan : la coque se glisse juste au-dessus du jeu.
            if panel.level != .normal { panel.level = .normal }
            panel.order(.above, relativeTo: Int(windowID))
        }
        updateMirror()
    }

    /// Vérifie que la coque est bien juste au-dessus du jeu (mode posé, jeu en arrière-plan).
    private func verifyOrdering() {
        guard panel.isVisible, settings.windowMode == .desktop, !gameIsFrontmost,
              let windowID = target?.windowID else { return }
        let above = WindowList.windows(option: [.optionOnScreenAboveWindow], relativeTo: windowID)
            .filter { $0.layer == 0 && $0.alpha > 0 }
        // La liste va du premier plan vers l'arrière : la dernière est celle juste au-dessus du jeu.
        if above.last?.number != CGWindowID(panel.windowNumber) || panel.level != .normal {
            updateOrdering()
        }
    }

    // MARK: - Copie vidéo (mode flottant)

    private func updateMirror() {
        guard settings.windowMode == .floating, panel.isVisible, GameMirror.hasPermission,
              let windowID = target?.windowID, let gameFrame else {
            if mirror.isRunning { mirror.stop() }
            return
        }
        let gameInView = gameFrame.offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY)
        mirror.layout(hole: geometry.holeRect, cornerRadius: geometry.holeCornerRadius, gameFrame: gameInView)
        let scale = ScreenGeometry.screen(containing: gameFrame.center)?.backingScaleFactor ?? 2
        mirror.start(windowID: windowID, pixelSize: CGSize(width: gameFrame.width * scale, height: gameFrame.height * scale))
        mirror.setVisible(!gameIsFrontmost)
    }

    var mirrorStatus: String {
        guard settings.windowMode == .floating else { return "inactive (mode posé)" }
        guard GameMirror.hasPermission else { return "autorisation « Enregistrement de l'écran » manquante" }
        if let error = mirror.lastError, !mirror.isRunning { return "erreur : \(error)" }
        return mirror.isRunning ? (mirror.isVisible ? "en cours, affichée" : "en cours, cachée (jeu au premier plan)") : "arrêtée"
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
        guard target != nil, let current = gameFrame else { return }
        isDragging = true
        clickFallback.isSuspended = true
        syncWorkItem?.cancel()
        var moved = current.offsetBy(dx: delta.width, dy: delta.height)
        // Le haut de la fenêtre du jeu ne doit pas passer sous la barre des menus.
        if let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation),
           moved.maxY > screen.visibleFrame.maxY {
            moved.origin.y = screen.visibleFrame.maxY - moved.height
        }
        let dx = moved.minX - current.minX
        let dy = moved.minY - current.minY
        gameFrame = moved
        panel.setFrameOrigin(CGPoint(x: panel.frame.minX + dx, y: panel.frame.minY + dy))
        if let target {
            mover.setFrame(ScreenGeometry.axRect(fromAppKit: moved), of: target.window, moveOnly: true)
        }
    }

    func shellMouseUp(didDrag: Bool) {
        guard didDrag else { return }
        clickFallback.isSuspended = false
        guard let target, let frame = gameFrame else {
            isDragging = false
            return
        }
        // Dernier déplacement, puis recalage sur la position réellement obtenue.
        mover.setFrame(ScreenGeometry.axRect(fromAppKit: frame), of: target.window, moveOnly: true) { [weak self] _ in
            guard let self else { return }
            self.isDragging = false
            self.syncToGame(force: true)
            self.updateOrdering()
        }
    }

    func shellReceivedClickInHole() {
        guard !settings.clickThroughFallback else { return }
        Log.warn("Clic reçu dans l'écran : la transparence ne laisse pas passer les clics, repli activé automatiquement")
        clickFallbackAutoEnabled = true
        settings.clickThroughFallback = true
        clickFallback.setEnabled(true)
        onStateChange?()
    }

    func shellReceivedFiles(_ urls: [URL]) {
        SkinImportFlow.importFiles(urls, controller: self)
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
        syncToGame(force: true)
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
        if snapshot.windowMode != previous.windowMode {
            Log.info("Mode : \(snapshot.windowMode.displayName)")
            if snapshot.windowMode == .floating && !GameMirror.hasPermission {
                GameMirror.requestPermission()
            }
        }
        if snapshot.shellChoice != previous.shellChoice || snapshot.titleBarAuto != previous.titleBarAuto
            || snapshot.titleBarManual != previous.titleBarManual || snapshot.overlap != previous.overlap {
            reloadArtwork()
        } else if snapshot.gameSize != previous.gameSize {
            placeGame(center: nil)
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
        if panel.isVisible && !isDragging && !mover.isBusy {
            syncToGame()                                        // filet de sécurité si une notification manque
            verifyOrdering()
            if settings.windowMode == .floating { updateMirror() }
        }
    }

    /// Appelé quand l'autorisation d'accessibilité vient d'être accordée.
    func accessibilityGranted() {
        refreshTarget()
        updateVisibility(forcePlacement: true)
    }
}
