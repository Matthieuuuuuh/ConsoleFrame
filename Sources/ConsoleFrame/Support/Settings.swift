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

/// Taille de l'écran du jeu.
enum GameSize: String, CaseIterable {
    /// La console s'adapte à la taille de la fenêtre PokeMMO (rien n'est redimensionné).
    case follow
    /// La plus grande taille pour laquelle toute la console tient sur l'écran du Mac.
    case fit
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
        case .follow: return "Suivre la taille de PokeMMO"
        case .fit: return "Ajuster à l'écran du Mac"
        default: return "Largeur \(Int(width ?? 0)) pt"
        }
    }
}

/// Comportement de la console par rapport aux autres fenêtres.
enum WindowMode: String, CaseIterable {
    /// Posée sur le bureau comme un widget : passe derrière les apps quand on clique ailleurs.
    case desktop
    /// Flottante au-dessus de toutes les apps (comme l'Aide-mémoire).
    case floating

    var displayName: String {
        switch self {
        case .desktop: return "Posée sur le bureau (comme un widget)"
        case .floating: return "Flottante au-dessus des apps"
        }
    }
}

/// Affichage de la console.
enum ConsoleMode: String, CaseIterable {
    /// Petite console posée sur le bureau : copie vidéo réduite du jeu, la vraie fenêtre est rangée dans un coin.
    case mini
    /// Grand écran : la vraie fenêtre du jeu est dans la console (souris utilisable).
    case large

    var displayName: String {
        switch self {
        case .mini: return "Mini console (copie réduite du jeu, jeu au clavier)"
        case .large: return "Grand écran (vraie fenêtre du jeu, souris utilisable)"
        }
    }
}

/// Réglages persistants (UserDefaults). Les clés sont partagées avec les Préférences SwiftUI (@AppStorage).
enum SettingsKey {
    static let gameSize = "gameSize"
    static let consoleMode = "consoleMode"
    static let miniWidth = "miniConsoleWidth"
    static let miniCenterX = "miniConsoleCenterX"
    static let miniCenterY = "miniConsoleCenterY"
    static let windowMode = "windowMode"
    static let shellChoice = "shellChoice"
    static let titleBarAuto = "titleBarAuto"
    static let titleBarHeight = "titleBarHeight"
    static let overlap = "edgeOverlap"
    static let clickThroughFallback = "clickThroughFallback"
    static let shellVisible = "shellVisible"
    static let targetAppName = "targetAppName"
    static let holeCenterX = "holeCenterX"
    static let holeCenterY = "holeCenterY"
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
            SettingsKey.gameSize: GameSize.fit.rawValue,
            SettingsKey.windowMode: WindowMode.desktop.rawValue,
            SettingsKey.consoleMode: ConsoleMode.mini.rawValue,
            SettingsKey.miniWidth: 0.0,
            SettingsKey.shellChoice: ShellChoice.builtin(.violet).storage,
            SettingsKey.titleBarAuto: true,
            SettingsKey.titleBarHeight: SettingsDefault.titleBarHeight,
            SettingsKey.overlap: SettingsDefault.overlap,
            SettingsKey.clickThroughFallback: false,
            SettingsKey.shellVisible: true,
            SettingsKey.targetAppName: SettingsDefault.targetAppName,
        ])
        // Anciennes clés de la première bêta.
        for key in ["scale", "overlap", "alwaysOnTopFallback"] {
            defaults.removeObject(forKey: key)
        }
    }

    var gameSize: GameSize {
        get { GameSize(rawValue: defaults.string(forKey: SettingsKey.gameSize) ?? "") ?? .follow }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.gameSize) }
    }

    var consoleMode: ConsoleMode {
        get { ConsoleMode(rawValue: defaults.string(forKey: SettingsKey.consoleMode) ?? "") ?? .mini }
        set { defaults.set(newValue.rawValue, forKey: SettingsKey.consoleMode) }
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

    var windowMode: WindowMode {
        get { WindowMode(rawValue: defaults.string(forKey: SettingsKey.windowMode) ?? "") ?? .desktop }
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

    var clickThroughFallback: Bool {
        get { defaults.bool(forKey: SettingsKey.clickThroughFallback) }
        set { defaults.set(newValue, forKey: SettingsKey.clickThroughFallback) }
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

    /// Centre de l'écran du jeu, en coordonnées écran AppKit. nil tant que rien n'est mémorisé.
    var holeCenter: CGPoint? {
        get {
            guard defaults.object(forKey: SettingsKey.holeCenterX) != nil,
                  defaults.object(forKey: SettingsKey.holeCenterY) != nil else { return nil }
            return CGPoint(x: defaults.double(forKey: SettingsKey.holeCenterX),
                           y: defaults.double(forKey: SettingsKey.holeCenterY))
        }
        set {
            if let point = newValue {
                defaults.set(Double(point.x), forKey: SettingsKey.holeCenterX)
                defaults.set(Double(point.y), forKey: SettingsKey.holeCenterY)
            } else {
                defaults.removeObject(forKey: SettingsKey.holeCenterX)
                defaults.removeObject(forKey: SettingsKey.holeCenterY)
            }
        }
    }

    func resetAdjustments() {
        for key in [SettingsKey.titleBarAuto, SettingsKey.titleBarHeight, SettingsKey.overlap,
                    SettingsKey.clickThroughFallback, SettingsKey.targetAppName] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Instantané des réglages qui influencent la géométrie ou le comportement.
    struct Snapshot: Equatable {
        var gameSize: GameSize
        var consoleMode: ConsoleMode
        var windowMode: WindowMode
        var shellChoice: ShellChoice
        var titleBarAuto: Bool
        var titleBarManual: CGFloat
        var overlap: CGFloat
        var clickThroughFallback: Bool
        var shellVisible: Bool
        var targetAppName: String
    }

    var snapshot: Snapshot {
        Snapshot(gameSize: gameSize,
                 consoleMode: consoleMode,
                 windowMode: windowMode,
                 shellChoice: shellChoice,
                 titleBarAuto: titleBarAuto,
                 titleBarManual: titleBarManual,
                 overlap: overlap,
                 clickThroughFallback: clickThroughFallback,
                 shellVisible: shellVisible,
                 targetAppName: targetAppName)
    }
}
