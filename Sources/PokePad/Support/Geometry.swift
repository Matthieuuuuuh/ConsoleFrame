import AppKit

/// Conversions entre les deux repères d'écran de macOS :
/// - AppKit : origine en bas à gauche de l'écran principal, y vers le haut ;
/// - Accessibilité / CGWindowList : origine en haut à gauche de l'écran principal, y vers le bas.
enum ScreenGeometry {
    /// Hauteur de l'écran principal (celui qui porte la barre des menus).
    @MainActor
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func flip(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX,
               y: primaryHeight - rect.minY - rect.height,
               width: rect.width,
               height: rect.height)
    }

    @MainActor
    static func axRect(fromAppKit rect: CGRect) -> CGRect {
        flip(rect, primaryHeight: primaryHeight)
    }

    @MainActor
    static func appKitRect(fromAX rect: CGRect) -> CGRect {
        flip(rect, primaryHeight: primaryHeight)
    }

    /// Écran qui contient le point (repère AppKit), sinon l'écran le plus proche.
    @MainActor
    static func screen(containing point: CGPoint) -> NSScreen? {
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return screen
        }
        return NSScreen.screens.min(by: { distance(point, $0.frame) < distance(point, $1.frame) })
    }

    static func distance(_ point: CGPoint, _ rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }

    /// Agrandit le rectangle de valeurs différentes sur chaque bord (repère y vers le haut).
    func expanded(left: CGFloat, right: CGFloat, bottom: CGFloat, top: CGFloat) -> CGRect {
        CGRect(x: minX - left, y: minY - bottom, width: width + left + right, height: height + bottom + top)
    }

    func isClose(to other: CGRect, tolerance: CGFloat = 1.5) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }

    var shortDescription: String {
        String(format: "x=%.1f y=%.1f w=%.1f h=%.1f", minX, minY, width, height)
    }
}

extension CGPoint {
    var shortDescription: String { String(format: "(%.1f, %.1f)", x, y) }
}

extension CGSize {
    var shortDescription: String { String(format: "%.1f×%.1f", width, height) }
}

extension CGRect {
    init(center: CGPoint, size: CGSize) {
        self.init(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }
}

/// Hauteur de la barre de titre standard sur la version de macOS en cours
/// (celle d'une fenêtre classique, comme celle de PokeMMO).
enum TitleBar {
    @MainActor
    static let standardHeight: CGFloat = {
        let content = NSRect(x: 0, y: 0, width: 400, height: 300)
        let frame = NSWindow.frameRect(forContentRect: content,
                                       styleMask: [.titled, .closable, .miniaturizable, .resizable])
        let height = frame.height - content.height
        return height > 0 ? height : 28
    }()
}
