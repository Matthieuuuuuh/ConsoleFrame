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

/// Résolution de la vraie fenêtre du jeu (largeur de sa partie utile). Plus elle est petite, plus l'interface
/// de PokeMMO paraît grande dans la console ; trop petite (720 pt), PokeMMO coupe son interface.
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

    /// Vrai si ConsoleFrame redimensionne la fenêtre du jeu.
    var resizesGame: Bool { self != .follow }

    var displayName: String {
        switch self {
        case .follow: return "Garder la taille actuelle de PokeMMO"
        case .fit: return "La plus grande possible (texte le plus petit)"
        case .w800: return "800 pt (texte plus gros, interface du jeu serrée)"
        case .w880: return "880 pt (texte un peu plus gros)"
        case .w960: return "960 pt (conseillé)"
        default: return "\(Int(width ?? 0)) pt (texte plus petit)"
        }
    }
}

/// Comportement de la console par rapport aux autres fenêtres.
enum WindowMode: String, CaseIterable {
    /// Rangée en haut de l'écran : un onglet (icône de PokeMMO) ouvre la console, un clic à côté la referme.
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
    static let tabCenterX = "drawerTabCenterX"
    static let showTab = "drawerTabVisible"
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

    private init() {
        defaults.register(defaults: [
            SettingsKey.gameSize: GameSize.w960.rawValue,
            SettingsKey.windowMode: WindowMode.drawer.rawValue,
            SettingsKey.miniWidth: 0.0,
            SettingsKey.drawerWidth: 0.0,
            SettingsKey.showTab: false,
            SettingsKey.shellChoice: ShellChoice.builtin(.violet).storage,
            SettingsKey.titleBarAuto: true,
            SettingsKey.titleBarHeight: SettingsDefault.titleBarHeight,
            SettingsKey.overlap: SettingsDefault.overlap,
            SettingsKey.shellVisible: true,
            SettingsKey.targetAppName: SettingsDefault.targetAppName,
        ])
        // Anciennes clés de la première bêta.
        for key in ["scale", "overlap", "alwaysOnTopFallback", "consoleMode", "clickThroughFallback",
                    "holeCenterX", "holeCenterY"] {
            defaults.removeObject(forKey: key)
        }
        // v0.5 : la console rangée en haut de l'écran devient le mode proposé (une seule fois).
        if defaults.integer(forKey: SettingsKey.settingsVersion) < 5 {
            defaults.set(WindowMode.drawer.rawValue, forKey: SettingsKey.windowMode)
            defaults.set(5, forKey: SettingsKey.settingsVersion)
        }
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

    /// Largeur de la console ouverte depuis le haut de l'écran (ombre comprise), 0 = taille automatique (lisible).
    var drawerWidth: CGFloat {
        get { CGFloat(max(defaults.double(forKey: SettingsKey.drawerWidth), 0)) }
        set { defaults.set(Double(newValue), forKey: SettingsKey.drawerWidth) }
    }

    /// Position horizontale (centre) de l'onglet du haut de l'écran, nil = milieu de l'écran (sous l'encoche).
    var tabCenterX: CGFloat? {
        get { defaults.object(forKey: SettingsKey.tabCenterX) == nil ? nil : CGFloat(defaults.double(forKey: SettingsKey.tabCenterX)) }
        set {
            if let x = newValue { defaults.set(Double(x), forKey: SettingsKey.tabCenterX) }
            else { defaults.removeObject(forKey: SettingsKey.tabCenterX) }
        }
    }

    /// Onglet sous la barre des menus (en plus de l'icône de la barre des menus). Désactivé par défaut :
    /// sous l'encoche, il gênait les apps de type « Dynamic Island ».
    var showTab: Bool {
        get { defaults.bool(forKey: SettingsKey.showTab) }
        set { defaults.set(newValue, forKey: SettingsKey.showTab) }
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
        var showTab: Bool
    }

    var snapshot: Snapshot {
        Snapshot(gameSize: gameSize,
                 windowMode: windowMode,
                 shellChoice: shellChoice,
                 titleBarAuto: titleBarAuto,
                 titleBarManual: titleBarManual,
                 overlap: overlap,
                 shellVisible: shellVisible,
                 targetAppName: targetAppName,
                 showTab: showTab)
    }
}
