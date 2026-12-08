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
            let image = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "ConsoleFrame")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "ConsoleFrame"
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
        if clickOpensConsole && !rightClick && !modifiers.contains(.control) && !modifiers.contains(.option) {
            controller.toggleDrawer()
        } else {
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
                ? "PokeMMO : clic pour ouvrir / refermer la console (⌃⌥⌘C) · clic droit : menu"
                : "ConsoleFrame : clic pour le menu"
        } else {
            let symbol = missingAccess ? "exclamationmark.triangle" : "gamecontroller"
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "ConsoleFrame")
            image?.isTemplate = true
            button.image = image
            button.toolTip = missingAccess ? "ConsoleFrame : autorisation manquante (ouvre le menu)" : "ConsoleFrame"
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
            let open = item(controller.drawerOpen ? "Refermer la console" : "Ouvrir la console", #selector(hotKeyToggle))
            open.keyEquivalent = "c"
            open.keyEquivalentModifierMask = [.control, .option, .command]
            open.isEnabled = controller.gameAvailable || !settings.shellVisible
            menu.addItem(open)
            if controller.canLaunchGame {
                menu.addItem(item("Lancer \(settings.targetAppName)", #selector(launchGame)))
            }
        } else {
            let toggle = item("Afficher la console", #selector(toggleShell))
            toggle.state = settings.shellVisible ? .on : .off
            toggle.keyEquivalent = "c"
            toggle.keyEquivalentModifierMask = [.control, .option, .command]
            menu.addItem(toggle)
        }

        let peek = item(controller.isPeeking ? "Ranger la vraie fenêtre du jeu" : "Montrer la vraie fenêtre (pour la souris)",
                        #selector(togglePeek))
        peek.keyEquivalent = "p"
        peek.keyEquivalentModifierMask = [.control, .option, .command]
        peek.isEnabled = controller.gameAvailable
        menu.addItem(peek)
        if drawerMode {
            menu.addItem(disabled("Clic sur l'icône PokeMMO de la barre des menus : ouvrir / refermer"))
            menu.addItem(disabled("Clic à côté de la console : elle se referme · clic droit sur l'icône : ce menu"))
        }
        menu.addItem(disabled("Double-clic sur la console : montrer / ranger la vraie fenêtre"))
        if drawerMode {
            let consoleSizeMenu = NSMenu()
            let fraction = controller.drawerSizeFraction
            let auto = item("Automatique (texte lisible)", #selector(resetConsoleSize))
            auto.state = fraction == nil ? .on : .off
            consoleSizeMenu.addItem(auto)
            for (index, preset) in ShellController.drawerSizePresets.enumerated() {
                let entry = item(preset.name, #selector(chooseDrawerSize(_:)))
                entry.tag = index
                if let fraction, abs(fraction - preset.fraction) < 0.02 { entry.state = .on }
                consoleSizeMenu.addItem(entry)
            }
            consoleSizeMenu.addItem(.separator())
            consoleSizeMenu.addItem(disabled("Ou tire un coin de la console, ou pince le trackpad dessus."))
            consoleSizeMenu.addItem(disabled("Texte trop petit ? Baisse la « Résolution du jeu » (880 ou 800 pt)."))
            menu.addItem(submenu("Taille de la console", consoleSizeMenu))
            let tabItem = item("Onglet sous la barre des menus", #selector(toggleTab))
            tabItem.state = settings.showTab ? .on : .off
            menu.addItem(tabItem)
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
        modeMenu.addItem(disabled("Rangée en haut : un onglet ouvre la console, un clic à côté la referme."))
        modeMenu.addItem(disabled("Flottante : reste devant tes apps, le jeu continue de s'y afficher."))
        modeMenu.addItem(disabled("Posée : se range derrière les apps comme une fenêtre normale."))
        menu.addItem(submenu("Position", modeMenu))

        // Taille de l'écran du jeu
        let sizeMenu = NSMenu()
        for size in GameSize.allCases {
            let entry = item(size.displayName, #selector(chooseSize(_:)))
            entry.representedObject = size.rawValue
            entry.state = settings.gameSize == size ? .on : .off
            sizeMenu.addItem(entry)
            if size == .fit { sizeMenu.addItem(.separator()) }
        }
        if let frame = controller.gameFrame {
            sizeMenu.addItem(.separator())
            sizeMenu.addItem(disabled("Fenêtre PokeMMO actuelle : \(Int(frame.width))×\(Int(frame.height)) pt"))
        }
        sizeMenu.addItem(.separator())
        sizeMenu.addItem(disabled("Taille de la vraie fenêtre de PokeMMO, copiée dans la console."))
        sizeMenu.addItem(disabled("Plus elle est petite, plus le texte du jeu est gros dans la console"))
        sizeMenu.addItem(disabled("(sous 800 pt, PokeMMO coupe son interface)."))
        menu.addItem(submenu("Résolution du jeu", sizeMenu))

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
        } else if settings.showTab {
            menu.addItem(item("Remettre l'onglet au milieu", #selector(recenter)))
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
        let quit = item("Quitter ConsoleFrame", #selector(quit))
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

    @objc private func hotKeyToggle() {
        controller.hotKeyToggle()
    }

    @objc private func launchGame() {
        controller.launchGame()
    }

    @objc private func toggleTab() {
        settings.showTab.toggle()
    }

    @objc private func chooseDrawerSize(_ sender: NSMenuItem) {
        let presets = ShellController.drawerSizePresets
        guard presets.indices.contains(sender.tag) else { return }
        controller.setDrawerSize(fraction: presets[sender.tag].fraction)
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
            alert.informativeText = error.localizedDescription + "\n\nAstuce : place ConsoleFrame.app dans le dossier Applications."
            NSApp.activate()
            alert.runModal()
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
