import Foundation

/// Un skin installé dans ~/Library/Application Support/PokePad/Skins.
struct InstalledSkin {
    let id: String
    let name: String
    let folder: URL
    let representation: DeltaSkinRepresentation
    /// Console d'origine du skin (GBA, SNES, DS…), d'après gameTypeIdentifier.
    let system: String

    func makeArtwork() throws -> SkinArtwork {
        try SkinArtwork(skinID: id, name: name, folder: folder, representation: representation)
    }
}

/// Bibliothèque des skins importés.
enum SkinLibrary {
    private static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    }

    static var rootFolder: URL {
        applicationSupport.appendingPathComponent("PokePad", isDirectory: true)
            .appendingPathComponent("Skins", isDirectory: true)
    }

    /// Dossier d'avant la v0.11, quand l'app s'appelait ConsoleFrame.
    static var legacyFolder: URL {
        applicationSupport.appendingPathComponent("ConsoleFrame", isDirectory: true)
    }

    static func ensureRootFolder() {
        migrateLegacyFolder()
        try? FileManager.default.createDirectory(at: rootFolder, withIntermediateDirectories: true)
    }

    /// v0.11 : les skins rangés dans « ConsoleFrame » passent dans « PokePad » (une seule fois,
    /// et seulement si le nouveau dossier n'existe pas encore : rien n'est écrasé).
    static func migrateLegacyFolder() {
        let fm = FileManager.default
        let newFolder = rootFolder.deletingLastPathComponent()
        guard fm.fileExists(atPath: legacyFolder.path), !fm.fileExists(atPath: newFolder.path) else { return }
        do {
            try fm.moveItem(at: legacyFolder, to: newFolder)
            Log.info("Skins déplacés de \(legacyFolder.path) vers \(newFolder.path)")
        } catch {
            Log.error("Déplacement des skins impossible : \(error.localizedDescription)")
        }
    }

    /// Skins valides, triés par nom.
    static func installedSkins() -> [InstalledSkin] {
        ensureRootFolder()
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(at: rootFolder, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles]) else { return [] }
        var skins: [InstalledSkin] = []
        for folder in folders {
            do {
                skins.append(try load(folder: folder))
            } catch {
                Log.warn("Skin ignoré (\(folder.lastPathComponent)) : \(error.localizedDescription)")
            }
        }
        return skins.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func skin(id: String) -> InstalledSkin? {
        let folder = rootFolder.appendingPathComponent(id, isDirectory: true)
        return try? load(folder: folder)
    }

    static func load(folder: URL) throws -> InstalledSkin {
        let infoURL = folder.appendingPathComponent("info.json")
        guard let data = try? Data(contentsOf: infoURL) else { throw SkinError.missingInfoJSON }
        let info = try DeltaSkinInfo.parse(data)
        let representation = try info.landscapeRepresentation()
        return InstalledSkin(id: folder.lastPathComponent, name: info.name, folder: folder,
                             representation: representation, system: systemName(for: info.gameTypeIdentifier))
    }

    /// Nom court de la console d'un skin : « com.rileytestut.delta.game.gba » → « GBA ».
    static func systemName(for gameType: String) -> String {
        let last = gameType.split(separator: ".").last.map(String.init) ?? ""
        let names = ["gba": "GBA", "gbc": "GBC", "gb": "GB", "nes": "NES", "snes": "SNES", "n64": "N64",
                     "ds": "DS", "nds": "DS", "genesis": "Genesis", "ms": "Master System", "gg": "Game Gear",
                     "psx": "PS1", "ps1": "PS1"]
        if let name = names[last.lowercased()] { return name }
        return last.isEmpty ? "?" : last.uppercased()
    }

    static func remove(id: String) {
        let folder = rootFolder.appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Identifiant de dossier sûr à partir de l'identifiant du skin.
    static func folderName(for identifier: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let cleaned = String(identifier.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
            .trimmingCharacters(in: CharacterSet(charactersIn: "._"))
        return cleaned.isEmpty ? UUID().uuidString : String(cleaned.prefix(120))
    }
}

/// Import d'un fichier .deltaskin (archive zip) : décompression avec /usr/bin/ditto, validation, copie.
enum SkinImporter {
    static func importSkin(from source: URL) throws -> InstalledSkin {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("PokePad-import-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        try unzip(source, to: temp)
        try checkSafety(of: temp)

        guard let skinFolder = findInfoFolder(in: temp, depth: 3) else { throw SkinError.missingInfoJSON }
        guard let data = try? Data(contentsOf: skinFolder.appendingPathComponent("info.json")) else {
            throw SkinError.missingInfoJSON
        }
        let info = try DeltaSkinInfo.parse(data)
        let representation = try info.landscapeRepresentation()

        // Vérifie que l'image se charge avant d'installer.
        _ = try SkinArtwork(skinID: "validation", name: info.name, folder: skinFolder, representation: representation)

        SkinLibrary.ensureRootFolder()
        let id = SkinLibrary.folderName(for: info.identifier)
        let destination = SkinLibrary.rootFolder.appendingPathComponent(id, isDirectory: true)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.moveItem(at: skinFolder, to: destination)
        Log.info("Skin importé : \(info.name) → \(destination.path) [\(representation.path)]")
        return try SkinLibrary.load(folder: destination)
    }

    private static func unzip(_ source: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", source.path, destination.path]
        let errorPipe = Pipe()
        process.standardError = errorPipe
        process.standardOutput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw SkinError.unreadableArchive(error.localizedDescription)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw SkinError.unreadableArchive(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// Refuse les liens symboliques et tout ce qui sortirait du dossier temporaire.
    private static func checkSafety(of folder: URL) throws {
        let root = folder.resolvingSymlinksInPath().path
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey]) else { return }
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values?.isSymbolicLink == true { throw SkinError.unsafeArchive }
            if !url.resolvingSymlinksInPath().path.hasPrefix(root) { throw SkinError.unsafeArchive }
        }
    }

    private static func findInfoFolder(in folder: URL, depth: Int) -> URL? {
        let fm = FileManager.default
        if fm.fileExists(atPath: folder.appendingPathComponent("info.json").path) { return folder }
        guard depth > 0,
              let children = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                         options: [.skipsHiddenFiles]) else { return nil }
        for child in children where child.lastPathComponent != "__MACOSX" {
            let isDirectory = (try? child.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
            if isDirectory, let found = findInfoFolder(in: child, depth: depth - 1) { return found }
        }
        return nil
    }
}
