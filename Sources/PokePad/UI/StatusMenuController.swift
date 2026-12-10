import AppKit
import ServiceManagement

/// Icône et menu de la barre des menus.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let controller: ShellController
    private let preferences = PreferencesWindowController()
    private let settings = AppSettings.shared

    init(controller: ShellController) {
        self.controller = controller
        super.init()
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "PokePad")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "PokePad"
            // Clic gauche : ouvrir / refermer la console (mode rangé) ; clic droit : le menu.
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        menu.delegate = self
        menu.autoenablesItems = false
        controller.onStateChange = { [weak self] in self?.refreshIcon() }
        controller.menuBarItemFrame = { [weak self] in self?.statusItem.button?.window?.frame }
        refreshIcon()
    }

    /// Mode rangé, jeu prêt : un clic gauche sur l'icône ouvre ou referme la console.
    private var clickOpensConsole: Bool {
        controller.isDrawerMode && settings.shellVisible && controller.gameAvailable
            && AccessibilityPermission.isTrusted && !controller.needsMirrorPermission
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let rightClick = event?.type == .rightMouseUp || event?.type == .rightMouseDown
        let modifiers = event?.modifierFlags ?? []
        let plainClick = !rightClick && !modifiers.contains(.control) && !modifiers.contains(.option)
        if plainClick && controller.drawerOpen {
            // Console ouverte : un clic la referme toujours, quel que soit l'état du jeu.
            Log.info("Clic sur l'icône : fermeture")
            controller.closeDrawer(restoreFocus: true)
        } else if plainClick && clickOpensConsole {
            Log.info("Clic sur l'icône : ouverture")
            controller.openDrawer()
        } else {
            if plainClick {
                Log.info("Clic sur l'icône : menu (jeu prêt \(controller.gameAvailable), autorisations \(AccessibilityPermission.isTrusted && !controller.needsMirrorPermission))")
            }
            showMenu()
        }
    }

    private func showMenu() {
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// Icône de PokeMMO en mode rangé (manette sinon), ou triangle d'alerte quand une autorisation manque.
    func refreshIcon() {
        guard let button = statusItem.button else { return }
        let missingAccess = !AccessibilityPermission.isTrusted || controller.needsMirrorPermission
        if !missingAccess, controller.isDrawerMode, settings.shellVisible, let icon = controller.gameIcon {
            let size = NSSize(width: 18, height: 18)
            button.image = NSImage(size: size, flipped: false) { rect in
                icon.draw(in: rect)
                return true
            }
            button.toolTip = clickOpensConsole
                ? "PokeMMO : clic pour ouvrir / refermer la console · clic droit : menu"
                : "PokePad : clic pour le menu"
        } else {
            let symbol = missingAccess ? "exclamationmark.triangle" : "gamecontroller"
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "PokePad")
            image?.isTemplate = true
            button.image = image
            button.toolTip = missingAccess ? "PokePad : autorisation manquante (ouvre le menu)" : "PokePad"
        }
        button.highlight(controller.drawerOpen)
    }

    // MARK: - Construction du menu (à chaque ouverture, pour refléter l'état)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        refreshIcon()

        menu.addItem(disabled(statusLine()))
        if !AccessibilityPermission.isTrusted {
            menu.addItem(item("Ouvrir les réglages d'accessibilité…", #selector(openAccessibility)))
        }
        if controller.needsMirrorPermission {
            menu.addItem(item("⚠︎ Autoriser l'enregistrement de l'écran…", #selector(openScreenRecording)))
        }
        menu.addItem(.separator())

        let drawerMode = controller.isDrawerMode
        if drawerMode {
            let open = item(controller.drawerOpen ? "Refermer la console" : "Ouvrir la console", #selector(toggleConsole))
            open.isEnabled = controller.gameAvailable || !settings.shellVisible
            menu.addItem(open)
            if controller.canLaunchGame {
                menu.addItem(item("Lancer \(settings.targetAppName)", #selector(launchGame)))
            }
        } else {
            let toggle = item("Afficher la console", #selector(toggleShell))
            toggle.state = settings.shellVisible ? .on : .off
            menu.addItem(toggle)
        }

        let peek = item(controller.isPeeking ? "Ranger la vraie fenêtre du jeu" : "Montrer la vraie fenêtre (pour la souris)",
                        #selector(togglePeek))
        peek.isEnabled = controller.gameAvailable
        menu.addItem(peek)
        if drawerMode {
            menu.addItem(disabled("Clic sur l'icône PokeMMO de la barre des menus : ouvrir / refermer"))
            menu.addItem(disabled("Clic à côté de la console : elle se referme · clic droit sur l'icône : ce menu"))
        }
        menu.addItem(disabled("Double-clic sur la console : montrer / ranger la vraie fenêtre"))
        if drawerMode {
            // Taille de la console : la place qu'elle prend sur l'écran du Mac.
            let consoleSizeMenu = NSMenu()
            let current = settings.consoleSize
            for size in ConsoleSize.allCases {
                let entry: NSMenuItem
                if size == .custom {
                    entry = disabled("Sur mesure (coin tiré à la main)")
                } else {
                    entry = item(size.displayName, #selector(chooseConsoleSize(_:)))
                    entry.representedObject = size.rawValue
                }
                entry.state = current == size ? .on : .off
                consoleSizeMenu.addItem(entry)
            }
            consoleSizeMenu.addItem(.separator())
            consoleSizeMenu.addItem(disabled("La place que prend la console sur ton écran."))
            consoleSizeMenu.addItem(disabled("Sur mesure : tire un coin de la console, ou pince le trackpad."))
            consoleSizeMenu.addItem(disabled("Le jeu grandit ou rapetisse avec la console."))
            menu.addItem(submenu("Taille de la console", consoleSizeMenu))
            let pause = item("Pause : rendre la fenêtre du jeu", #selector(toggleShell))
            pause.state = settings.shellVisible ? .off : .on
            menu.addItem(pause)
        } else {
            menu.addItem(disabled("Taille : tire un coin de la console ou pince le trackpad dessus"))
            menu.addItem(item("Taille par défaut (1/8 de l'écran)", #selector(resetConsoleSize)))
        }
        menu.addItem(.separator())

        // Mode de fenêtre
        let modeMenu = NSMenu()
        for mode in WindowMode.allCases {
            let entry = item(mode.displayName, #selector(chooseMode(_:)))
            entry.representedObject = mode.rawValue
            entry.state = settings.windowMode == mode ? .on : .off
            modeMenu.addItem(entry)
        }
        modeMenu.addItem(.separator())
        modeMenu.addItem(disabled("Rangée en haut : l'icône de la barre des menus l'ouvre, un clic à côté la referme."))
        modeMenu.addItem(disabled("Flottante : reste devant tes apps, le jeu continue de s'y afficher."))
        modeMenu.addItem(disabled("Posée : se range derrière les apps comme une fenêtre normale."))
        menu.addItem(submenu("Position", modeMenu))

        // Zoom du jeu : la taille de ce qu'affiche PokeMMO dans la console.
        let zoomMenu = NSMenu()
        let gameSize = settings.gameSize
        for choice in GameSize.zoomChoices {
            let entry = item(choice.name, #selector(chooseSize(_:)))
            entry.representedObject = choice.size.rawValue
            entry.state = gameSize == choice.size ? .on : .off
            zoomMenu.addItem(entry)
        }
        if !GameSize.zoomChoices.contains(where: { $0.size == gameSize }) {
            let other = disabled("Réglage précis : \(gameSize.displayName)")
            other.state = .on
            zoomMenu.addItem(other)
        }
        zoomMenu.addItem(.separator())
        zoomMenu.addItem(disabled("Grossit tout ce qu'affiche PokeMMO (texte, menus, personnages)"))
        zoomMenu.addItem(disabled("sans changer la taille de la console."))
        zoomMenu.addItem(disabled("Réglage précis : Préférences."))
        menu.addItem(submenu("Zoom du jeu", zoomMenu))

        // Coque : skins de la communauté d'abord, coques intégrées en secours
        let shellMenu = NSMenu()
        let choice = settings.shellChoice
        let skins = SkinLibrary.installedSkins()
        shellMenu.addItem(disabled("Skins importés"))
        if skins.isEmpty {
            shellMenu.addItem(disabled("Aucun pour l'instant : voir « Trouver des skins »"))
        }
        for skin in skins {
            let entry = item("\(skin.name)  —  \(skin.system)", #selector(chooseSkin(_:)))
            entry.representedObject = skin.id
            entry.state = choice == .skin(id: skin.id) ? .on : .off
            entry.toolTip = "Représentation utilisée : \(skin.representation.path)"
            shellMenu.addItem(entry)
        }
        shellMenu.addItem(item("Importer des skins…", #selector(importSkin)))
        if case .skin(let id) = choice, skins.contains(where: { $0.id == id }) {
            shellMenu.addItem(item("Supprimer le skin actif", #selector(deleteActiveSkin)))
        }
        shellMenu.addItem(item("Afficher le dossier des skins", #selector(revealSkins)))
        shellMenu.addItem(.separator())
        shellMenu.addItem(disabled("Coques intégrées"))
        for color in ShellColor.allCases {
            let entry = item(color.displayName, #selector(chooseColor(_:)))
            entry.representedObject = color.rawValue
            entry.state = choice == .builtin(color) ? .on : .off
            shellMenu.addItem(entry)
        }
        menu.addItem(submenu("Coque", shellMenu))

        let findMenu = NSMenu()
        for (index, source) in SkinImportFlow.sources.enumerated() {
            let entry = item(source.title, #selector(openSkinSource(_:)))
            entry.tag = index
            findMenu.addItem(entry)
        }
        findMenu.addItem(.separator())
        findMenu.addItem(disabled("Télécharge un fichier .deltaskin, puis double-clique dessus"))
        findMenu.addItem(disabled("ou glisse-le sur la console."))
        menu.addItem(submenu("Trouver des skins", findMenu))

        if !drawerMode {
            menu.addItem(item("Replacer la console", #selector(recenter)))
        }
        menu.addItem(.separator())

        let prefs = item("Préférences…", #selector(showPreferences))
        prefs.keyEquivalent = ","
        menu.addItem(prefs)
        menu.addItem(item("Diagnostic (copier dans le presse-papiers)", #selector(copyDiagnostics)))

        let login = item("Ouvrir au démarrage", #selector(toggleLaunchAtLogin))
        let loginStatus = SMAppService.mainApp.status
        login.state = loginStatus == .enabled ? .on : (loginStatus == .requiresApproval ? .mixed : .off)
        menu.addItem(login)

        menu.addItem(.separator())
        let quit = item("Quitter PokePad", #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func statusLine() -> String {
        if !AccessibilityPermission.isTrusted { return "⚠︎ Autorisation d'accessibilité requise" }
        guard let target = controller.target else { return "\(settings.targetAppName) : introuvable" }
        let name = target.app.localizedName ?? settings.targetAppName
        if controller.isDrawerMode && controller.gameAvailable {
            return "\(name) : " + (controller.drawerOpen ? "console ouverte" : "prêt (clic sur l'icône pour jouer)")
        }
        if controller.panelIsVisible { return "\(name) : dans la console" }
        return "\(name) : détecté — console masquée (\(controller.lastHiddenReason))"
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func submenu(_ title: String, _ submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    // MARK: - Actions

    @objc func toggleShell() {
        settings.shellVisible.toggle()
        Log.info("Console \(settings.shellVisible ? "affichée" : "masquée") par l'utilisateur")
    }

    @objc private func openAccessibility() {
        AccessibilityPermission.request()
        AccessibilityPermission.openSystemSettings()
    }

    @objc private func openScreenRecording() {
        GameMirror.requestPermission()
        GameMirror.openSystemSettings()
    }

    @objc private func chooseMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = WindowMode(rawValue: raw) else { return }
        settings.windowMode = mode
    }

    @objc private func chooseSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = GameSize(rawValue: raw) else { return }
        settings.gameSize = size
    }

    @objc func togglePeek() {
        controller.togglePeek()
    }

    @objc private func toggleConsole() {
        controller.toggleConsole()
    }

    @objc private func launchGame() {
        controller.launchGame()
    }

    @objc private func chooseConsoleSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = ConsoleSize(rawValue: raw) else { return }
        controller.setConsoleSize(size)
    }

    @objc private func resetConsoleSize() {
        controller.resetConsoleSize()
    }

    @objc private func openSkinSource(_ sender: NSMenuItem) {
        guard SkinImportFlow.sources.indices.contains(sender.tag),
              let url = URL(string: SkinImportFlow.sources[sender.tag].url) else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func chooseColor(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let color = ShellColor(rawValue: raw) else { return }
        settings.shellChoice = .builtin(color)
    }

    @objc private func chooseSkin(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        settings.shellChoice = .skin(id: id)
    }

    @objc private func deleteActiveSkin() {
        guard case .skin(let id) = settings.shellChoice else { return }
        settings.shellChoice = .builtin(.violet)
        SkinLibrary.remove(id: id)
        Log.info("Skin supprimé : \(id)")
    }

    @objc private func revealSkins() {
        SkinLibrary.ensureRootFolder()
        NSWorkspace.shared.activateFileViewerSelecting([SkinLibrary.rootFolder])
    }

    @objc private func importSkin() {
        SkinImportFlow.chooseAndImport(controller: controller)
    }

    @objc private func recenter() {
        controller.recenter()
    }

    @objc private func showPreferences() {
        preferences.show()
    }

    @objc private func copyDiagnostics() {
        let report = Diagnostics.report(controller: controller)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        let alert = NSAlert()
        alert.messageText = "Diagnostic copié"
        alert.informativeText = "Le rapport (\(report.split(separator: "\n").count) lignes) est dans le presse-papiers. Colle-le dans ta réponse."
        NSApp.activate()
        alert.runModal()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            Log.error("Ouverture au démarrage : \(error.localizedDescription)")
            let alert = NSAlert()
            alert.messageText = "Impossible de modifier l'ouverture au démarrage"
            alert.informativeText = error.localizedDescription + "\n\nAstuce : place PokePad dans le dossier Applications."
            NSApp.activate()
            alert.runModal()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
