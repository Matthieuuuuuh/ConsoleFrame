import AppKit
import Carbon.HIToolbox

@main
enum ConsoleFrameMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        withExtendedLifetime(delegate) {}
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: ShellController?
    private var menuController: StatusMenuController?
    private var hotKey: HotKey?
    private var peekHotKey: HotKey?
    private var permissionTimer: Timer?
    /// Fichiers .deltaskin ouverts avant la fin du démarrage (double-clic dans le Finder).
    private var pendingSkinURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.info("ConsoleFrame démarre (\(Bundle.main.bundleIdentifier ?? "sans bundle"))")
        let controller = ShellController()
        self.controller = controller
        let menuController = StatusMenuController(controller: controller)
        self.menuController = menuController

        hotKey = HotKey { [weak menuController] in
            menuController?.toggleShell()
        }
        peekHotKey = HotKey(keyCode: UInt32(kVK_ANSI_P), id: 2, displayString: HotKey.peekDisplayString) { [weak controller] in
            controller?.togglePeek()
        }

        if AccessibilityPermission.isTrusted {
            Log.info("Autorisation d'accessibilité : accordée")
        } else {
            Log.warn("Autorisation d'accessibilité : manquante, demande affichée")
            AccessibilityPermission.request()
            waitForPermission()
        }
        controller.start()
        if !pendingSkinURLs.isEmpty {
            let urls = pendingSkinURLs
            pendingSkinURLs = []
            SkinImportFlow.importFiles(urls, controller: controller)
        }
    }

    /// Double-clic sur un .deltaskin dans le Finder (ou glisser sur l'icône de l'app).
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let controller else {
            pendingSkinURLs.append(contentsOf: urls)
            return
        }
        SkinImportFlow.importFiles(urls, controller: controller)
    }

    /// Vérifie régulièrement si l'autorisation a été accordée, pour démarrer sans relancer l'app.
    private func waitForPermission() {
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard AccessibilityPermission.isTrusted else { return }
                timer.invalidate()
                self?.permissionTimer = nil
                Log.info("Autorisation d'accessibilité accordée")
                self?.controller?.accessibilityGranted()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    /// En quittant, la fenêtre du jeu rangée dans un coin revient au milieu de l'écran.
    func applicationWillTerminate(_ notification: Notification) {
        controller?.restoreGameWindow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
