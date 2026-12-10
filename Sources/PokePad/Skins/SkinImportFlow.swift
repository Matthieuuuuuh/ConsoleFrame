import AppKit
import UniformTypeIdentifiers

/// Import de skins depuis le menu, un glisser-déposer sur la console ou un double-clic dans le Finder.
@MainActor
enum SkinImportFlow {
    /// Où trouver des skins Delta faits par la communauté (pages externes, ouvertes dans le navigateur).
    static let sources: [(title: String, url: String)] = [
        ("Galerie de skins de la communauté (Delta Docs)", "https://noah978.gitbook.io/delta-docs/skins"),
        ("Skins publiés sur GitHub (delta-skins)", "https://github.com/delta-skins"),
        ("Communauté r/deltaskins (Reddit)", "https://www.reddit.com/r/deltaskins/"),
        ("Aide officielle de Delta sur les skins", "https://faq.deltaemulator.com/using-delta/controller-skins"),
        ("Rechercher « deltaskin GBA landscape » sur le web", "https://duckduckgo.com/?q=deltaskin+GBA+landscape"),
    ]

    static var deltaskinType: UTType? { UTType(filenameExtension: "deltaskin") }

    static func isImportable(_ url: URL) -> Bool {
        ["deltaskin", "zip"].contains(url.pathExtension.lowercased())
    }

    /// Fenêtre de choix de fichiers (plusieurs à la fois).
    static func chooseAndImport(controller: ShellController) {
        let panel = NSOpenPanel()
        panel.title = "Importer des skins Delta"
        panel.message = "Choisis un ou plusieurs fichiers .deltaskin (les skins en mode paysage sont utilisés)."
        panel.prompt = "Importer"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        var types: [UTType] = [.zip]
        if let deltaskin = deltaskinType { types.insert(deltaskin, at: 0) }
        panel.allowedContentTypes = types
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        importFiles(panel.urls, controller: controller)
    }

    /// Importe les fichiers donnés et met le dernier skin valide sur la console.
    static func importFiles(_ urls: [URL], controller: ShellController) {
        let files = urls.filter(isImportable)
        guard !files.isEmpty else { return }
        var imported: [InstalledSkin] = []
        var failures: [String] = []
        for url in files {
            do {
                imported.append(try SkinImporter.importSkin(from: url))
            } catch {
                Log.error("Import de \(url.lastPathComponent) impossible : \(error.localizedDescription)")
                failures.append("• \(url.lastPathComponent) : \(error.localizedDescription)")
            }
        }
        if let last = imported.last {
            let settings = AppSettings.shared
            if settings.shellChoice == .skin(id: last.id) {
                controller.reloadArtwork()          // même skin réimporté : on recharge l'image
            } else {
                settings.shellChoice = .skin(id: last.id)
            }
        }
        guard !failures.isEmpty else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = imported.isEmpty ? "Impossible d'importer ce skin" : "Certains skins n'ont pas pu être importés"
        alert.informativeText = failures.joined(separator: "\n")
        NSApp.activate()
        alert.runModal()
    }
}
