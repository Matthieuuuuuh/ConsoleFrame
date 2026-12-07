import CoreGraphics
import Foundation
import ImageIO

/// Coque issue d'un skin Delta : l'image du skin (PDF vectoriel ou PNG), avec un trou
/// découpé à l'emplacement de l'écran. Les boutons du skin sont ignorés.
final class SkinArtwork: ShellArtwork {
    let skinID: String
    let name: String
    let representation: DeltaSkinRepresentation

    private let pdfDocument: CGPDFDocument?
    private let image: CGImage?

    static let shadowMargin: CGFloat = 22

    var displayName: String { "Skin « \(name) » (\(representation.path))" }

    init(skinID: String, name: String, folder: URL, representation: DeltaSkinRepresentation) throws {
        self.skinID = skinID
        self.name = name
        self.representation = representation

        let fileName = representation.asset.fileName
        let url = folder.appendingPathComponent(fileName).standardizedFileURL
        guard url.path.hasPrefix(folder.standardizedFileURL.path),
              FileManager.default.fileExists(atPath: url.path) else {
            throw SkinError.missingAsset(fileName)
        }
        switch representation.asset {
        case .pdf:
            guard let document = CGPDFDocument(url as CFURL), document.numberOfPages >= 1 else {
                throw SkinError.missingAsset(fileName)
            }
            pdfDocument = document
            image = nil
        case .png:
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw SkinError.missingAsset(fileName)
            }
            pdfDocument = nil
            image = cgImage
        }
    }

    var preferredAspect: CGFloat {
        let frame = representation.screenFrame
        return frame.height > 0 ? frame.width / frame.height : ReferenceScreen.aspect
    }

    struct Layout {
        var unit: CGFloat
        var imageRect: CGRect
        var screenRect: CGRect
        var coverRect: CGRect
        var hole: CGRect
        var canvasSize: CGSize
    }

    /// Le skin est agrandi pour que son écran contienne entièrement l'écran du jeu :
    /// le jeu n'est jamais rogné ; s'il reste de la place dans l'écran du skin, elle est noire.
    func layout(holeSize: CGSize, clearance: Clearance) -> Layout {
        let rep = representation
        let frame = rep.screenFrame
        let k = max(holeSize.width / frame.width, holeSize.height / frame.height)
        let imageSize = CGSize(width: rep.mappingSize.width * k, height: rep.mappingSize.height * k)
        // Le skin utilise une origine en haut à gauche : on retourne l'axe y.
        let screen = CGRect(x: frame.minX * k,
                            y: (rep.mappingSize.height - frame.maxY) * k,
                            width: frame.width * k,
                            height: frame.height * k)
        let hole = CGRect(x: screen.midX - holeSize.width / 2,
                          y: screen.midY - holeSize.height / 2,
                          width: holeSize.width,
                          height: holeSize.height)
        let imageRect = CGRect(origin: .zero, size: imageSize)
        let cover = clearance.coverRect(forHole: hole)
        let content = imageRect.union(cover).union(screen)
        let m = Self.shadowMargin
        let dx = m - content.minX
        let dy = m - content.minY
        return Layout(unit: min(max(holeSize.height / 480, 0.75), 1.15),
                      imageRect: imageRect.offsetBy(dx: dx, dy: dy),
                      screenRect: screen.offsetBy(dx: dx, dy: dy),
                      coverRect: cover.offsetBy(dx: dx, dy: dy),
                      hole: hole.offsetBy(dx: dx, dy: dy),
                      canvasSize: CGSize(width: content.width + 2 * m, height: content.height + 2 * m))
    }

    func geometry(holeSize: CGSize, clearance: Clearance) -> ShellGeometry {
        let l = layout(holeSize: holeSize, clearance: clearance)
        return ShellGeometry(canvasSize: l.canvasSize, holeRect: l.hole,
                             holeCornerRadius: ShellGeometry.defaultHoleCornerRadius)
    }

    func draw(in context: CGContext, geometry: ShellGeometry, clearance: Clearance) {
        let l = layout(holeSize: geometry.holeRect.size, clearance: clearance)
        let corner = min(l.imageRect.width, l.imageRect.height) * 0.06
        let imagePath = Drawing.roundedRect(l.imageRect, radius: corner)
        let coverPath = Drawing.roundedRect(l.coverRect, radius: 10 * l.unit)

        // Ombre portée de l'ensemble.
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: Drawing.color(0, 0, 0, 0.45))
        context.setFillColor(Drawing.color(0.06, 0.06, 0.07, 1))
        context.addPath(imagePath)
        context.addPath(coverPath)
        context.fillPath(using: .winding)
        context.restoreGState()

        // Fond opaque sous l'écran : cache la barre de titre même si le skin est transparent à cet endroit.
        context.setFillColor(Drawing.color(0.05, 0.05, 0.06, 1))
        context.addPath(coverPath)
        context.fillPath()

        // Image du skin.
        context.saveGState()
        context.addPath(imagePath)
        context.clip()
        context.interpolationQuality = .high
        if let document = pdfDocument, let page = document.page(at: 1) {
            let box = page.getBoxRect(.cropBox)
            if box.width > 0, box.height > 0 {
                context.translateBy(x: l.imageRect.minX, y: l.imageRect.minY)
                context.scaleBy(x: l.imageRect.width / box.width, y: l.imageRect.height / box.height)
                context.translateBy(x: -box.minX, y: -box.minY)
                context.drawPDFPage(page)
            }
        } else if let image {
            context.draw(image, in: l.imageRect)
        }
        context.restoreGState()

        // Zone d'écran du skin : noire autour du jeu (le trou est découpé ensuite).
        context.setFillColor(Drawing.color(0, 0, 0, 1))
        context.addPath(Drawing.roundedRect(l.screenRect.union(l.hole), radius: ShellGeometry.defaultHoleCornerRadius))
        context.fillPath()
    }
}
