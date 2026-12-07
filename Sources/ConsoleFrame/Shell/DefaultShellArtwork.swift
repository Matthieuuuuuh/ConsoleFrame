import CoreGraphics
import CoreText
import Foundation

/// Coque originale dessinée en code : format horizontal, croix à gauche, A/B à droite,
/// grille de haut-parleur, voyant, coins arrondis, relief et ombre. Purement décorative.
struct DefaultShellArtwork: ShellArtwork {
    let color: ShellColor

    var displayName: String { "Coque intégrée — \(color.displayName)" }
    var preferredAspect: CGFloat { ReferenceScreen.aspect }

    /// Marge autour du corps pour l'ombre portée.
    static let shadowMargin: CGFloat = 28

    struct Layout {
        var unit: CGFloat
        var body: CGRect
        var bodyRadius: CGFloat
        var bezel: CGRect
        var bezelTopBand: CGFloat
        var hole: CGRect
        var leftCenter: CGPoint
        var rightCenter: CGPoint
    }

    func layout(holeSize: CGSize, clearance: Clearance) -> Layout {
        // Unité de dessin : suit la taille de l'écran, bornée pour que la coque reste raisonnable.
        let u = min(max(holeSize.height / 480, 0.75), 1.15)
        let bezelLeft = max(20 * u, clearance.left)
        let bezelRight = max(20 * u, clearance.right)
        let bezelBottom = max(20 * u, clearance.bottom)
        let bezelTop = max(26 * u, clearance.top)
        let sideWidth = 120 * u
        let verticalMargin = 22 * u
        let m = Self.shadowMargin

        let bezelSize = CGSize(width: holeSize.width + bezelLeft + bezelRight,
                               height: holeSize.height + bezelBottom + bezelTop)
        let body = CGRect(x: m, y: m,
                          width: bezelSize.width + 2 * sideWidth,
                          height: bezelSize.height + 2 * verticalMargin)
        let bezel = CGRect(x: body.minX + sideWidth, y: body.minY + verticalMargin,
                           width: bezelSize.width, height: bezelSize.height)
        let hole = CGRect(x: bezel.minX + bezelLeft, y: bezel.minY + bezelBottom,
                          width: holeSize.width, height: holeSize.height)
        return Layout(unit: u,
                      body: body,
                      bodyRadius: body.height * 0.15,
                      bezel: bezel,
                      bezelTopBand: bezelTop,
                      hole: hole,
                      leftCenter: CGPoint(x: (body.minX + bezel.minX) / 2, y: body.midY + 10 * u),
                      rightCenter: CGPoint(x: (bezel.maxX + body.maxX) / 2, y: body.midY + 10 * u))
    }

    func geometry(holeSize: CGSize, clearance: Clearance) -> ShellGeometry {
        let l = layout(holeSize: holeSize, clearance: clearance)
        let m = Self.shadowMargin
        return ShellGeometry(canvasSize: CGSize(width: l.body.width + 2 * m, height: l.body.height + 2 * m),
                             holeRect: l.hole,
                             holeCornerRadius: ShellGeometry.defaultHoleCornerRadius)
    }

    func draw(in context: CGContext, geometry: ShellGeometry, clearance: Clearance) {
        let l = layout(holeSize: geometry.holeRect.size, clearance: clearance)
        let p = Palette(color)
        let u = l.unit

        // Corps : ombre, dégradé, liserés de relief.
        let bodyPath = Drawing.roundedRect(l.body, radius: l.bodyRadius)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: Drawing.color(0, 0, 0, p.shadowAlpha))
        context.setFillColor(p.bodyBottom)
        context.addPath(bodyPath)
        context.fillPath()
        context.restoreGState()
        Drawing.linearGradient(context, path: bodyPath, top: p.bodyTop, bottom: p.bodyBottom, rect: l.body)

        context.saveGState()
        context.addPath(Drawing.roundedRect(l.body.insetBy(dx: 1.5, dy: 1.5), radius: l.bodyRadius - 1.5))
        context.setStrokeColor(p.highlight)
        context.setLineWidth(1.5)
        context.strokePath()
        context.addPath(Drawing.roundedRect(l.body.insetBy(dx: 0.5, dy: 0.5), radius: l.bodyRadius))
        context.setStrokeColor(p.outline)
        context.setLineWidth(1)
        context.strokePath()
        context.restoreGState()

        // Rainure horizontale en haut du corps (léger relief).
        let grooveY = l.body.maxY - 11 * u
        let grooveInset = l.bodyRadius * 0.9
        context.saveGState()
        context.setLineWidth(max(1, 1.2 * u))
        context.setStrokeColor(p.recess)
        context.move(to: CGPoint(x: l.body.minX + grooveInset, y: grooveY))
        context.addLine(to: CGPoint(x: l.body.maxX - grooveInset, y: grooveY))
        context.strokePath()
        context.setStrokeColor(p.highlight)
        context.move(to: CGPoint(x: l.body.minX + grooveInset, y: grooveY - max(1, 1.2 * u)))
        context.addLine(to: CGPoint(x: l.body.maxX - grooveInset, y: grooveY - max(1, 1.2 * u)))
        context.strokePath()
        context.restoreGState()

        drawBezel(context, l, p)
        drawDPad(context, l, p)
        drawButtons(context, l, p)
        drawPills(context, l, p)
        drawSpeaker(context, l, p)
        drawLED(context, l, p)
    }

    // MARK: - Éléments

    private func drawBezel(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let radius = max(14 * u, ShellGeometry.defaultHoleCornerRadius + 6)
        let path = Drawing.roundedRect(l.bezel, radius: radius)
        // Le cadre de l'écran est toujours opaque : il cache la barre de titre et les bords du jeu.
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 2, color: p.highlight)
        context.setFillColor(Drawing.color(0.07, 0.07, 0.09))
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
        Drawing.linearGradient(context, path: path,
                               top: Drawing.color(0.15, 0.15, 0.18),
                               bottom: Drawing.color(0.08, 0.08, 0.10),
                               rect: l.bezel)
        context.saveGState()
        context.addPath(Drawing.roundedRect(l.bezel.insetBy(dx: 0.5, dy: 0.5), radius: radius))
        context.setStrokeColor(Drawing.color(0, 0, 0, 0.6))
        context.setLineWidth(1)
        context.strokePath()
        // Fin liseré autour de la vitre.
        context.addPath(Drawing.roundedRect(l.hole.insetBy(dx: -2, dy: -2), radius: ShellGeometry.defaultHoleCornerRadius + 2))
        context.setStrokeColor(Drawing.color(1, 1, 1, 0.07))
        context.setLineWidth(1)
        context.strokePath()
        context.restoreGState()
    }

    private func drawLED(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let center = CGPoint(x: l.bezel.minX + 20 * u, y: l.bezel.maxY - l.bezelTopBand / 2)
        let r = max(2.5, 3.4 * u)
        context.saveGState()
        context.setShadow(offset: .zero, blur: 7 * u, color: Drawing.color(0.35, 1.0, 0.55, 0.9))
        context.setFillColor(Drawing.color(0.38, 0.95, 0.55))
        context.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        context.restoreGState()
        context.setFillColor(Drawing.color(1, 1, 1, 0.7))
        let hr = r * 0.4
        context.fillEllipse(in: CGRect(x: center.x - r * 0.35 - hr / 2, y: center.y + r * 0.2 - hr / 2, width: hr, height: hr))
    }

    private func drawDPad(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let c = l.leftCenter
        // Cuvette circulaire.
        let wellR = 48 * u
        drawWell(context, CGRect(x: c.x - wellR, y: c.y - wellR, width: 2 * wellR, height: 2 * wellR), radius: wellR, p)

        let arm = 36 * u
        let width = 23 * u
        let cross = CGMutablePath()
        cross.addPath(Drawing.roundedRect(CGRect(x: c.x - arm, y: c.y - width / 2, width: 2 * arm, height: width), radius: 4 * u))
        cross.addPath(Drawing.roundedRect(CGRect(x: c.x - width / 2, y: c.y - arm, width: width, height: 2 * arm), radius: 4 * u))
        let bounds = CGRect(x: c.x - arm, y: c.y - arm, width: 2 * arm, height: 2 * arm)

        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -3 * u), blur: 5 * u, color: Drawing.color(0, 0, 0, 0.5))
        context.setFillColor(p.control)
        context.addPath(cross)
        context.fillPath(using: .winding)
        context.restoreGState()
        context.saveGState()
        context.addPath(cross)
        context.clip(using: .winding)
        if let gradient = CGGradient(colorsSpace: Drawing.sRGB,
                                     colors: [p.controlLight, p.control] as CFArray,
                                     locations: [0, 1]) {
            context.drawLinearGradient(gradient,
                                       start: CGPoint(x: bounds.midX, y: bounds.maxY),
                                       end: CGPoint(x: bounds.midX, y: bounds.minY),
                                       options: [])
        }
        context.restoreGState()

        // Creux central et flèches gravées.
        let dimple = 7 * u
        context.setFillColor(Drawing.color(0, 0, 0, 0.25))
        context.fillEllipse(in: CGRect(x: c.x - dimple, y: c.y - dimple, width: 2 * dimple, height: 2 * dimple))
        context.setFillColor(Drawing.color(1, 1, 1, 0.16))
        let t = 4.5 * u
        let d = arm - 9 * u
        for (dx, dy) in [(0.0, 1.0), (0.0, -1.0), (-1.0, 0.0), (1.0, 0.0)] {
            let tip = CGPoint(x: c.x + CGFloat(dx) * (d + t), y: c.y + CGFloat(dy) * (d + t))
            let base = CGPoint(x: c.x + CGFloat(dx) * d, y: c.y + CGFloat(dy) * d)
            let perp = CGPoint(x: CGFloat(-dy) * t, y: CGFloat(dx) * t)
            context.move(to: tip)
            context.addLine(to: CGPoint(x: base.x + perp.x, y: base.y + perp.y))
            context.addLine(to: CGPoint(x: base.x - perp.x, y: base.y - perp.y))
            context.closePath()
        }
        context.fillPath()
    }

    private func drawButtons(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let c = l.rightCenter
        let r = 16 * u
        let offset = CGPoint(x: 20 * u, y: 11.5 * u)
        let a = CGPoint(x: c.x + offset.x, y: c.y + offset.y)
        let b = CGPoint(x: c.x - offset.x, y: c.y - offset.y)

        // Cuvette inclinée sous les deux boutons.
        let angle = atan2(offset.y, offset.x)
        let length = 2 * (offset.x * offset.x + offset.y * offset.y).squareRoot() + 2 * r + 12 * u
        let height = 2 * r + 12 * u
        context.saveGState()
        context.translateBy(x: c.x, y: c.y)
        context.rotate(by: angle)
        drawWell(context, CGRect(x: -length / 2, y: -height / 2, width: length, height: height), radius: height / 2, p)
        context.restoreGState()

        for (center, letter) in [(a, "A"), (b, "B")] {
            let rect = CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -3 * u), blur: 5 * u, color: Drawing.color(0, 0, 0, 0.5))
            context.setFillColor(p.button)
            context.fillEllipse(in: rect)
            context.restoreGState()
            let path = CGPath(ellipseIn: rect, transform: nil)
            Drawing.linearGradient(context, path: path, top: p.buttonLight, bottom: p.button, rect: rect)
            // Reflet.
            context.setFillColor(Drawing.color(1, 1, 1, 0.14))
            context.fillEllipse(in: CGRect(x: center.x - r * 0.55, y: center.y + r * 0.15, width: r * 0.9, height: r * 0.55))
            drawText(context, letter, center: CGPoint(x: center.x + r * 0.95, y: center.y - r * 1.25), size: 10 * u, color: p.legend)
        }
    }

    private func drawPills(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let y = l.body.minY + 50 * u
        let size = CGSize(width: 24 * u, height: 7 * u)
        for dx in [-16 * u, 16 * u] {
            let rect = CGRect(x: l.leftCenter.x + dx - size.width / 2, y: y - size.height / 2, width: size.width, height: size.height)
            drawWell(context, rect.insetBy(dx: -2.5 * u, dy: -2.5 * u), radius: (size.height + 5 * u) / 2, p)
            context.setFillColor(p.control)
            context.addPath(Drawing.roundedRect(rect, radius: size.height / 2))
            context.fillPath()
        }
    }

    private func drawSpeaker(_ context: CGContext, _ l: Layout, _ p: Palette) {
        let u = l.unit
        let center = CGPoint(x: l.rightCenter.x + 4 * u, y: l.body.minY + 58 * u)
        let spacing = 8 * u
        let r = 1.9 * u
        context.setFillColor(p.recess)
        for row in -2...2 {
            let count = row % 2 == 0 ? 5 : 4
            for col in 0..<count {
                let x = center.x + (CGFloat(col) - CGFloat(count - 1) / 2) * spacing
                let y = center.y + CGFloat(row) * spacing * 0.87
                context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// Creux légèrement enfoncé (dégradé inversé + liseré clair en bas).
    private func drawWell(_ context: CGContext, _ rect: CGRect, radius: CGFloat, _ p: Palette) {
        let path = Drawing.roundedRect(rect, radius: radius)
        Drawing.linearGradient(context, path: path, top: p.recess, bottom: p.wellBottom, rect: rect)
        context.saveGState()
        context.addPath(path)
        context.setStrokeColor(p.highlight)
        context.setLineWidth(1)
        context.strokePath()
        context.restoreGState()
    }

    private func drawText(_ context: CGContext, _ text: String, center: CGPoint, size: CGFloat, color: CGColor) {
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
        CTLineDraw(line, context)
        context.restoreGState()
    }
}

/// Couleurs de chaque variante.
private struct Palette {
    let bodyTop: CGColor
    let bodyBottom: CGColor
    let highlight: CGColor
    let outline: CGColor
    let recess: CGColor
    let wellBottom: CGColor
    let control: CGColor
    let controlLight: CGColor
    let button: CGColor
    let buttonLight: CGColor
    let legend: CGColor
    let shadowAlpha: CGFloat

    init(_ color: ShellColor) {
        let c = Drawing.color
        switch color {
        case .violet:
            bodyTop = c(0.50, 0.39, 0.82, 1); bodyBottom = c(0.34, 0.25, 0.63, 1)
            highlight = c(1, 1, 1, 0.22); outline = c(0.14, 0.09, 0.30, 0.8)
            recess = c(0.25, 0.18, 0.48, 1); wellBottom = c(0.36, 0.27, 0.66, 1)
            control = c(0.13, 0.12, 0.17, 1); controlLight = c(0.25, 0.23, 0.31, 1)
            button = c(0.20, 0.15, 0.36, 1); buttonLight = c(0.33, 0.27, 0.52, 1)
            legend = c(0.20, 0.13, 0.42, 1); shadowAlpha = 0.45
        case .gris:
            bodyTop = c(0.83, 0.84, 0.87, 1); bodyBottom = c(0.66, 0.67, 0.71, 1)
            highlight = c(1, 1, 1, 0.45); outline = c(0.30, 0.31, 0.35, 0.8)
            recess = c(0.55, 0.56, 0.60, 1); wellBottom = c(0.70, 0.71, 0.75, 1)
            control = c(0.16, 0.16, 0.18, 1); controlLight = c(0.30, 0.30, 0.33, 1)
            button = c(0.48, 0.14, 0.28, 1); buttonLight = c(0.64, 0.24, 0.40, 1)
            legend = c(0.30, 0.31, 0.36, 1); shadowAlpha = 0.40
        case .noir:
            bodyTop = c(0.22, 0.22, 0.24, 1); bodyBottom = c(0.10, 0.10, 0.11, 1)
            highlight = c(1, 1, 1, 0.12); outline = c(0, 0, 0, 0.9)
            recess = c(0.06, 0.06, 0.07, 1); wellBottom = c(0.14, 0.14, 0.15, 1)
            control = c(0.05, 0.05, 0.06, 1); controlLight = c(0.17, 0.17, 0.19, 1)
            button = c(0.12, 0.12, 0.14, 1); buttonLight = c(0.24, 0.24, 0.27, 1)
            legend = c(0.52, 0.52, 0.56, 1); shadowAlpha = 0.55
        case .fume:
            bodyTop = c(0.22, 0.22, 0.27, 0.58); bodyBottom = c(0.08, 0.08, 0.10, 0.68)
            highlight = c(1, 1, 1, 0.20); outline = c(0, 0, 0, 0.5)
            recess = c(0.02, 0.02, 0.03, 0.55); wellBottom = c(0.12, 0.12, 0.15, 0.55)
            control = c(0.04, 0.04, 0.05, 0.88); controlLight = c(0.16, 0.16, 0.19, 0.88)
            button = c(0.08, 0.08, 0.10, 0.88); buttonLight = c(0.20, 0.20, 0.24, 0.88)
            legend = c(0.88, 0.88, 0.94, 0.65); shadowAlpha = 0.30
        }
    }
}
