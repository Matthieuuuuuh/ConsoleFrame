import AppKit
import ServiceManagement

/// Rapport texte copié dans le presse-papiers : apps et fenêtres détectées, autorisation, réglages, état.
@MainActor
enum Diagnostics {
    static func report(controller: ShellController) -> String {
        var lines: [String] = []
        func add(_ line: String = "") { lines.append(line) }
        let settings = AppSettings.shared
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let commit = bundle.object(forInfoDictionaryKey: "PokePadGitCommit") as? String ?? "?"

        add("=== PokéPad — diagnostic ===")
        add("Date : \(ISO8601DateFormatter().string(from: Date()))")
        add("Version : \(version) (build \(build), commit \(commit))")
        add("macOS : \(ProcessInfo.processInfo.operatingSystemVersionString)")
        #if arch(arm64)
        add("Architecture : arm64")
        #else
        add("Architecture : x86_64")
        #endif
        add("Chemin de l'app : \(bundle.bundlePath)")
        add("Identifiant : \(bundle.bundleIdentifier ?? "?")")
        add("Dossier des skins : \(SkinLibrary.rootFolder.path)")
        let iconPath = bundle.bundleURL.appendingPathComponent("Contents/Resources/AppIcon.icns").path
        let iconBytes = (try? FileManager.default.attributesOfItem(atPath: iconPath))?[.size] as? Int
        add("Icône de l'app : \(iconBytes.map { "présente (\($0 / 1024) Ko)" } ?? "ABSENTE")")
        let installed = "/Applications/PokéPad.app"
        if FileManager.default.fileExists(atPath: installed) {
            let installedVersion = Bundle(path: installed)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
            add("Copie dans /Applications : version \(installedVersion)\(installed == bundle.bundlePath ? " (c'est celle-ci)" : "")")
        } else {
            add("Copie dans /Applications : aucune")
        }
        add("Autorisation d'accessibilité : \(AccessibilityPermission.isTrusted ? "ACCORDÉE" : "REFUSÉE")")
        add("Ouvrir au démarrage : \(loginItemStatus())")

        add()
        add("--- Réglages ---")
        add("Mini console : largeur \(settings.miniWidth > 0 ? "\(settings.miniWidth) pt" : "auto (1/8 de l'écran)"), centre \(settings.miniCenter?.shortDescription ?? "coin inférieur droit")")
        add("Position : \(settings.windowMode.displayName)")
        add("Console rangée en haut : \(controller.drawerDescription)")
        add("Zoom du jeu : \(settings.gameSize.zoomName) (\(settings.gameSize.displayName))")
        add("Taille de la console : \(settings.consoleSize.displayName)\(settings.drawerWidth > 0 ? ", sur mesure \(settings.drawerWidth) pt" : "")")
        add("Coque : \(settings.shellChoice.storage) → \(controller.artwork.displayName)")
        let titleBarMode = settings.titleBarAuto ? "auto" : "manuelle"
        add("Barre de titre : \(controller.effectiveTitleBar) pt (\(titleBarMode) ; mesurée \(TitleBar.standardHeight) pt, manuelle \(settings.titleBarManual) pt)")
        add("Recouvrement : \(settings.overlap) pt")
        add("Autorisation Enregistrement de l'écran : \(GameMirror.hasPermission ? "ACCORDÉE" : "non accordée")")
        add("Console affichée (réglage) : \(settings.shellVisible ? "oui" : "non")")
        add("App cible : « \(settings.targetAppName) »")

        add()
        add("--- Écrans (repère AppKit) ---")
        for (index, screen) in NSScreen.screens.enumerated() {
            add("#\(index) \(screen.localizedName) frame \(screen.frame.shortDescription) visible \(screen.visibleFrame.shortDescription) échelle \(screen.backingScaleFactor)")
        }

        add()
        add("--- Console ---")
        let hiddenNote = controller.panelIsVisible ? "" : " — " + controller.lastHiddenReason
        add("Visible : \(controller.panelIsVisible ? "oui" : "non")\(hiddenNote)")
        add("Fenêtre n° \(controller.panelWindowNumber), niveau \(controller.panelLevelDescription)")
        add("Cadre (AppKit) : \(controller.panelFrame.shortDescription)")
        add("Géométrie : toile \(controller.geometry.canvasSize.shortDescription), trou local \(controller.geometry.holeRect.shortDescription)")
        if let hole = controller.holeOnScreen {
            add("Trou à l'écran (AppKit) : \(hole.shortDescription)")
            add("Trou à l'écran (AX) : \(ScreenGeometry.axRect(fromAppKit: hole).shortDescription)")
        }
        if let gameFrame = controller.gameFrame {
            add("Fenêtre du jeu suivie (AppKit) : \(gameFrame.shortDescription)")
            add("Fenêtre du jeu suivie (AX) : \(ScreenGeometry.axRect(fromAppKit: gameFrame).shortDescription)")
        }
        add("Refus de taille : \(controller.lastSizeWarning ?? "aucun")")
        add("Jeu rangé dans le coin (AppKit) : \(controller.parkedGameFrame?.shortDescription ?? "non")")
        add("Vraie fenêtre montrée pour la souris : \(controller.isPeeking ? "oui" : "non")")
        add("Copie vidéo : \(controller.mirrorStatus)")

        add()
        add("--- Jeu ---")
        if let target = controller.target {
            describe(target: target, into: &lines)
        } else {
            add("Aucune fenêtre trouvée pour « \(settings.targetAppName) ».")
        }

        add()
        add("--- Candidats (nom / bundle / chemin, puis repli java) ---")
        let candidates = GameWindowLocator.candidates(named: settings.targetAppName)
        if candidates.isEmpty { add("aucun") }
        for candidate in candidates {
            add("PID \(candidate.app.processIdentifier) « \(candidate.app.localizedName ?? "?") » [\(candidate.reason)]")
            if AccessibilityPermission.isTrusted {
                let appElement = AXUIElementCreateApplication(candidate.app.processIdentifier)
                for window in AX.elements(appElement, kAXWindowsAttribute) {
                    add("    fenêtre AX « \(AX.string(window, kAXTitleAttribute) ?? "") » \(AX.string(window, kAXSubroleAttribute) ?? "") \(AX.frame(window)?.shortDescription ?? "?") n° \(AX.windowID(window).map { String($0) } ?? "?")")
                }
            }
        }

        add()
        add("--- Applications ---")
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular || GameWindowLocator.isJava($0)
        }
        for app in apps.sorted(by: { $0.processIdentifier < $1.processIdentifier }) {
            add("PID \(app.processIdentifier) « \(app.localizedName ?? "?") » bundle \(app.bundleIdentifier ?? "—") exe \(app.executableURL?.path ?? "—")\(app.isActive ? " [ACTIVE]" : "")\(app.isHidden ? " [masquée]" : "")")
        }

        add()
        add("--- Fenêtres à l'écran, du premier plan vers l'arrière (CGWindowList, calque 0) ---")
        let gameID = controller.target?.windowID
        for info in WindowList.windows(option: [.optionOnScreenOnly, .excludeDesktopElements]) where info.layer == 0 {
            var marker = ""
            if info.number == CGWindowID(controller.panelWindowNumber) { marker = "  ← CONSOLE" }
            if let gameID, info.number == gameID { marker = "  ← JEU" }
            let title = info.name.map { " titre « " + $0 + " »" } ?? ""
            let alpha = String(format: "%.2f", info.alpha)
            add("n° \(info.number) PID \(info.ownerPID) « \(info.ownerName) »\(title) \(info.bounds.shortDescription) alpha \(alpha)\(marker)")
        }
        if let gameID, let info = WindowList.info(for: gameID), !info.isOnscreen {
            add("Fenêtre du jeu n° \(gameID) : hors écran (réduite ou sur un autre bureau)")
        }

        add()
        add("--- Journal récent ---")
        lines.append(contentsOf: Log.recent())
        add("=== fin ===")
        return lines.joined(separator: "\n")
    }

    private static func describe(target: GameTarget, into lines: inout [String]) {
        let app = target.app
        let window = target.window
        lines.append("App : « \(app.localizedName ?? "?") » PID \(target.pid) bundle \(app.bundleIdentifier ?? "—")")
        lines.append("Exécutable : \(app.executableURL?.path ?? "—")")
        lines.append("Reconnue par : \(target.matchReason)")
        lines.append("Fenêtre n° \(target.windowID.map { String($0) } ?? "inconnu")")
        lines.append("Titre AX : « \(AX.string(window, kAXTitleAttribute) ?? "") », rôle \(AX.string(window, kAXRoleAttribute) ?? "?") / \(AX.string(window, kAXSubroleAttribute) ?? "?")")
        let frame = AX.frame(window)
        lines.append("Cadre AX : \(frame?.shortDescription ?? "?")")
        lines.append("Réduite : \(AX.bool(window, kAXMinimizedAttribute).map { $0 ? "oui" : "non" } ?? "?"), plein écran : \(AX.bool(window, AX.fullScreenAttribute).map { $0 ? "oui" : "non" } ?? "?"), app au premier plan : \(app.isActive ? "oui" : "non")")
        if let id = target.windowID, let info = WindowList.info(for: id) {
            lines.append("CGWindowList : \(info.bounds.shortDescription), à l'écran : \(info.isOnscreen ? "oui" : "non"), calque \(info.layer)")
        }
        // Enfants de la fenêtre : permet d'estimer la vraie hauteur de la barre de titre.
        let children = AX.elements(window, kAXChildrenAttribute)
        lines.append("Éléments enfants (\(children.count)) :")
        var estimatedTitleBar: CGFloat?
        for child in children.prefix(30) {
            let role = AX.string(child, kAXRoleAttribute) ?? "?"
            let subrole = AX.string(child, kAXSubroleAttribute) ?? ""
            let childFrame = AX.frame(child)
            lines.append("    \(role) \(subrole) \(childFrame?.shortDescription ?? "?")")
            if let frame, let childFrame, abs(childFrame.width - frame.width) < 2,
               childFrame.height < frame.height, childFrame.maxY >= frame.maxY - 2 {
                estimatedTitleBar = childFrame.minY - frame.minY
            }
        }
        if let estimatedTitleBar {
            lines.append("Barre de titre estimée : \(String(format: "%.1f", estimatedTitleBar)) pt")
        }
    }

    static func loginItemStatus() -> String {
        switch SMAppService.mainApp.status {
        case .enabled: return "activé"
        case .notRegistered: return "désactivé"
        case .requiresApproval: return "en attente d'approbation (Réglages Système › Ouverture)"
        case .notFound: return "introuvable"
        @unknown default: return "inconnu"
        }
    }
}
