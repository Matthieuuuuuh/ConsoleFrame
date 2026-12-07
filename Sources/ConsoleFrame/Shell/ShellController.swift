import AppKit

/// Cœur de l'app. Deux affichages :
/// - **mini console** (par défaut) : une petite console posée sur le bureau affiche une copie vidéo réduite
///   du jeu ; la vraie fenêtre de PokeMMO garde une taille confortable et attend rangée dans un coin de l'écran.
///   On joue au clavier (un clic sur la console met PokeMMO au premier plan).
/// - **grand écran** : la vraie fenêtre du jeu est dans la console (souris utilisable) ; la console la suit.
/// Aucune entrée n'est jamais envoyée au jeu : seule sa fenêtre est déplacée ou redimensionnée.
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
    /// Mini console : la vraie fenêtre est rangée dans un coin ; cadre obtenu (repère AppKit).
    private(set) var parkedGameFrame: CGRect?
    /// Vrai quand la coque doit être affichée (jeu trouvé, visible, sur ce bureau).
    private var isShown = false
    private var isDragging = false
    private var isResizing = false
    private var ignoreDefaultsChanges = false
    private var resizeAnchor: (point: CGPoint, fraction: CGPoint)?
    private var liveWidth: CGFloat = 0
    private var magnifyEndWork: DispatchWorkItem?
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
        mirror.onVisibilityChange = { [weak self] _ in
            self?.updateScreenState()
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
        if needsMirrorPermission {
            Log.warn("Copie du jeu sans autorisation d'enregistrement de l'écran : demande affichée")
            GameMirror.requestPermission()
        }
        refreshTarget()
        updateVisibility()
    }

    // MARK: - Géométrie

    var isMini: Bool { settings.consoleMode == .mini }

    /// La copie vidéo est nécessaire (mini console, ou mode flottant) mais pas autorisée.
    var needsMirrorPermission: Bool {
        (isMini || settings.windowMode == .floating) && !GameMirror.hasPermission
    }

    /// Hauteur de barre de titre utilisée (mesurée automatiquement ou réglée à la main).
    var effectiveTitleBar: CGFloat {
        settings.titleBarAuto ? TitleBar.standardHeight : settings.titleBarManual
    }

    /// Marges de la vraie fenêtre du jeu (barre de titre, bords).
    var clearance: Clearance {
        Clearance(titleBar: effectiveTitleBar, overlap: settings.overlap)
    }

    /// Marges à dessiner : aucune dans la mini console (la vraie fenêtre n'y est pas).
    private var drawingClearance: Clearance {
        isMini ? Clearance(titleBar: 0, overlap: 0) : clearance
    }

    /// Écran du jeu en coordonnées écran AppKit.
    var holeOnScreen: CGRect? {
        guard geometry.holeRect.width > 0 else { return nil }
        return geometry.holeRect.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY)
    }

    /// Zone où les clics doivent traverser la coque (aucune en mini console ou quand la copie est affichée).
    private var clickThroughHole: CGRect? {
        (isMini || mirror.isVisible) ? nil : holeOnScreen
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

    /// Recharge la coque (couleur, skin, réglages) et recale la console.
    func reloadArtwork() {
        artwork = makeArtwork(for: settings.shellChoice)
        shellView.clearance = drawingClearance
        shellView.artwork = artwork
        if isMini {
            layoutMini(force: true)
            parkedGameFrame = nil      // proportions de la nouvelle coque
            parkGame()
        } else if target != nil {
            placeGame(center: nil)
        } else {
            rebuildGeometry(holeSize: CGSize(width: 960, height: 640))
        }
        updateScreenState()
        Log.info("Coque : \(artwork.displayName)")
        onStateChange?()
    }

    private func rebuildGeometry(holeSize: CGSize) {
        geometry = artwork.geometry(holeSize: holeSize, clearance: drawingClearance)
        shellView.clearance = drawingClearance
        shellView.geometry = geometry
    }

    /// Lit le cadre réel du jeu ; en grand écran, recale la console dessus.
    func syncToGame(force: Bool = false) {
        guard let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        if !force, let gameFrame, gameFrame.isClose(to: frame, tolerance: 0.5) { return }
        gameFrame = frame
        if isMini {
            updateMirror()
            return
        }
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

    /// Taille de l'écran du jeu voulue en grand écran (selon le menu « Taille du jeu »).
    private func desiredHoleSize(current: CGSize, visible: CGRect) -> CGSize {
        let c = clearance
        switch settings.gameSize {
        case .follow:
            return current
        case .fit:
            return fittedHoleSize(in: visible)
        default:
            let width = settings.gameSize.width ?? current.width
            var size = CGSize(width: width, height: (width / artwork.preferredAspect).rounded())
            // La fenêtre du jeu doit tenir dans l'écran du Mac.
            let maxWidth = visible.width - 2 * c.overlap
            let maxHeight = visible.height - c.titleBar - 2 * c.overlap
            let shrink = min(1, maxWidth / size.width, maxHeight / size.height)
            if shrink < 1 {
                size = CGSize(width: (size.width * shrink).rounded(), height: (size.height * shrink).rounded())
            }
            return size
        }
    }

    /// Grand écran : déplace et/ou redimensionne la fenêtre du jeu (taille choisie, retour dans l'écran),
    /// puis recale la console sur le résultat réel.
    func placeGame(center requestedCenter: CGPoint?, on preferredScreen: NSScreen? = nil) {
        guard !isMini, let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        let c = clearance
        let currentHole = screenRect(forGameFrame: frame)
        var center = requestedCenter ?? currentHole.center
        let screen = preferredScreen ?? ScreenGeometry.screen(containing: center) ?? NSScreen.main
        let visible = screen?.visibleFrame ?? frame

        let holeSize = desiredHoleSize(current: currentHole.size, visible: visible)
        if settings.gameSize == .fit && requestedCenter == nil {
            // La console entière est centrée sur l'écran.
            let geo = artwork.geometry(holeSize: holeSize, clearance: c)
            center = CGPoint(x: visible.midX + geo.holeRect.midX - geo.canvasSize.width / 2,
                             y: visible.midY + geo.holeRect.midY - geo.canvasSize.height / 2)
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
            self.recordSizeResult(requested: desiredAX, actual: actual)
            self.syncToGame(force: true)
            self.updateOrdering()
        }
    }

    private func recordSizeResult(requested: CGRect, actual: CGRect?) {
        if let actual, abs(actual.width - requested.width) > 2 || abs(actual.height - requested.height) > 2 {
            lastSizeWarning = "demandé \(requested.size.shortDescription), obtenu \(actual.size.shortDescription)"
            Log.warn("Le jeu n'a pas accepté la taille demandée : \(lastSizeWarning ?? "")")
        } else {
            lastSizeWarning = nil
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
        guard !isMini, panel.isVisible,
              let screen = ScreenGeometry.screen(containing: panel.frame.center) else { return false }
        let console = panel.frame.insetBy(dx: Self.shadowAllowance, dy: Self.shadowAllowance)
        return !screen.visibleFrame.insetBy(dx: -1, dy: -1).contains(console)
    }

    // MARK: - Mini console

    private var miniScreen: NSScreen? {
        if let center = settings.miniCenter, let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
            return screen
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    /// Largeur par défaut : une console d'environ 1/8 de la surface de l'écran.
    private func defaultMiniWidth(for screen: NSScreen?) -> CGFloat {
        let frame = screen?.frame ?? CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let aspect = max(artwork.preferredAspect, 0.1)
        let sample = artwork.geometry(holeSize: CGSize(width: 300, height: 300 / aspect), clearance: drawingClearance).canvasSize
        let canvasAspect = sample.width / max(sample.height, 1)
        let area = frame.width * frame.height / 8
        return (area * canvasAspect).squareRoot().rounded()
    }

    private func miniWidth(for screen: NSScreen?) -> CGFloat {
        let visibleWidth = screen?.visibleFrame.width ?? 1728
        let stored = settings.miniWidth
        let width = stored > 0 ? stored : defaultMiniWidth(for: screen)
        return min(max(width, Self.minimumMiniWidth), visibleWidth + 2 * Self.shadowAllowance)
    }

    private static let minimumMiniWidth: CGFloat = 200

    /// Place la mini console (taille et position mémorisées, coin inférieur droit par défaut).
    private func layoutMini(force: Bool = false) {
        guard isMini else { return }
        let screen = miniScreen
        let width = miniWidth(for: screen)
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
        let dx = Self.shift(body.minX, body.maxX, body.minX, body.maxX, visible.minX, visible.maxX)
        let dy = Self.shift(body.minY, body.maxY, body.minY, body.maxY, visible.minY, visible.maxY)
        frame = frame.offsetBy(dx: dx, dy: dy)
        if !panel.frame.isClose(to: frame, tolerance: 0.25) {
            panel.setFrame(frame, display: true)
        }
        updateMirror()
    }

    /// Mini console : range la vraie fenêtre du jeu dans un coin de l'écran (presque entièrement hors de l'écran),
    /// à une taille où l'interface de PokeMMO s'affiche en entier.
    private func parkGame() {
        guard isMini, isShown, !isResizing, let target, let frameAX = AX.frame(target.window) else { return }
        let frame = ScreenGeometry.appKitRect(fromAX: frameAX)
        let screen = ScreenGeometry.screen(containing: panel.frame.center) ?? miniScreen
        guard let screen else { return }
        let current = screenRect(forGameFrame: frame).size
        let holeSize = desiredHoleSize(current: current, visible: screen.visibleFrame)
        let size = clearance.gameWindowFrame(forHole: CGRect(origin: .zero, size: holeSize)).size
        let desired = parkingFrame(size: size, on: screen)
        if let parkedGameFrame, parkedGameFrame.isClose(to: frame, tolerance: 2) {
            return   // déjà rangée (macOS a pu ajuster la position ou la taille : on ne lutte pas)
        }
        if desired.isClose(to: frame, tolerance: 1) {
            parkedGameFrame = frame
            return
        }
        let sizeUnchanged = abs(desired.width - frame.width) < 0.5 && abs(desired.height - frame.height) < 0.5
        let desiredAX = ScreenGeometry.axRect(fromAppKit: desired)
        Log.info("Jeu rangé dans le coin : \(desiredAX.shortDescription)")
        mover.setFrame(desiredAX, of: target.window, moveOnly: sizeUnchanged) { [weak self] actual in
            guard let self, self.isMini else { return }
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

    /// Ramène la fenêtre du jeu au milieu de l'écran (fin de la mini console, console masquée, fermeture de l'app).
    func restoreGameWindow() {
        guard parkedGameFrame != nil, let target, let frameAX = AX.frame(target.window) else { return }
        parkedGameFrame = nil
        let screen = ScreenGeometry.screen(containing: panel.frame.center) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        var frame = CGRect(center: visible.center, size: frameAX.size)
        if frame.maxY > visible.maxY { frame.origin.y = visible.maxY - frame.height }
        AX.setPosition(target.window, ScreenGeometry.axRect(fromAppKit: frame).origin)
        Log.info("Fenêtre du jeu ramenée au centre de l'écran")
    }

    /// Mini console → grand écran, ou l'inverse.
    private func applyConsoleMode() {
        shellView.clearance = drawingClearance
        if isMini {
            Log.info("Affichage : mini console")
            if !GameMirror.hasPermission { GameMirror.requestPermission() }
            layoutMini(force: true)
            parkGame()
        } else {
            Log.info("Affichage : grand écran")
            // Le grand écran s'ouvre sur l'écran de la mini console.
            let center = panel.frame.center
            parkedGameFrame = nil
            placeGame(center: settings.gameSize == .fit ? nil : center,
                      on: ScreenGeometry.screen(containing: center))
        }
        updateScreenState()
        updateOrdering()
    }

    /// « Replacer la console » : mini console au coin inférieur droit, grand écran recentré.
    func recenter() {
        guard target != nil else { return }
        if isMini {
            settings.miniCenter = nil
            layoutMini(force: true)
            parkedGameFrame = nil
            parkGame()
            return
        }
        let screen = ScreenGeometry.screen(containing: NSEvent.mouseLocation) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let offset = CGPoint(x: geometry.holeRect.midX - geometry.canvasSize.width / 2,
                             y: geometry.holeRect.midY - geometry.canvasSize.height / 2)
        placeGame(center: CGPoint(x: visible.midX + offset.x, y: visible.midY + offset.y))
    }

    /// Remet la mini console à sa taille automatique (environ 1/8 de l'écran).
    func resetMiniSize() {
        settings.miniWidth = 0
        if isMini { layoutMini(force: true) }
    }

    /// Écran de la console : trou transparent (grand écran) ou écran noir + copie vidéo (mini console).
    private func updateScreenState() {
        shellView.holeIsOpaque = isMini
        shellView.mirrorIsVisible = mirror.isVisible
        guard isMini else {
            shellView.holeMessage = nil
            return
        }
        if !GameMirror.hasPermission {
            shellView.holeMessage = "Pour voir le jeu ici, autorise ConsoleFrame dans\nRéglages Système › Confidentialité et sécurité ›\nEnregistrement de l'écran (clic ici), puis relance l'app."
        } else if target == nil {
            shellView.holeMessage = "En attente de \(settings.targetAppName)…"
        } else if let error = mirror.lastError, !mirror.isRunning {
            shellView.holeMessage = "Copie du jeu impossible :\n\(error)\nDouble-clic : grand écran"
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
        parkedGameFrame = nil
        lastSizeWarning = nil
        if let newTarget {
            Log.info("Jeu trouvé : \(newTarget.app.localizedName ?? "?") PID \(newTarget.pid), fenêtre \(newTarget.windowID.map { String($0) } ?? "?"), via \(newTarget.matchReason)")
            observer = GameWindowObserver(target: newTarget) { [weak self] event in
                self?.handle(event)
            }
            if !isMini { placeGame(center: nil) }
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

    /// Le jeu a bougé ou changé de taille : la console suit (grand écran) ou la copie s'adapte (mini).
    private func scheduleSync() {
        guard !isDragging, !isResizing else { return }
        syncWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isDragging, !self.isResizing, !self.mover.isBusy else { return }
                self.syncToGame()
            }
        }
        syncWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
    }

    // MARK: - Visibilité

    /// Raison pour laquelle la coque doit être masquée, ou nil si elle peut s'afficher.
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
            if isMini {
                layoutMini()
                parkGame()
                syncToGame(force: true)
            } else if !mover.isBusy {
                syncToGame(force: true)
            }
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
        guard isShown, let target else { return }
        if isMini {
            if settings.windowMode == .floating {
                if panel.level != .floating { panel.level = .floating }
                panel.orderFrontRegardless()
            } else {
                // Posée : fenêtre normale, elle passe devant quand on joue, derrière quand on clique ailleurs.
                if panel.level != .normal { panel.level = .normal }
                if !panel.isVisible || gameIsFrontmost { panel.orderFrontRegardless() }
            }
        } else if settings.windowMode == .floating || gameIsFrontmost || target.windowID == nil {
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

    /// Grand écran posé : vérifie que la coque est bien juste au-dessus du jeu.
    private func verifyOrdering() {
        guard !isMini, panel.isVisible, settings.windowMode == .desktop, !gameIsFrontmost,
              let windowID = target?.windowID else { return }
        let above = WindowList.windows(option: [.optionOnScreenAboveWindow], relativeTo: windowID)
            .filter { $0.layer == 0 && $0.alpha > 0 }
        // La liste va du premier plan vers l'arrière : la dernière est celle juste au-dessus du jeu.
        if above.last?.number != CGWindowID(panel.windowNumber) || panel.level != .normal {
            updateOrdering()
        }
    }

    // MARK: - Copie vidéo

    private func updateMirror() {
        let wanted = isMini || settings.windowMode == .floating
        guard wanted, isShown, panel.isVisible, GameMirror.hasPermission,
              let windowID = target?.windowID, let gameFrame else {
            if mirror.isRunning { mirror.stop() }
            updateScreenState()
            return
        }
        let backing = ScreenGeometry.screen(containing: panel.frame.center)?.backingScaleFactor ?? 2
        if isMini {
            // Copie réduite : l'écran du jeu (sans barre de titre ni bords) remplit l'écran de la console.
            let real = screenRect(forGameFrame: gameFrame)
            let hole = geometry.holeRect
            guard real.width > 1, real.height > 1 else { return }
            let s = min(hole.width / real.width, hole.height / real.height)
            let ox = hole.minX + (hole.width - real.width * s) / 2
            let oy = hole.minY + (hole.height - real.height * s) / 2
            let image = CGRect(x: ox - (real.minX - gameFrame.minX) * s,
                               y: oy - (real.minY - gameFrame.minY) * s,
                               width: gameFrame.width * s,
                               height: gameFrame.height * s)
            mirror.layout(hole: hole, cornerRadius: geometry.holeCornerRadius, gameFrame: image)
            mirror.start(windowID: windowID, pixelSize: CGSize(width: image.width * backing, height: image.height * backing))
            mirror.setVisible(true)
        } else {
            let gameInView = gameFrame.offsetBy(dx: -panel.frame.minX, dy: -panel.frame.minY)
            mirror.layout(hole: geometry.holeRect, cornerRadius: geometry.holeCornerRadius, gameFrame: gameInView)
            mirror.start(windowID: windowID, pixelSize: CGSize(width: gameFrame.width * backing, height: gameFrame.height * backing))
            mirror.setVisible(!gameIsFrontmost)
        }
        updateScreenState()
    }

    var mirrorStatus: String {
        guard isMini || settings.windowMode == .floating else { return "inactive (grand écran posé)" }
        guard GameMirror.hasPermission else { return "autorisation « Enregistrement de l'écran » manquante" }
        if let error = mirror.lastError, !mirror.isRunning { return "erreur : \(error)" }
        return mirror.isRunning ? (mirror.isVisible ? "en cours, affichée" : "en cours, cachée (jeu au premier plan)") : "arrêtée"
    }

    // MARK: - Souris sur la coque

    func shellMouseDown() {
        guard let target else { return }
        if isMini && !GameMirror.hasPermission {
            GameMirror.requestPermission()
            GameMirror.openSystemSettings()
        }
        if isMini && settings.windowMode == .desktop {
            panel.orderFrontRegardless()
        } else {
            // Niveau flottant d'abord, pour que le jeu ne repasse pas devant la coque.
            panel.level = .floating
            panel.orderFrontRegardless()
        }
        // Le jeu passe au premier plan : le clavier va directement à PokeMMO.
        AX.bringToFront(app: target.appElement, window: target.window)
        if !gameIsFrontmost {
            target.app.activate(options: [])
        }
    }

    func shellDragged(by delta: CGSize) {
        guard target != nil else { return }
        isDragging = true
        clickFallback.isSuspended = true
        syncWorkItem?.cancel()
        if isMini {
            panel.setFrameOrigin(CGPoint(x: panel.frame.minX + delta.width, y: panel.frame.minY + delta.height))
            return
        }
        guard let current = gameFrame else { return }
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
        if isMini {
            isDragging = false
            settings.miniCenter = panel.frame.center
            // Nouvel écran ? La fenêtre rangée suit dans le coin de cet écran.
            parkGame()
            updateMirror()
            return
        }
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

    func shellDoubleClicked() {
        settings.consoleMode = isMini ? .large : .mini
    }

    // MARK: - Redimensionnement (coin de la console ou pincement)

    func shellResizeBegan(anchor fraction: CGPoint) {
        guard isShown else { return }
        isResizing = true
        clickFallback.isSuspended = true
        syncWorkItem?.cancel()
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
            clickFallback.isSuspended = true
            syncWorkItem?.cancel()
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
        let maxWidth = visible.width + 2 * Self.shadowAllowance
        let width = min(max(requested, Self.minimumMiniWidth), maxWidth)
        if final {
            magnifyEndWork?.cancel()
            magnifyEndWork = nil
            resizeAnchor = nil
        }

        if isMini {
            rebuildGeometry(holeSize: artwork.holeSize(forCanvasWidth: width, clearance: drawingClearance))
            panel.setFrame(anchoredFrame(geometry.canvasSize, anchor), display: true)
            updateMirror()
            if final {
                isResizing = false
                clickFallback.isSuspended = false
                settings.miniWidth = panel.frame.width
                settings.miniCenter = panel.frame.center
            }
            return
        }

        // Grand écran : la vraie fenêtre du jeu change de taille (pas en dessous de 480 pt de large).
        guard let target else { return }
        var holeSize = artwork.holeSize(forCanvasWidth: width, clearance: clearance)
        if holeSize.width < 480 {
            holeSize = CGSize(width: 480, height: (480 * holeSize.height / max(holeSize.width, 1)).rounded())
        }
        rebuildGeometry(holeSize: holeSize)
        let frame = anchoredFrame(geometry.canvasSize, anchor)
        panel.setFrame(frame, display: true)
        let desired = clearance.gameWindowFrame(forHole: geometry.holeRect.offsetBy(dx: frame.minX, dy: frame.minY))
        gameFrame = desired
        let desiredAX = ScreenGeometry.axRect(fromAppKit: desired)
        mover.setFrame(desiredAX, of: target.window) { [weak self] actual in
            guard let self, final else { return }
            self.recordSizeResult(requested: desiredAX, actual: actual)
            self.isResizing = false
            self.clickFallback.isSuspended = false
            self.syncToGame(force: true)
            self.updateOrdering()
        }
        if final && settings.gameSize != .follow {
            // La taille choisie à la main est gardée : « Suivre la taille de PokeMMO ».
            ignoreDefaultsChanges = true
            settings.gameSize = .follow
            ignoreDefaultsChanges = false
            lastSnapshot = settings.snapshot
        }
    }

    private func anchoredFrame(_ size: CGSize, _ anchor: (point: CGPoint, fraction: CGPoint)) -> CGRect {
        CGRect(x: (anchor.point.x - anchor.fraction.x * size.width).rounded(),
               y: (anchor.point.y - anchor.fraction.y * size.height).rounded(),
               width: size.width, height: size.height)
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
        if isMini {
            layoutMini(force: true)
            parkedGameFrame = nil
            parkGame()
        } else {
            placeGame(center: nil)
        }
    }

    @objc private func defaultsChanged(_ note: Notification) {
        guard !ignoreDefaultsChanges else { return }
        let snapshot = settings.snapshot
        guard snapshot != lastSnapshot else { return }
        let previous = lastSnapshot
        lastSnapshot = snapshot

        if snapshot.targetAppName != previous.targetAppName {
            restoreGameWindow()
            setTarget(nil)
            refreshTarget()
        }
        if snapshot.clickThroughFallback != previous.clickThroughFallback {
            clickFallback.setEnabled(snapshot.clickThroughFallback)
            if !snapshot.clickThroughFallback { clickFallbackAutoEnabled = false }
        }
        if snapshot.windowMode != previous.windowMode {
            Log.info("Mode : \(snapshot.windowMode.displayName)")
            if needsMirrorPermission { GameMirror.requestPermission() }
        }
        if snapshot.consoleMode != previous.consoleMode {
            applyConsoleMode()
        } else if snapshot.shellChoice != previous.shellChoice || snapshot.titleBarAuto != previous.titleBarAuto
            || snapshot.titleBarManual != previous.titleBarManual || snapshot.overlap != previous.overlap {
            reloadArtwork()
        } else if snapshot.gameSize != previous.gameSize {
            if isMini {
                parkedGameFrame = nil
                parkGame()
            } else {
                placeGame(center: nil)
            }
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
            if isMini {
                parkGame()                                      // la fenêtre est-elle toujours rangée ?
            } else {
                verifyOrdering()
            }
            updateMirror()
        }
    }

    /// Appelé quand l'autorisation d'accessibilité vient d'être accordée.
    func accessibilityGranted() {
        refreshTarget()
        updateVisibility(forcePlacement: true)
    }
}
