import XCTest
@testable import ConsoleFrame

final class LayoutTests: XCTestCase {
    func testDefaultShellAtScale3() {
        let clearance = Clearance(titleBar: 28, overlap: 8)
        let geometry = DefaultShellArtwork(color: .violet).geometry(scale: 3, clearance: clearance)
        XCTAssertEqual(geometry.holeRect.size, CGSize(width: 720, height: 480))
        // Corps d'environ 1 000 pt de large (sans l'ombre).
        let bodyWidth = geometry.canvasSize.width - 2 * DefaultShellArtwork.shadowMargin
        XCTAssertEqual(bodyWidth, 1000, accuracy: 1)
    }

    func testOpaqueAreaCoversGameWindow() {
        for scale in [2, 3, 4] {
            for clearance in [Clearance(titleBar: 28, overlap: 8), Clearance(titleBar: 40, overlap: 20)] {
                let geometry = DefaultShellArtwork(color: .gris).geometry(scale: scale, clearance: clearance)
                let game = clearance.gameWindowFrame(forHole: geometry.holeRect)
                let canvas = CGRect(origin: .zero, size: geometry.canvasSize)
                XCTAssertTrue(canvas.insetBy(dx: DefaultShellArtwork.shadowMargin, dy: DefaultShellArtwork.shadowMargin).contains(game),
                              "×\(scale) : la fenêtre du jeu dépasse de la coque")
            }
        }
    }

    func testGameWindowFrame() {
        let clearance = Clearance(titleBar: 28, overlap: 8)
        let hole = CGRect(x: 100, y: 100, width: 720, height: 480)
        let frame = clearance.gameWindowFrame(forHole: hole)
        XCTAssertEqual(frame, CGRect(x: 92, y: 92, width: 736, height: 524))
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
}
