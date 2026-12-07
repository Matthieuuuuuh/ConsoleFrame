import AppKit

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
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.info("ConsoleFrame démarre (\(Bundle.main.bundleIdentifier ?? "sans bundle"))")
        let controller = ShellController()
        self.controller = controller
        let menuController = StatusMenuController(controller: controller)
        self.menuController = menuController

        hotKey = HotKey { [weak menuController] in
            menuController?.toggleShell()
        }

        if AccessibilityPermission.isTrusted {
            Log.info("Autorisation d'accessibilité : accordée")
        } else {
            Log.warn("Autorisation d'accessibilité : manquante, demande affichée")
            AccessibilityPermission.request()
            waitForPermission()
        }
        controller.start()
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
