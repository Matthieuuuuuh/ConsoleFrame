import AppKit

/// Cœur de l'app : la **mini console**.
/// Une petite console posée sur le bureau affiche une copie vidéo réduite du jeu. La vraie fenêtre de PokeMMO
/// garde une taille où son interface s'affiche en entier et attend rangée dans un coin de l'écran.
/// On joue au clavier (un clic sur la console met PokeMMO au premier plan). Pour la souris, la vraie fenêtre
/// peut être montrée au centre de l'écran le temps de cliquer, puis elle se range.
/// Aucune entrée n'est jamais envoyée au jeu : seule sa fenêtre est déplacée ou redimensionnée.
@MainActor
final class ShellController: NSObject, ShellViewDelegate {
    private let settings: AppSettings
    private let panel: ShellPanel
    private let shellView: ShellView
    private let mover = GameWindowMover()
    let mirror: GameMirror

    private(set) var target: GameTarget?
    private var observer: GameWindowObserver?
    private(set) var artwork: ShellArtwork = DefaultShellArtwork(color: .violet)
    private(set) var geometry: ShellGeometry
    private var lastSnapshot: AppSettings.Snapshot

    /// Dernier cadre connu de la fenêtre du jeu (repère AppKit).
    private(set) var gameFrame: CGRect?
    private(set) var lastHiddenReason = "démarrage"
    private(set) var lastSizeWarning: String?
    /// Cadre obtenu quand la vraie fenêtre est rangée dans le coin (repère AppKit), nil sinon.
    private(set) var parkedGameFrame: CGRect?
    /// La vraie fenêtre est montrée au centre de l'écran (pour se servir de la souris).
    private(set) var isPeeking = false
    /// Vrai quand la console doit être affichée (jeu trouvé, visible, sur ce bureau).
    private var isShown = false
    private var isDragging = false
    private var isResizing = false
    private var resizeAnchor: (point: CGPoint, fraction: CGPoint)?
    private var liveWidth: CGFloat = 0
    private var magnifyEndWork: DispatchWorkItem?
    private var tickCount = 0
    private var syncWorkItem: DispatchWorkItem?
    private var timer: Timer?

    /// Appelé quand l'état change (pour rafraîchir l'icône du menu).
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
        shellView.holeIsOpaque = true
        shellView.installMirrorLayer(mirror.containerLayer)
        mirror.onVisibilityChange = { [weak self] _ in
            self?.updateScreenState()
        }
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

        if needsMirrorPermission {
            Log.warn("Autorisation d'enregistrement de l'écran manquante : demande affichée")
            GameMirror.requestPermission()
        }
        refreshTarget()
        updateVisibility()
    }

    // MARK: - Géométrie

    /// La copie vidéo du jeu n'est pas autorisée.
    var needsMirrorPermission: Bool { !GameMirror.hasPermission }

    /// Hauteur de barre de titre de la vraie fenêtre (mesurée automatiquement ou réglée à la main).
    var effectiveTitleBar: CGFloat {
        settings.titleBarAuto ? TitleBar.standardHeight : settings.titleBarManual
    }

    /// Marges de la vraie fenêtre du jeu (barre de titre, bords), retirées de la copie.
    var clearance: Clearance {
        Clearance(titleBar: effectiveTitleBar, overlap: settings.overlap)
    }

    /// La console ne contient pas de vraie fenêtre : aucune marge à cacher.
    private let drawingClearance = Clearance(titleBar: 0, overlap: 0)

    /// Écran de la console en coordonnées écran AppKit.
    var holeOnScreen: CGRect? {
        guard geometry.holeRect.width > 0 else { return nil }
        return geometry.holeRect.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
    }

    var panelFrame: CGRect { panel.frame }
    var panelWindowNumber: Int { panel.windowNumber }
    var panelIsVisible: Bool { panel.isVisible }
    var panelLevelDescription: String {
        panel.level == .floating ? "flottant" : (panel.level == .normal ? "normal" : "\(panel.level.rawValue)")
    }

    /// Partie utile d'une fenêtre de jeu (le contenu, moins la barre de titre et les bords).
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

    /// Recharge la coque (couleur, skin) et recale la console et la vraie fenêtre (proportions de l'écran).
    func reloadArtwork() {
        artwork = makeArtwork(for: settings.shellChoice)
        shellView.clearance = drawingClearance
        shellView.artwork = artwork
        layoutConsole(force: true)
        parkedGameFrame = nil
        parkGame()
        updateScreenState()
        Log.info("Coque : \(artwork.displayName)")
        onStateChange?()
    }

    private func rebuildGeometry(holeSize: CGSize) {
        geometry = artwork.geometry(holeSize: holeSize, clearance: drawingClearance)
        shellView.clearance = drawingClearance
        shellView.geometry = geometry
    }

    /// Lit le cadre réel de la fenêtre du jeu et met la copie à jour.
    func syncToGame(force: Bool = false) {
        guard let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        if !force, let gameFrame, gameFrame.isClose(to: frame, tolerance: 0.5) { return }
        gameFrame = frame
        updateMirror()
    }

    // MARK: - Taille et rangement de la vraie fenêtre

    /// Partie utile voulue pour la vraie fenêtre (menu « Résolution du jeu »), aux proportions de l'écran de la coque.
    private func desiredHoleSize(current: CGSize, visible: CGRect) -> CGSize {
        let c = clearance
        let aspect = max(artwork.preferredAspect, 0.1)
        let maxWidth = visible.width - 2 * c.overlap
        let maxHeight = visible.height - c.titleBar - 2 * c.overlap
        var size: CGSize
        switch settings.gameSize {
        case .follow:
            return current
        case .fit:
            let width = min(maxWidth, maxHeight * aspect)
            size = CGSize(width: width, height: width / aspect)
        default:
            let width = settings.gameSize.width ?? current.width
            size = CGSize(width: width, height: width / aspect)
        }
        // La fenêtre doit pouvoir s'afficher en entier quand on la montre.
        let shrink = min(1, maxWidth / size.width, maxHeight / size.height)
        return CGSize(width: (size.width * shrink).rounded(), height: (size.height * shrink).rounded())
    }

    private func recordSizeResult(requested: CGRect, actual: CGRect?) {
        if let actual, abs(actual.width - requested.width) > 2 || abs(actual.height - requested.height) > 2 {
            lastSizeWarning = "demandé \(requested.size.shortDescription), obtenu \(actual.size.shortDescription)"
            Log.warn("Le jeu n'a pas accepté la taille demandée : \(lastSizeWarning ?? "")")
        } else {
            lastSizeWarning = nil
        }
    }

    /// Écran de travail : celui de la console.
    private var consoleScreen: NSScreen? {
        ScreenGeometry.screen(containing: panel.frame.center) ?? miniScreen
    }

    /// Range la vraie fenêtre du jeu dans un coin de l'écran (presque entièrement hors de l'écran),
    /// à la résolution choisie.
    private func parkGame() {
        guard isShown, !isPeeking, !isResizing, let target, let frameAX = AX.frame(target.window),
              let screen = consoleScreen else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        if let parkedGameFrame, parkedGameFrame.isClose(to: frame, tolerance: 2) {
            return   // déjà rangée (macOS a pu ajuster la position ou la taille : on ne lutte pas)
        }
        let holeSize = desiredHoleSize(current: screenRect(forGameFrame: frame).size, visible: screen.visibleFrame)
        let size = clearance.gameWindowFrame(forHole: CGRect(origin: .zero, size: holeSize)).size
        let desired = parkingFrame(size: size, on: screen)
        if desired.isClose(to: frame, tolerance: 1) {
            parkedGameFrame = frame
            return
        }
        let sizeUnchanged = abs(desired.width - frame.width) < 0.5 && abs(desired.height - frame.height) < 0.5
        let desiredAX = ScreenGeometry.axRect(fromAppKit: desired)
        Log.info("Jeu rangé dans le coin : \(desiredAX.shortDescription)")
        parkedGameFrame = desired   // provisoire (précisé à la fin du déplacement) : permet de ramener le jeu si on quitte entre-temps
        mover.setFrame(desiredAX, of: target.window, moveOnly: sizeUnchanged) { [weak self] actual in
            guard let self, !self.isPeeking else { return }
            self.recordSizeResult(requested: desiredAX, actual: actual)
            if let actual { self.parkedGameFrame = ScreenGeometry.appKitRect(fromAX: actual) }
            self.syncToGame(force: true)
        }
    }

    /// Coin où ranger la fenêtre : 1 point reste visible (macOS garde ainsi le jeu actif et sa capture possible).
    private func parkingFrame(size: CGSize, on screen: NSScreen) -> CGRect {
        let f = screen.frame
        let candidates = [
            CGRect(x: f.maxX - 1, y: f.minY + 1 - size.height, width: size.width, height: size.height),   // bas droite
            CGRect(x: f.minX + 1 - size.width, y: f.minY + 1 - size.height, width: size.width, height: size.height), // bas gauche
        ]
        let others = NSScreen.screens.filter { $0 != screen }.map(\.frame)
        for candidate in candidates where !others.contains(where: { $0.intersects(candidate.insetBy(dx: 2, dy: 2)) }) {
            return candidate
        }
        return candidates[0]
    }

    /// Cadre de la vraie fenêtre montrée : au centre de l'écran de la console.
    private func centeredGameFrame(size: CGSize) -> CGRect? {
        guard let visible = consoleScreen?.visibleFrame else { return nil }
        var frame = CGRect(center: visible.center, size: size)
        if frame.maxY > visible.maxY { frame.origin.y = visible.maxY - frame.height }
        return CGRect(x: frame.minX.rounded(), y: frame.minY.rounded(), width: frame.width, height: frame.height)
    }

    /// Ramène la vraie fenêtre au milieu de l'écran (console masquée, fermeture de l'app).
    func restoreGameWindow() {
        isPeeking = false
        guard parkedGameFrame != nil, let target, let frameAX = AX.frame(target.window),
              let frame = centeredGameFrame(size: frameAX.size) else { return }
        parkedGameFrame = nil
        AX.setPosition(target.window, ScreenGeometry.axRect(fromAppKit: frame).origin)
        Log.info("Fenêtre du jeu ramenée au centre de l'écran")
    }

    // MARK: - Vraie fenêtre montrée (souris)

    /// Montre la vraie fenêtre au centre de l'écran, ou la range si elle est déjà montrée.
    func togglePeek() {
        isPeeking ? endPeek() : beginPeek()
    }

    func beginPeek() {
        guard isShown, !isPeeking, let target, let frameAX = AX.frame(target.window),
              let frame = centeredGameFrame(size: frameAX.size) else { return }
        isPeeking = true
        parkedGameFrame = nil
        Log.info("Vraie fenêtre montrée (souris)")
        mover.setFrame(ScreenGeometry.axRect(fromAppKit: frame), of: target.window, moveOnly: true) { [weak self] _ in
            self?.syncToGame(force: true)
        }
        AX.bringToFront(app: target.appElement, window: target.window)
        if !gameIsFrontmost { target.app.activate(options: []) }
        updateOrdering()
        updateScreenState()
        onStateChange?()
    }

    func endPeek() {
        guard isPeeking else { return }
        isPeeking = false
        Log.info("Vraie fenêtre rangée")
        parkGame()
        updateOrdering()
        updateScreenState()
        onStateChange?()
    }

    // MARK: - Console

    private var miniScreen: NSScreen? {
        if let center = settings.miniCenter, let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    /// Largeur par défaut : une console d'environ 1/8 de la surface de l'écran.
    private func defaultConsoleWidth(for screen: NSScreen?) -> CGFloat {
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let aspect = max(artwork.preferredAspect, 0.1)
        let sample = artwork.geometry(holeSize: CGSize(width: 300, height: 300 / aspect), clearance: drawingClearance).canvasSize
        let canvasAspect = sample.width / max(sample.height, 1)
        let area = frame.width * frame.height / 8
        return (area * canvasAspect).squareRoot().rounded()
    }

    private func consoleWidth(for screen: NSScreen?) -> CGFloat {
        let visibleWidth = screen?.visibleFrame.width ?? 1728
        let stored = settings.miniWidth
        let width = stored > 0 ? stored : defaultConsoleWidth(for: screen)
        return min(max(width, Self.minimumWidth), visibleWidth + 2 * Self.shadowAllowance)
    }

    private static let minimumWidth: CGFloat = 200
    /// Marge d'ombre tolérée hors de l'écran.
    private static let shadowAllowance: CGFloat = 20

    /// Décalage sur un axe pour faire rentrer [a, b] dans [lower, upper] (si possible).
    private static func shift(_ a: CGFloat, _ b: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        guard b - a <= upper - lower else { return 0 }
        if a < lower { return lower - a }
        if b > upper { return upper - b }
        return 0
    }

    /// Place la console (taille et position mémorisées, coin inférieur droit par défaut).
    private func layoutConsole(force: Bool = false) {
        let screen = miniScreen
        let width = consoleWidth(for: screen)
        let holeSize = artwork.holeSize(forCanvasWidth: width, clearance: drawingClearance)
        if force || abs(geometry.holeRect.width - holeSize.width) > 0.5 || abs(geometry.holeRect.height - holeSize.height) > 0.5 {
            rebuildGeometry(holeSize: holeSize)
        }
        let canvas = geometry.canvasSize
        let visible = screen?.visibleFrame ?? CGRect(origin: .zero, size: canvas)
        let center = settings.miniCenter ?? CGPoint(x: visible.maxX - canvas.width / 2 + 8,
                                                    y: visible.minY + canvas.height / 2 - 8)
        var frame = CGRect(center: center, size: canvas)
        // Ramène la console dans l'écran si elle en sort (écran débranché, changement de résolution…).
        let body = frame.insetBy(dx: Self.shadowAllowance, dy: Self.shadowAllowance)
        frame = frame.offsetBy(dx: Self.shift(body.minX, body.maxX, visible.minX, visible.maxX),
                               dy: Self.shift(body.minY, body.maxY, visible.minY, visible.maxY))
        if !panel.frame.isClose(to: frame, tolerance: 0.25) {
            panel.setFrame(frame, display: true)
        }
        updateMirror()
    }

    /// « Replacer la console » : retour au coin inférieur droit de l'écran.
    func recenter() {
        settings.miniCenter = nil
        layoutConsole(force: true)
        parkedGameFrame = nil
        parkGame()
    }

    /// Remet la console à sa taille automatique (environ 1/8 de l'écran).
    func resetMiniSize() {
        settings.miniWidth = 0
        layoutConsole(force: true)
    }

    /// Message affiché dans l'écran tant que la copie du jeu n'est pas là.
    private func updateScreenState() {
        shellView.mirrorIsVisible = mirror.isVisible
        if !GameMirror.hasPermission {
            shellView.holeMessage = "Pour voir le jeu ici, autorise ConsoleFrame dans\nRéglages Système › Confidentialité et sécurité ›\nEnregistrement de l'écran (clic ici), puis relance l'app."
        } else if target == nil {
            shellView.holeMessage = "En attente de \(settings.targetAppName)…"
        } else if let error = mirror.lastError, !mirror.isRunning {
            shellView.holeMessage = "Copie du jeu impossible :\n\(error)"
        } else {
            shellView.holeMessage = "Chargement du jeu…"
        }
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
        mirror.stop()
        target = newTarget
        gameFrame = nil
        parkedGameFrame = nil
        isPeeking = false
        lastSizeWarning = nil
        if let newTarget {
            Log.info("Jeu trouvé : \(newTarget.app.localizedName ?? "?") PID \(newTarget.pid), fenêtre \(newTarget.windowID.map { String($0) } ?? "?"), via \(newTarget.matchReason)")
            observer = GameWindowObserver(target: newTarget) { [weak self] event in
                self?.handle(event)
            }
        }
        updateVisibility(forcePlacement: true)
        updateScreenState()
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

    /// La vraie fenêtre a bougé ou changé de taille : la copie s'adapte.
    private func scheduleSync() {
        syncWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.mover.isBusy else { return }
                self.syncToGame()
            }
        }
        syncWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: item)
    }

    // MARK: - Visibilité

    /// Raison pour laquelle la console doit être masquée, ou nil si elle peut s'afficher.
    private func hiddenReason() -> String? {
        if !settings.shellVisible { return Self.userHiddenReason }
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

    private static let userHiddenReason = "masquée par l'utilisateur"

    func updateVisibility(forcePlacement: Bool = false) {
        if let reason = hiddenReason() {
            isShown = false
            if panel.isVisible { panel.orderOut(nil) }
            if mirror.isRunning { mirror.stop() }
            // Console masquée à la main : le jeu ne doit pas rester caché dans un coin.
            if reason == Self.userHiddenReason { restoreGameWindow() }
            if reason != lastHiddenReason {
                Log.info("Console masquée : \(reason)")
                lastHiddenReason = reason
                onStateChange?()
            }
            return
        }
        let wasVisible = panel.isVisible
        isShown = true
        if !wasVisible || forcePlacement {
            if !wasVisible {
                Log.info("Console affichée")
                lastHiddenReason = ""
            }
            layoutConsole()
            parkGame()
            syncToGame(force: true)
            updateOrdering()
            updateScreenState()
            onStateChange?()
        }
    }

    // MARK: - Ordre des fenêtres

    private var gameIsFrontmost: Bool {
        guard let target else { return false }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid
    }

    func updateOrdering() {
        guard isShown else { return }
        if settings.windowMode == .floating && !isPeeking {
            if panel.level != .floating { panel.level = .floating }
            panel.orderFrontRegardless()
        } else {
            // Posée : fenêtre normale, elle passe devant quand on joue, derrière quand on clique ailleurs.
            // Flottante pendant que la vraie fenêtre est montrée : la console ne doit pas la cacher.
            if panel.level != .normal { panel.level = .normal }
            if !panel.isVisible || (gameIsFrontmost && !isPeeking) { panel.orderFrontRegardless() }
        }
        updateMirror()
    }

    // MARK: - Copie vidéo

    private func updateMirror() {
        guard isShown, panel.isVisible, GameMirror.hasPermission,
              let windowID = target?.windowID, let gameFrame else {
            if mirror.isRunning { mirror.stop() }
            updateScreenState()
            return
        }
        // Copie réduite : la partie utile du jeu (sans barre de titre ni bords) remplit l'écran de la console.
        let real = screenRect(forGameFrame: gameFrame)
        let hole = geometry.holeRect
        guard real.width > 1, real.height > 1, hole.width > 1 else { return }
        let s = min(hole.width / real.width, hole.height / real.height)
        let ox = hole.minX + (hole.width - real.width * s) / 2
        let oy = hole.minY + (hole.height - real.height * s) / 2
        let image = CGRect(x: ox - (real.minX - gameFrame.minX) * s,
                           y: oy - (real.minY - gameFrame.minY) * s,
                           width: gameFrame.width * s,
                           height: gameFrame.height * s)
        let backing = consoleScreen?.backingScaleFactor ?? 2
        mirror.layout(hole: hole, cornerRadius: geometry.holeCornerRadius, gameFrame: image)
        mirror.start(windowID: windowID, pixelSize: CGSize(width: image.width * backing, height: image.height * backing))
        mirror.setVisible(true)
        updateScreenState()
    }

    var mirrorStatus: String {
        guard GameMirror.hasPermission else { return "autorisation « Enregistrement de l'écran » manquante" }
        if let error = mirror.lastError, !mirror.isRunning { return "erreur : \(error)" }
        return mirror.isRunning ? (mirror.isVisible ? "en cours, affichée" : "en cours, en attente d'image") : "arrêtée"
    }

    // MARK: - Souris sur la console

    func shellMouseDown() {
        guard let target else { return }
        if !GameMirror.hasPermission {
            GameMirror.requestPermission()
            GameMirror.openSystemSettings()
        }
        if settings.windowMode == .floating && !isPeeking && panel.level != .floating { panel.level = .floating }
        panel.orderFrontRegardless()
        // Le jeu passe au premier plan : le clavier va directement à PokeMMO.
        AX.bringToFront(app: target.appElement, window: target.window)
        if !gameIsFrontmost {
            target.app.activate(options: [])
        }
    }

    func shellDragged(by delta: CGSize) {
        isDragging = true
        panel.setFrameOrigin(CGPoint(x: panel.frame.minX + delta.width, y: panel.frame.minY + delta.height))
    }

    func shellMouseUp(didDrag: Bool) {
        guard didDrag else { return }
        isDragging = false
        settings.miniCenter = panel.frame.center
        // Nouvel écran ? La vraie fenêtre est rangée dans le coin de cet écran.
        if parkedGameFrame.map({ ScreenGeometry.screen(containing: $0.center) != consoleScreen }) ?? false {
            parkedGameFrame = nil
        }
        parkGame()
        updateMirror()
    }

    func shellDoubleClicked() {
        togglePeek()
    }

    // MARK: - Redimensionnement (coin de la console ou pincement)

    func shellResizeBegan(anchor fraction: CGPoint) {
        guard isShown else { return }
        isResizing = true
        let frame = panel.frame
        resizeAnchor = (CGPoint(x: frame.minX + fraction.x * frame.width, y: frame.minY + fraction.y * frame.height), fraction)
        liveWidth = frame.width
    }

    func shellResized(toMouse point: CGPoint, final: Bool) {
        guard let anchor = resizeAnchor else { return }
        let aspect = geometry.canvasSize.width / max(geometry.canvasSize.height, 1)
        let width = max(abs(point.x - anchor.point.x), abs(point.y - anchor.point.y) * aspect)
        applyConsoleWidth(width, anchor: anchor, final: final)
    }

    func shellMagnified(by magnification: CGFloat, final: Bool) {
        guard isShown else { return }
        if resizeAnchor == nil {
            isResizing = true
            let frame = panel.frame
            resizeAnchor = (frame.center, CGPoint(x: 0.5, y: 0.5))
            liveWidth = frame.width
        }
        guard let anchor = resizeAnchor else { return }
        liveWidth *= 1 + magnification
        // Filet de sécurité si la fin du geste n'arrive pas.
        magnifyEndWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let anchor = self.resizeAnchor else { return }
                self.applyConsoleWidth(self.liveWidth, anchor: anchor, final: true)
            }
        }
        magnifyEndWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        applyConsoleWidth(liveWidth, anchor: anchor, final: final)
    }

    /// Nouvelle largeur de console, le point d'ancrage restant fixe à l'écran.
    private func applyConsoleWidth(_ requested: CGFloat, anchor: (point: CGPoint, fraction: CGPoint), final: Bool) {
        let screen = ScreenGeometry.screen(containing: anchor.point) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? panel.frame
        let width = min(max(requested, Self.minimumWidth), visible.width + 2 * Self.shadowAllowance)
        rebuildGeometry(holeSize: artwork.holeSize(forCanvasWidth: width, clearance: drawingClearance))
        let size = geometry.canvasSize
        let frame = CGRect(x: (anchor.point.x - anchor.fraction.x * size.width).rounded(),
                           y: (anchor.point.y - anchor.fraction.y * size.height).rounded(),
                           width: size.width, height: size.height)
        panel.setFrame(frame, display: true)
        updateMirror()
        guard final else { return }
        magnifyEndWork?.cancel()
        magnifyEndWork = nil
        resizeAnchor = nil
        isResizing = false
        settings.miniWidth = frame.width
        settings.miniCenter = frame.center
    }

    func shellReceivedFiles(_ urls: [URL]) {
        SkinImportFlow.importFiles(urls, controller: self)
    }

    // MARK: - Événements système

    @objc private func workspaceAppActivated(_ note: Notification) {
        // Vraie fenêtre montrée : elle se range dès qu'on passe à une autre app.
        if isPeeking, let target,
           let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
           app.processIdentifier != target.pid,
           app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            endPeek()
        }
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
        layoutConsole(force: true)
        parkedGameFrame = nil
        parkGame()
    }

    @objc private func defaultsChanged(_ note: Notification) {
        let snapshot = settings.snapshot
        guard snapshot != lastSnapshot else { return }
        let previous = lastSnapshot
        lastSnapshot = snapshot

        if snapshot.targetAppName != previous.targetAppName {
            restoreGameWindow()
            setTarget(nil)
            refreshTarget()
        }
        if snapshot.windowMode != previous.windowMode {
            Log.info("Position : \(snapshot.windowMode.displayName)")
        }
        if snapshot.shellChoice != previous.shellChoice || snapshot.titleBarAuto != previous.titleBarAuto
            || snapshot.titleBarManual != previous.titleBarManual || snapshot.overlap != previous.overlap {
            reloadArtwork()
        } else if snapshot.gameSize != previous.gameSize {
            parkedGameFrame = nil
            parkGame()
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
        if panel.isVisible && !isDragging && !isResizing && !mover.isBusy {
            syncToGame()                                        // filet de sécurité si une notification manque
            parkGame()                                          // la vraie fenêtre est-elle toujours rangée ?
            updateMirror()
        }
    }

    /// Appelé quand l'autorisation d'accessibilité vient d'être accordée.
    func accessibilityGranted() {
        refreshTarget()
        updateVisibility(forcePlacement: true)
    }
}
