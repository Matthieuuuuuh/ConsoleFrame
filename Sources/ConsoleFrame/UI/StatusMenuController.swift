import AppKit
import ServiceManagement
import UniformTypeIdentifiers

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
        }
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    // MARK: - Construction du menu (à chaque ouverture, pour refléter l'état)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(disabled(statusLine()))
        if !AccessibilityPermission.isTrusted {
            menu.addItem(item("Ouvrir les réglages d'accessibilité…", #selector(openAccessibility)))
        }
        menu.addItem(.separator())

        let toggle = item("Afficher la console", #selector(toggleShell))
        toggle.state = settings.shellVisible ? .on : .off
        toggle.keyEquivalent = "c"
        toggle.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(toggle)

        // Taille
        let sizeMenu = NSMenu()
        for scale in [2, 3, 4] {
            let reference = ReferenceScreen.holeSize(scale: scale)
            let entry = item("×\(scale)  (écran \(Int(reference.width))×\(Int(reference.height)))", #selector(chooseScale(_:)))
            entry.tag = scale
            entry.state = settings.scale == scale ? .on : .off
            sizeMenu.addItem(entry)
        }
        menu.addItem(submenu("Taille", sizeMenu))

        // Coque
        let shellMenu = NSMenu()
        let choice = settings.shellChoice
        for color in ShellColor.allCases {
            let entry = item(color.displayName, #selector(chooseColor(_:)))
            entry.representedObject = color.rawValue
            entry.state = choice == .builtin(color) ? .on : .off
            shellMenu.addItem(entry)
        }
        let skins = SkinLibrary.installedSkins()
        if !skins.isEmpty {
            shellMenu.addItem(.separator())
            shellMenu.addItem(disabled("Skins importés"))
            for skin in skins {
                let entry = item(skin.name, #selector(chooseSkin(_:)))
                entry.representedObject = skin.id
                entry.state = choice == .skin(id: skin.id) ? .on : .off
                entry.toolTip = skin.representation.path
                shellMenu.addItem(entry)
            }
            if case .skin(let id) = choice, skins.contains(where: { $0.id == id }) {
                shellMenu.addItem(.separator())
                shellMenu.addItem(item("Supprimer le skin actif", #selector(deleteActiveSkin)))
            }
        }
        shellMenu.addItem(.separator())
        shellMenu.addItem(item("Afficher le dossier des skins", #selector(revealSkins)))
        menu.addItem(submenu("Coque", shellMenu))

        menu.addItem(item("Importer un skin…", #selector(importSkin)))
        menu.addItem(item("Replacer la console", #selector(recenter)))
        menu.addItem(.separator())

        let prefs = item("Préférences…", #selector(showPreferences))
        prefs.keyEquivalent = ","
        menu.addItem(prefs)

        let fallbackMenu = NSMenu()
        let clicks = item("Passage des clics par suivi de la souris", #selector(toggleClickFallback))
        clicks.state = settings.clickThroughFallback ? .on : .off
        fallbackMenu.addItem(clicks)
        let onTop = item("Garder la console toujours au premier plan", #selector(toggleOnTopFallback))
        onTop.state = settings.alwaysOnTopFallback ? .on : .off
        fallbackMenu.addItem(onTop)
        menu.addItem(submenu("Solutions de repli", fallbackMenu))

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

    @objc private func chooseScale(_ sender: NSMenuItem) {
        settings.scale = sender.tag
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
        let panel = NSOpenPanel()
        panel.title = "Importer un skin Delta"
        panel.prompt = "Importer"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        var types: [UTType] = [.zip]
        if let deltaskin = UTType(filenameExtension: "deltaskin") { types.insert(deltaskin, at: 0) }
        panel.allowedContentTypes = types
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let skin = try SkinImporter.importSkin(from: url)
            settings.shellChoice = .skin(id: skin.id)
            controller.reloadArtwork(keepHoleCenter: true)
        } catch {
            Log.error("Import du skin impossible : \(error.localizedDescription)")
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Impossible d'importer ce skin"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func recenter() {
        controller.recenter()
    }

    @objc private func showPreferences() {
        preferences.show()
    }

    @objc private func toggleClickFallback() {
        settings.clickThroughFallback.toggle()
    }

    @objc private func toggleOnTopFallback() {
        settings.alwaysOnTopFallback.toggle()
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
