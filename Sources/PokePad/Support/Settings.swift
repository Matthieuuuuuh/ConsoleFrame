import Foundation
import CoreGraphics

/// Couleurs de la coque dessinée en code.
enum ShellColor: String, CaseIterable {
    case violet, gris, noir, fume

    var displayName: String {
        switch self {
        case .violet: return "Violet"
        case .gris: return "Gris"
        case .noir: return "Noir"
        case .fume: return "Transparent fumé"
        }
    }
}

/// Coque choisie : une coque intégrée (couleur) ou un skin Delta importé.
enum ShellChoice: Equatable {
    case builtin(ShellColor)
    case skin(id: String)

    init(storage: String) {
        if storage.hasPrefix("skin:") {
            self = .skin(id: String(storage.dropFirst("skin:".count)))
        } else if storage.hasPrefix("builtin:"),
                  let color = ShellColor(rawValue: String(storage.dropFirst("builtin:".count))) {
            self = .builtin(color)
        } else {
            self = .builtin(.violet)
        }
    }

    var storage: String {
        switch self {
        case .builtin(let color): return "builtin:" + color.rawValue
        case .skin(let id): return "skin:" + id
        }
    }
}

/// Zoom du jeu = résolution de la vraie fenêtre du jeu (largeur de sa partie utile). Plus elle est petite,
/// plus tout ce qu'affiche PokeMMO paraît gros dans la console ; trop petite (720 pt), PokeMMO coupe son interface.
enum GameSize: String, CaseIterable {
    /// La fenêtre de PokeMMO garde sa taille (rien n'est redimensionné).
    case follow
    /// La plus grande fenêtre qui tient sur l'écran du Mac.
    case fit
    case w800 = "800"
    case w880 = "880"
    case w960 = "960"
    case w1080 = "1080"
    case w1200 = "1200"
    case w1440 = "1440"

    /// Largeur imposée à l'écran du jeu, ou nil pour suivre PokeMMO.
    var width: CGFloat? {
        switch self {
        case .follow, .fit: return nil
        default: return CGFloat(Double(rawValue) ?? 0)
        }
    }

    /// Vrai si PokePad redimensionne la fenêtre du jeu.
    var resizesGame: Bool { self != .follow }

    /// Les trois zooms du menu (les autres valeurs sont dans les Préférences).
    static let zoomChoices: [(size: GameSize, name: String)] = [
        (.w800, "Grand : texte et personnages plus gros"),
        (.w960, "Normal (conseillé)"),
        (.w1200, "Petit : plus de place, texte plus petit"),
    ]

    /// Nom simple pour le menu et le diagnostic.
    var zoomName: String {
        switch self {
        case .w800: return "grand"
        case .w960: return "normal"
        case .w1200: return "petit"
        default: return "réglage précis"
        }
    }

    var displayName: String {
        switch self {
        case .follow: return "Ne pas toucher à la fenêtre de PokeMMO"
        case .fit: return "Fenêtre la plus grande possible (tout est tout petit)"
        case .w800: return "800 pt : zoom grand"
        case .w960: return "960 pt : zoom normal (conseillé)"
        case .w1200: return "1200 pt : zoom petit"
        default: return "\(Int(width ?? 0)) pt"
        }
    }
}

/// Taille de la console ouverte depuis la barre des menus.
enum ConsoleSize: String, CaseIterable {
    case small, medium, large
    /// Taille choisie en tirant un coin de la console (ou en pinçant le trackpad).
    case custom

    /// Part de la largeur de l'écran occupée par la console (nil : sur mesure).
    var screenFraction: CGFloat? {
        switch self {
        case .small: return 0.5
        case .medium: return 0.65
        case .large: return 0.85
        case .custom: return nil
        }
    }

    var displayName: String {
        switch self {
        case .small: return "Petite"
        case .medium: return "Moyenne"
        case .large: return "Grande"
        case .custom: return "Sur mesure"
        }
    }
}

/// Comportement de la console par rapport aux autres fenêtres.
enum WindowMode: String, CaseIterable {
    /// Rangée en haut de l'écran : l'icône de la barre des menus ouvre la console, un clic à côté la referme.
    case drawer
    /// Posée sur le bureau comme un widget : passe derrière les apps quand on clique ailleurs.
    case desktop
    /// Flottante au-dessus de toutes les apps (comme l'Aide-mémoire).
    case floating

    var displayName: String {
        switch self {
        case .drawer: return "Rangée en haut de l'écran (s'ouvre d'un clic)"
        case .desktop: return "Posée sur le bureau (comme un widget)"
        case .floating: return "Flottante au-dessus des apps"
        }
    }
}

/// Réglages persistants (UserDefaults). Les clés sont partagées avec les Préférences SwiftUI (@AppStorage).
enum SettingsKey {
    static let gameSize = "gameSize"
    static let miniWidth = "miniConsoleWidth"
    static let miniCenterX = "miniConsoleCenterX"
    static let miniCenterY = "miniConsoleCenterY"
    static let drawerWidth = "drawerConsoleWidth"
    static let consoleSize = "drawerConsoleSize"
    static let settingsVersion = "settingsVersion"
    static let windowMode = "windowMode"
    static let shellChoice = "shellChoice"
    static let titleBarAuto = "titleBarAuto"
    static let titleBarHeight = "titleBarHeight"
    static let overlap = "edgeOverlap"
    static let shellVisible = "shellVisible"
    static let targetAppName = "targetAppName"
}

enum SettingsDefault {
    static let titleBarHeight = 28.0
    static let overlap = 3.0
    static let targetAppName = "PokeMMO"
}

final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    /// Identifiant de l'app avant la v0.11 (ConsoleFrame) : ses réglages sont repris une fois.
    static let legacyBundleID = "local.consoleframe.ConsoleFrame"
    private static let migratedKey = "migratedFromConsoleFrame"

    private init() {
        migrateLegacyDefaults()
        defaults.register(defaults: [
            SettingsKey.gameSize: GameSize.w960.rawValue,
            SettingsKey.windowMode: WindowMode.drawer.rawValue,
            SettingsKey.miniWidth: 0.0,
            SettingsKey.drawerWidth: 0.0,
            SettingsKey.shellChoice: ShellChoice.builtin(.violet).storage,
            SettingsKey.titleBarAuto: true,
            SettingsKey.titleBarHeight: SettingsDefault.titleBarHeight,
            SettingsKey.overlap: SettingsDefault.overlap,
            SettingsKey.shellVisible: true,
            SettingsKey.targetAppName: SettingsDefault.targetAppName,
        ])
        // Anciennes clés de la première bêta.
        // v0.7 : plus d'onglet sous la barre des menus.
        for key in ["scale", "overlap", "alwaysOnTopFallback", "consoleMode", "clickThroughFallback",
                    "holeCenterX", "holeCenterY", "drawerTabCenterX", "drawerTabVisible"] {
            defaults.removeObject(forKey: key)
        }
        // v0.5 : la console rangée en haut de l'écran devient le mode proposé (une seule fois).
        if defaults.integer(forKey: SettingsKey.settingsVersion) < 5 {
            defaults.set(WindowMode.drawer.rawValue, forKey: SettingsKey.windowMode)
            defaults.set(5, forKey: SettingsKey.settingsVersion)
        }
    }

    /// v0.11 : nouvel identifiant d'app. On recopie les réglages de ConsoleFrame (taille, zoom, coque…)
    /// sans écraser ceux déjà choisis dans PokePad. Une seule fois.
    private func migrateLegacyDefaults() {
        guard !defaults.bool(forKey: Self.migratedKey) else { return }
        defaults.set(true, forKey: Self.migratedKey)
        // Seulement dans l'app elle-même (pas pendant les tests, qui ont un autre identifiant).
        guard Bundle.main.bundleIdentifier?.hasPrefix("local.pokepad.") == true,
              let old = defaults.persistentDomain(forName: Self.legacyBundleID), !old.isEmpty else { return }
        let current = defaults.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        var copied = 0
        for (key, value) in old where current[key] == nil && !key.hasPrefix("NS") && !key.hasPrefix("Apple") {
            defaults.set(value, forKey: key)
            copied += 1
        }
        Log.info("Réglages repris de ConsoleFrame : \(copied)")
    }

    var gameSize: GameSize {
        get { GameSize(rawValue: defaults.string(forKey: SettingsKey.gameSize) ?? "") ?? .follow }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.gameSize) }
    }

    /// Largeur de la mini console (ombre comprise), 0 = taille automatique (environ 1/8 de l'écran).
    var miniWidth: CGFloat {
        get { CGFloat(max(defaults.double(forKey: SettingsKey.miniWidth), 0)) }
        set { defaults.set(Double(newValue), forKey: SettingsKey.miniWidth) }
    }

    /// Centre de la mini console (repère AppKit), nil = coin inférieur droit de l'écran.
    var miniCenter: CGPoint? {
        get {
            guard defaults.object(forKey: SettingsKey.miniCenterX) != nil,
                  defaults.object(forKey: SettingsKey.miniCenterY) != nil else { return nil }
            return CGPoint(x: defaults.double(forKey: SettingsKey.miniCenterX),
                           y: defaults.double(forKey: SettingsKey.miniCenterY))
        }
        set {
            if let point = newValue {
                defaults.set(Double(point.x), forKey: SettingsKey.miniCenterX)
                defaults.set(Double(point.y), forKey: SettingsKey.miniCenterY)
            } else {
                defaults.removeObject(forKey: SettingsKey.miniCenterX)
                defaults.removeObject(forKey: SettingsKey.miniCenterY)
            }
        }
    }

    /// Taille de la console ouverte depuis la barre des menus (Moyenne par défaut).
    var consoleSize: ConsoleSize {
        get {
            if let size = ConsoleSize(rawValue: defaults.string(forKey: SettingsKey.consoleSize) ?? "") { return size }
            return drawerWidth > 0 ? .custom : .medium      // avant la v0.8 : une largeur tirée à la main
        }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.consoleSize) }
    }

    /// Largeur sur mesure de la console ouverte depuis le haut de l'écran (ombre comprise), 0 = aucune.
    var drawerWidth: CGFloat {
        get { CGFloat(max(defaults.double(forKey: SettingsKey.drawerWidth), 0)) }
        set { defaults.set(Double(newValue), forKey: SettingsKey.drawerWidth) }
    }

    var windowMode: WindowMode {
        get { WindowMode(rawValue: defaults.string(forKey: SettingsKey.windowMode) ?? "") ?? .drawer }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.windowMode) }
    }

    var shellChoice: ShellChoice {
        get { ShellChoice(storage: defaults.string(forKey: SettingsKey.shellChoice) ?? "") }
        set { defaults.set(newValue.storage, forKey: SettingsKey.shellChoice) }
    }

    /// Hauteur de barre de titre mesurée automatiquement (sinon valeur manuelle).
    var titleBarAuto: Bool {
        get { defaults.bool(forKey: SettingsKey.titleBarAuto) }
        set { defaults.set(newValue, forKey: SettingsKey.titleBarAuto) }
    }

    var titleBarManual: CGFloat {
        get { CGFloat(min(max(defaults.double(forKey: SettingsKey.titleBarHeight), 0), 80)) }
        set { defaults.set(Double(newValue), forKey: SettingsKey.titleBarHeight) }
    }

    var overlap: CGFloat {
        get { CGFloat(min(max(defaults.double(forKey: SettingsKey.overlap), 0), 40)) }
        set { defaults.set(Double(newValue), forKey: SettingsKey.overlap) }
    }

    var shellVisible: Bool {
        get { defaults.bool(forKey: SettingsKey.shellVisible) }
        set { defaults.set(newValue, forKey: SettingsKey.shellVisible) }
    }

    var targetAppName: String {
        get {
            let value = (defaults.string(forKey: SettingsKey.targetAppName) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? SettingsDefault.targetAppName : value
        }
        set { defaults.set(newValue, forKey: SettingsKey.targetAppName) }
    }

    func resetAdjustments() {
        for key in [SettingsKey.titleBarAuto, SettingsKey.titleBarHeight, SettingsKey.overlap,
                    SettingsKey.targetAppName] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Instantané des réglages qui influencent la géométrie ou le comportement.
    struct Snapshot: Equatable {
        var gameSize: GameSize
        var windowMode: WindowMode
        var shellChoice: ShellChoice
        var titleBarAuto: Bool
        var titleBarManual: CGFloat
        var overlap: CGFloat
        var shellVisible: Bool
        var targetAppName: String
    }

    var snapshot: Snapshot {
        Snapshot(gameSize: gameSize,
                 windowMode: windowMode,
                 shellChoice: shellChoice,
                 titleBarAuto: titleBarAuto,
                 titleBarManual: titleBarManual,
                 overlap: overlap,
                 shellVisible: shellVisible,
                 targetAppName: targetAppName)
    }
}
