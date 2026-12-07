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

/// Réglages persistants (UserDefaults). Les clés sont partagées avec les Préférences SwiftUI (@AppStorage).
enum SettingsKey {
    static let scale = "scale"
    static let shellChoice = "shellChoice"
    static let titleBarHeight = "titleBarHeight"
    static let overlap = "overlap"
    static let clickThroughFallback = "clickThroughFallback"
    static let alwaysOnTopFallback = "alwaysOnTopFallback"
    static let shellVisible = "shellVisible"
    static let targetAppName = "targetAppName"
    static let holeCenterX = "holeCenterX"
    static let holeCenterY = "holeCenterY"
}

enum SettingsDefault {
    static let scale = 3
    static let titleBarHeight = 28.0
    static let overlap = 8.0
    static let targetAppName = "PokeMMO"
}

final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            SettingsKey.scale: SettingsDefault.scale,
            SettingsKey.shellChoice: ShellChoice.builtin(.violet).storage,
            SettingsKey.titleBarHeight: SettingsDefault.titleBarHeight,
            SettingsKey.overlap: SettingsDefault.overlap,
            SettingsKey.clickThroughFallback: false,
            SettingsKey.alwaysOnTopFallback: false,
            SettingsKey.shellVisible: true,
            SettingsKey.targetAppName: SettingsDefault.targetAppName,
        ])
    }

    /// Facteur d'échelle par rapport à la résolution GBA (240×160) : 2, 3 ou 4.
    var scale: Int {
        get {
            let value = defaults.integer(forKey: SettingsKey.scale)
            return [2, 3, 4].contains(value) ? value : SettingsDefault.scale
        }
        set { defaults.set(newValue, forKey: SettingsKey.scale) }
    }

    var shellChoice: ShellChoice {
        get { ShellChoice(storage: defaults.string(forKey: SettingsKey.shellChoice) ?? "") }
        set { defaults.set(newValue.storage, forKey: SettingsKey.shellChoice) }
    }

    var titleBarHeight: CGFloat {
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

    var alwaysOnTopFallback: Bool {
        get { defaults.bool(forKey: SettingsKey.alwaysOnTopFallback) }
        set { defaults.set(newValue, forKey: SettingsKey.alwaysOnTopFallback) }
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

    /// Centre du trou (écran du jeu), en coordonnées écran AppKit. nil tant que rien n'est mémorisé.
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
        defaults.removeObject(forKey: SettingsKey.titleBarHeight)
        defaults.removeObject(forKey: SettingsKey.overlap)
        defaults.removeObject(forKey: SettingsKey.clickThroughFallback)
        defaults.removeObject(forKey: SettingsKey.alwaysOnTopFallback)
        defaults.removeObject(forKey: SettingsKey.targetAppName)
    }

    /// Instantané des réglages qui influencent la géométrie ou le comportement.
    struct Snapshot: Equatable {
        var scale: Int
        var shellChoice: ShellChoice
        var titleBarHeight: CGFloat
        var overlap: CGFloat
        var clickThroughFallback: Bool
        var alwaysOnTopFallback: Bool
        var shellVisible: Bool
        var targetAppName: String
    }

    var snapshot: Snapshot {
        Snapshot(scale: scale,
                 shellChoice: shellChoice,
                 titleBarHeight: titleBarHeight,
                 overlap: overlap,
                 clickThroughFallback: clickThroughFallback,
                 alwaysOnTopFallback: alwaysOnTopFallback,
                 shellVisible: shellVisible,
                 targetAppName: targetAppName)
    }
}
