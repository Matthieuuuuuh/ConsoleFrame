import AppKit
import CoreMedia
import ScreenCaptureKit

/// Copie vidéo de la fenêtre du jeu, pour le mode flottant : quand une autre app est au premier plan,
/// l'écran de la console continue d'afficher le jeu. Affichage uniquement (comme OBS) :
/// aucune touche ni aucun clic n'est envoyé au jeu.
@MainActor
final class GameMirror: NSObject {
    /// Calque découpé à la forme de l'écran de la console.
    let containerLayer = CALayer()
    /// Calque de l'image du jeu. Il reçoit chaque image directement depuis la file de capture,
    /// sans passer par le fil principal (que les échanges avec la fenêtre du jeu peuvent ralentir).
    nonisolated(unsafe) private let imageLayer = CALayer()
    /// Première image d'une capture déjà signalée au fil principal (protégé par `frameLock`).
    nonisolated(unsafe) private var firstFrameReported = false
    nonisolated(unsafe) private let frameLock = NSLock()
    private let queue = DispatchQueue(label: "local.consoleframe.mirror", qos: .userInteractive)

    private var stream: SCStream?
    private var streamWindowID: CGWindowID?
    private var streamPixelSize: CGSize = .zero
    private var isStarting = false
    private var wantsVisible = false
    /// Dernière image de la capture précédente, gardée pour la réouverture de la console :
    /// elle s'affiche le temps que la nouvelle capture envoie sa première image.
    private var showsLastFrame = false

    /// Appelé quand la copie apparaît ou disparaît de l'écran de la console.
    var onVisibilityChange: ((Bool) -> Void)?

    private(set) var hasFrame = false
    private(set) var lastError: String?
    var isRunning: Bool { stream != nil }

    override init() {
        super.init()
        let noAnimation: [String: CAAction] = [
            "bounds": NSNull(), "position": NSNull(), "frame": NSNull(),
            "hidden": NSNull(), "contents": NSNull(), "cornerRadius": NSNull(),
        ]
        containerLayer.actions = noAnimation
        imageLayer.actions = noAnimation
        containerLayer.masksToBounds = true
        containerLayer.backgroundColor = CGColor(gray: 0, alpha: 1)
        containerLayer.isHidden = true
        imageLayer.contentsGravity = .resize
        containerLayer.addSublayer(imageLayer)
    }

    // MARK: - Autorisation « Enregistrement de l'écran »

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    static func requestPermission() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openSystemSettings() {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
        ]
        for string in urls {
            if let url = URL(string: string), NSWorkspace.shared.open(url) { return }
        }
    }

    // MARK: - Affichage

    /// Affiche la copie (si une image est disponible) ou la cache pour laisser voir la vraie fenêtre.
    func setVisible(_ visible: Bool) {
        wantsVisible = visible
        applyVisibility()
    }

    private func applyVisibility() {
        let live = hasFrame && stream != nil
        let lastFrame = showsLastFrame && (isStarting || stream != nil)
        let hidden = !(wantsVisible && (live || lastFrame))
        guard containerLayer.isHidden != hidden else { return }
        containerLayer.isHidden = hidden
        onVisibilityChange?(!hidden)
    }

    var isVisible: Bool { !containerLayer.isHidden }

    /// `hole` et `gameFrame` sont dans le repère de la vue de la coque.
    func layout(hole: CGRect, cornerRadius: CGFloat, gameFrame: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        containerLayer.frame = hole
        containerLayer.cornerRadius = cornerRadius
        imageLayer.frame = gameFrame.offsetBy(dx: -hole.minX, dy: -hole.minY)
        CATransaction.commit()
    }

    // MARK: - Capture

    /// Démarre (ou ajuste) la capture de la fenêtre donnée, à la taille en pixels donnée.
    func start(windowID: CGWindowID, pixelSize: CGSize) {
        let size = CGSize(width: max(64, pixelSize.width.rounded()), height: max(64, pixelSize.height.rounded()))
        if let stream, streamWindowID == windowID {
            if abs(size.width - streamPixelSize.width) > 2 || abs(size.height - streamPixelSize.height) > 2 {
                streamPixelSize = size
                stream.updateConfiguration(Self.configuration(size)) { error in
                    if let error { Log.warn("Capture : mise à jour impossible (\(error.localizedDescription))") }
                }
            }
            return
        }
        guard !isStarting else { return }
        stop()
        isStarting = true
        streamWindowID = windowID
        resetFirstFrame()
        applyVisibility()
        // GameMirror vit aussi longtemps que l'app : capture forte sans risque.
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.didLoadContent(content, error: error, windowID: windowID, pixelSize: size)
                }
            }
        }
    }

    private func didLoadContent(_ content: SCShareableContent?, error: Error?, windowID: CGWindowID, pixelSize: CGSize) {
        guard streamWindowID == windowID else { isStarting = false; dropLastFrame(); return }
        guard let content, let window = content.windows.first(where: { $0.windowID == windowID }) else {
            isStarting = false
            dropLastFrame()
            lastError = error?.localizedDescription ?? "fenêtre du jeu introuvable pour la capture"
            Log.warn("Capture impossible : \(lastError ?? "?")")
            return
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let stream = SCStream(filter: filter, configuration: Self.configuration(pixelSize), delegate: self)
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        } catch {
            isStarting = false
            dropLastFrame()
            lastError = error.localizedDescription
            Log.warn("Capture impossible : \(error.localizedDescription)")
            return
        }
        stream.startCapture { error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.didStart(stream, error: error, pixelSize: pixelSize)
                }
            }
        }
    }

    private func didStart(_ stream: SCStream, error: Error?, pixelSize: CGSize) {
        isStarting = false
        if let error {
            dropLastFrame()
            lastError = error.localizedDescription
            Log.warn("Capture impossible : \(error.localizedDescription)")
            return
        }
        self.stream = stream
        streamPixelSize = pixelSize
        lastError = nil
        Log.info("Capture du jeu démarrée (\(Int(pixelSize.width))×\(Int(pixelSize.height)) px)")
    }

    func stop() {
        if let stream {
            stream.stopCapture { _ in }
            Log.info("Capture du jeu arrêtée")
        }
        stream = nil
        streamWindowID = nil
        hasFrame = false
        // L'image reste dans le calque (caché) pour la prochaine ouverture.
        showsLastFrame = imageLayer.contents != nil
        applyVisibility()
    }

    private func dropLastFrame() {
        guard showsLastFrame else { return }
        showsLastFrame = false
        if stream == nil { imageLayer.contents = nil }
        applyVisibility()
    }

    private func resetFirstFrame() {
        frameLock.lock()
        firstFrameReported = false
        frameLock.unlock()
    }

    /// Première image de la capture : la copie peut s'afficher.
    fileprivate func firstFrameArrived() {
        // Image arrivée avant la fin du démarrage : la suivante refera le signal.
        guard stream != nil else { resetFirstFrame(); return }
        showsLastFrame = false
        if !hasFrame {
            hasFrame = true
            applyVisibility()
        }
    }

    fileprivate func streamStopped(_ error: Error) {
        Log.warn("Capture interrompue : \(error.localizedDescription)")
        lastError = error.localizedDescription
        stream = nil
        streamWindowID = nil
        hasFrame = false
        showsLastFrame = false
        imageLayer.contents = nil
        applyVisibility()
    }

    private static func configuration(_ pixelSize: CGSize) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.width = Int(pixelSize.width)
        config.height = Int(pixelSize.height)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)     // 60 images par seconde, comme le jeu
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.queueDepth = 5
        config.ignoreShadowsSingleWindow = true
        return config
    }
}

extension GameMirror: SCStreamOutput, SCStreamDelegate {
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen,
              let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let attachments = attachmentsArray.first,
              let rawStatus = attachments[SCStreamFrameInfo.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus), status == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              let surface = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }
        // Affichage immédiat, depuis la file de capture (Core Animation l'autorise dans une transaction explicite).
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = surface
        CATransaction.commit()
        frameLock.lock()
        let isFirst = !firstFrameReported
        firstFrameReported = true
        frameLock.unlock()
        guard isFirst else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.firstFrameArrived()
            }
        }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                self.streamStopped(error)
            }
        }
    }
}
