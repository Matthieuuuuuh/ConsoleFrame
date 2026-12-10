import CoreGraphics
import Foundation

/// Géométrie d'une coque pour une taille donnée. Repère local de la fenêtre coque :
/// origine en bas à gauche, y vers le haut (comme une NSView non retournée).
struct ShellGeometry: Equatable {
    /// Taille totale de la fenêtre coque (ombre comprise).
    var canvasSize: CGSize
    /// Emplacement du trou (écran du jeu).
    var holeRect: CGRect
    /// Rayon des coins du trou.
    var holeCornerRadius: CGFloat

    /// Rayon par défaut : cache les coins arrondis de la fenêtre du jeu sans rogner l'image.
    static let defaultHoleCornerRadius: CGFloat = 12
}

/// Marges que la partie opaque doit couvrir autour du trou pour cacher la fenêtre du jeu :
/// le recouvrement sur les 4 côtés, plus la barre de titre en haut.
struct Clearance: Equatable {
    var titleBar: CGFloat
    var overlap: CGFloat

    /// Petite marge de sécurité au-delà du cadre de la fenêtre.
    static let safety: CGFloat = 3

    var left: CGFloat { overlap + Self.safety }
    var right: CGFloat { overlap + Self.safety }
    var bottom: CGFloat { overlap + Self.safety }
    var top: CGFloat { titleBar + overlap + Self.safety }

    /// Cadre de la fenêtre du jeu pour un trou donné (même repère que `hole`, y vers le haut).
    func gameWindowFrame(forHole hole: CGRect) -> CGRect {
        hole.expanded(left: overlap, right: overlap, bottom: overlap, top: overlap + titleBar)
    }

    /// Zone opaque minimale à dessiner sous la coque.
    func coverRect(forHole hole: CGRect) -> CGRect {
        hole.expanded(left: left, right: right, bottom: bottom, top: top)
    }
}

/// Une coque : la coque dessinée en code ou un skin Delta importé.
protocol ShellArtwork {
    /// Nom affiché dans le diagnostic.
    var displayName: String { get }
    /// Proportions (largeur / hauteur) de l'écran prévu par la coque, utilisées quand on impose une taille.
    var preferredAspect: CGFloat { get }
    /// Calcule la géométrie autour d'un écran de jeu de taille donnée (en points).
    func geometry(holeSize: CGSize, clearance: Clearance) -> ShellGeometry
    /// Dessine la coque. Le trou est découpé ensuite par l'appelant.
    func draw(in context: CGContext, geometry: ShellGeometry, clearance: Clearance)
}

extension ShellArtwork {
    /// Taille d'écran (aux proportions de la coque) pour une console de largeur donnée (ombre comprise).
    func holeSize(forCanvasWidth width: CGFloat, clearance: Clearance) -> CGSize {
        let aspect = max(preferredAspect, 0.1)
        var size = CGSize(width: max(width * 0.6, 20), height: max(width * 0.6, 20) / aspect)
        for _ in 0..<8 {
            let canvas = geometry(holeSize: size, clearance: clearance).canvasSize.width
            guard canvas > 1 else { break }
            let ratio = width / canvas
            size = CGSize(width: max(size.width * ratio, 20), height: max(size.height * ratio, 20 / aspect))
            if abs(ratio - 1) < 0.001 { break }
        }
        return CGSize(width: size.width.rounded(), height: size.height.rounded())
    }
}

/// Proportions de référence d'un écran GBA (240×160).
enum ReferenceScreen {
    static let size = CGSize(width: 240, height: 160)
    static let aspect: CGFloat = 1.5
}

enum Drawing {
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// Rectangle arrondi sans risque d'assertion (rayon borné).
    static func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
        let r = max(0, min(radius, rect.width / 2 - 0.01, rect.height / 2 - 0.01))
        guard r > 0 else { return CGPath(rect: rect, transform: nil) }
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    static func linearGradient(_ context: CGContext, path: CGPath, top: CGColor, bottom: CGColor, rect: CGRect) {
        guard let gradient = CGGradient(colorsSpace: sRGB, colors: [top, bottom] as CFArray, locations: [0, 1]) else { return }
        context.saveGState()
        context.addPath(path)
        context.clip()
        context.drawLinearGradient(gradient,
                                   start: CGPoint(x: rect.midX, y: rect.maxY),
                                   end: CGPoint(x: rect.midX, y: rect.minY),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    /// Découpe le trou : pixels entièrement transparents (alpha = 0) pour laisser passer les clics.
    static func clearHole(_ context: CGContext, geometry: ShellGeometry) {
        context.saveGState()
        context.setBlendMode(.clear)
        context.addPath(roundedRect(geometry.holeRect, radius: geometry.holeCornerRadius))
        context.fillPath()
        context.restoreGState()
    }
}
