import XCTest
@testable import PokePad

final class LayoutTests: XCTestCase {
    func testDefaultShellKeepsHoleSize() {
        let clearance = Clearance(titleBar: 28, overlap: 3)
        let hole = CGSize(width: 1080, height: 720)
        let geometry = DefaultShellArtwork(color: .violet).geometry(holeSize: hole, clearance: clearance)
        // L'écran de la console a exactement la taille du contenu du jeu : rien n'est rogné.
        XCTAssertEqual(geometry.holeRect.size, hole)
        XCTAssertGreaterThan(geometry.canvasSize.width, hole.width)
    }

    func testOpaqueAreaCoversGameWindow() {
        let holes = [CGSize(width: 800, height: 600), CGSize(width: 1280, height: 720), CGSize(width: 1500, height: 1000)]
        for hole in holes {
            for clearance in [Clearance(titleBar: 28, overlap: 3), Clearance(titleBar: 40, overlap: 20)] {
                let geometry = DefaultShellArtwork(color: .gris).geometry(holeSize: hole, clearance: clearance)
                let game = clearance.gameWindowFrame(forHole: geometry.holeRect)
                let canvas = CGRect(origin: .zero, size: geometry.canvasSize)
                XCTAssertTrue(canvas.insetBy(dx: DefaultShellArtwork.shadowMargin, dy: DefaultShellArtwork.shadowMargin).contains(game),
                              "\(hole) : la fenêtre du jeu dépasse de la coque")
            }
        }
    }

    func testSkinNeverCropsGame() throws {
        let rep = DeltaSkinRepresentation(path: "test", asset: .pdf("test.pdf"),
                                          mappingSize: CGSize(width: 1024, height: 768),
                                          screenFrame: CGRect(x: 192, y: 100, width: 640, height: 427),
                                          screenFrameIsDefault: false)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cf-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Self.makePDF(at: folder.appendingPathComponent("test.pdf"), size: CGSize(width: 1024, height: 768))
        let skin = try SkinArtwork(skinID: "t", name: "Test", folder: folder, representation: rep)
        let clearance = Clearance(titleBar: 28, overlap: 3)
        for hole in [CGSize(width: 1080, height: 720), CGSize(width: 1280, height: 600), CGSize(width: 900, height: 900)] {
            let layout = skin.layout(holeSize: hole, clearance: clearance)
            XCTAssertEqual(layout.hole.size, hole)
            XCTAssertTrue(layout.screenRect.insetBy(dx: -0.5, dy: -0.5).contains(layout.hole), "\(hole) : écran du skin trop petit")
            let canvas = CGRect(origin: .zero, size: layout.canvasSize)
            XCTAssertTrue(canvas.contains(clearance.gameWindowFrame(forHole: layout.hole)))
        }
    }

    private static func makePDF(at url: URL, size: CGSize) throws {
        var box = CGRect(origin: .zero, size: size)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw SkinError.missingAsset("pdf") }
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 0.5, alpha: 1))
        context.fill(box)
        context.endPDFPage()
        context.closePDF()
    }

    func testHoleSizeForConsoleWidth() {
        let artwork = DefaultShellArtwork(color: .noir)
        let clearance = Clearance(titleBar: 0, overlap: 0)
        for width in [300.0, 620.0, 1200.0] as [CGFloat] {
            let hole = artwork.holeSize(forCanvasWidth: width, clearance: clearance)
            let canvas = artwork.geometry(holeSize: hole, clearance: clearance).canvasSize
            XCTAssertEqual(canvas.width, width, accuracy: 2, "console de \(width) pt")
            XCTAssertEqual(hole.width / hole.height, artwork.preferredAspect, accuracy: 0.02)
        }
    }

    func testGameSizes() {
        XCTAssertNil(GameSize.follow.width)
        XCTAssertNil(GameSize.fit.width)
        XCTAssertFalse(GameSize.follow.resizesGame)
        XCTAssertTrue(GameSize.fit.resizesGame)
        XCTAssertEqual(GameSize.w1080.width, 1080)
        XCTAssertEqual(GameSize(rawValue: "1200"), .w1200)
        // Zooms du menu : du plus gros (petite fenêtre) au plus petit.
        let widths = GameSize.zoomChoices.compactMap { $0.size.width }
        XCTAssertEqual(widths, [800, 960, 1200])
        XCTAssertEqual(GameSize.w960.zoomName, "normal")
    }

    func testConsoleSizes() {
        XCTAssertNil(ConsoleSize.custom.screenFraction)
        let fractions = [ConsoleSize.small, .medium, .large].compactMap { $0.screenFraction }
        XCTAssertEqual(fractions, fractions.sorted())
        XCTAssertTrue(fractions.allSatisfy { $0 > 0 && $0 < 1 })
        XCTAssertEqual(ConsoleSize(rawValue: "medium"), .medium)
    }

    func testSystemNames() {
        XCTAssertEqual(SkinLibrary.systemName(for: "com.rileytestut.delta.game.gba"), "GBA")
        XCTAssertEqual(SkinLibrary.systemName(for: "com.rileytestut.delta.game.ds"), "DS")
        XCTAssertEqual(SkinLibrary.systemName(for: ""), "?")
    }

    func testGameWindowFrame() {
        let clearance = Clearance(titleBar: 28, overlap: 3)
        let hole = CGRect(x: 100, y: 100, width: 720, height: 480)
        let frame = clearance.gameWindowFrame(forHole: hole)
        XCTAssertEqual(frame, CGRect(x: 97, y: 97, width: 726, height: 514))
    }

    func testCoordinateFlip() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 50)
        let flipped = ScreenGeometry.flip(rect, primaryHeight: 1000)
        XCTAssertEqual(flipped, CGRect(x: 10, y: 930, width: 100, height: 50))
        XCTAssertEqual(ScreenGeometry.flip(flipped, primaryHeight: 1000), rect)
    }

    func testShellChoiceStorage() {
        XCTAssertEqual(ShellChoice(storage: "builtin:noir"), .builtin(.noir))
        XCTAssertEqual(ShellChoice(storage: "skin:abc"), .skin(id: "abc"))
        XCTAssertEqual(ShellChoice(storage: "n'importe quoi"), .builtin(.violet))
        XCTAssertEqual(ShellChoice.skin(id: "x").storage, "skin:x")
    }
}

final class DeltaSkinTests: XCTestCase {
    private func parse(_ json: String) throws -> DeltaSkinInfo {
        try DeltaSkinInfo.parse(Data(json.utf8))
    }

    func testPrefersIPadLandscape() throws {
        let info = try parse("""
        {
          "name": "Test", "identifier": "com.test.gba", "gameTypeIdentifier": "com.rileytestut.delta.game.gba",
          "representations": {
            "iphone": { "standard": { "landscape": {
              "assets": { "resizable": "iphone.pdf" },
              "mappingSize": { "width": 896, "height": 414 },
              "screens": [ { "outputFrame": { "x": 200, "y": 0, "width": 496, "height": 331 } } ]
            } } },
            "ipad": { "standard": { "landscape": {
              "assets": { "small": "ipad.png", "medium": "ipad@2x.png" },
              "mappingSize": { "width": 1024, "height": 768 },
              "screens": [ { "inputFrame": { "x": 0, "y": 0, "width": 240, "height": 160 },
                             "outputFrame": { "x": 152, "y": 40, "width": 720, "height": 480 } } ]
            } } }
          }
        }
        """)
        let rep = try info.landscapeRepresentation()
        XCTAssertEqual(rep.path, "ipad / standard / landscape")
        XCTAssertEqual(rep.asset, .png("ipad@2x.png"))
        XCTAssertEqual(rep.screenFrame, CGRect(x: 152, y: 40, width: 720, height: 480))
        XCTAssertFalse(rep.screenFrameIsDefault)
    }

    func testLegacyGameScreenFrameAndEdgeToEdge() throws {
        let info = try parse("""
        { "name": "Old", "identifier": "old",
          "representations": { "iphone": { "edgeToEdge": { "landscape": {
            "assets": { "resizable": "skin.pdf" },
            "mappingSize": { "width": 896, "height": 414 },
            "gameScreenFrame": { "x": 137, "y": 0, "width": 622, "height": 414 }
          } } } } }
        """)
        let rep = try info.landscapeRepresentation()
        XCTAssertEqual(rep.path, "iphone / edgeToEdge / landscape")
        XCTAssertEqual(rep.asset, .pdf("skin.pdf"))
        XCTAssertEqual(rep.screenFrame.width, 622)
    }

    func testNoLandscapeThrows() throws {
        let info = try parse("""
        { "name": "Portrait", "identifier": "p",
          "representations": { "iphone": { "standard": { "portrait": {
            "assets": { "resizable": "p.pdf" }, "mappingSize": { "width": 414, "height": 896 }
          } } } } }
        """)
        XCTAssertThrowsError(try info.landscapeRepresentation()) { error in
            XCTAssertEqual(error as? SkinError, .noLandscapeRepresentation)
        }
    }

    func testMissingScreenFrameFallsBackToCentered32() throws {
        let info = try parse("""
        { "name": "NoFrame", "identifier": "nf",
          "representations": { "iphone": { "standard": { "landscape": {
            "assets": { "large": "l.png" }, "mappingSize": { "width": 900, "height": 400 }
          } } } } }
        """)
        let rep = try info.landscapeRepresentation()
        XCTAssertTrue(rep.screenFrameIsDefault)
        XCTAssertEqual(rep.screenFrame.height, 400, accuracy: 0.01)
        XCTAssertEqual(rep.screenFrame.width, 600, accuracy: 0.01)
        XCTAssertEqual(rep.screenFrame.midX, 450, accuracy: 0.01)
    }

    func testInvalidJSON() {
        XCTAssertThrowsError(try parse("pas du json"))
        XCTAssertThrowsError(try parse("{ \"name\": \"x\" }"))
    }

    func testFolderNameIsSafe() {
        XCTAssertEqual(SkinLibrary.folderName(for: "com.delta.gba.standard"), "com.delta.gba.standard")
        XCTAssertFalse(SkinLibrary.folderName(for: "../../etc").contains("/"))
        XCTAssertFalse(SkinLibrary.folderName(for: "../../etc").hasPrefix("."))
    }

    func testSkinsFolderUsesNewName() {
        XCTAssertEqual(SkinLibrary.rootFolder.lastPathComponent, "Skins")
        XCTAssertEqual(SkinLibrary.rootFolder.deletingLastPathComponent().lastPathComponent, "PokePad")
        XCTAssertEqual(SkinLibrary.legacyFolder.lastPathComponent, "ConsoleFrame")
    }
}
