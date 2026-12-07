import AppKit

/// Solution de repli pour le passage des clics : on suit la souris et la coque ignore
/// les événements souris tant que le curseur est au-dessus du trou.
@MainActor
final class ClickThroughFallback {
    private weak var panel: NSPanel?
    private let holeOnScreen: () -> CGRect?
    private var monitors: [Any] = []
    private var timer: Timer?

    /// Pendant un glisser de la coque, on ne touche à rien.
    var isSuspended = false

    private(set) var isEnabled = false

    init(panel: NSPanel, holeOnScreen: @escaping () -> CGRect?) {
        self.panel = panel
        self.holeOnScreen = holeOnScreen
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        if enabled {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }) {
                monitors.append(global)
            }
            if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
                MainActor.assumeIsolated { self?.update() }
                return event
            }) {
                monitors.append(local)
            }
            // Filet de sécurité (le curseur peut entrer dans le trou sans événement, ex. la coque bouge).
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            update()
        } else {
            monitors.forEach { NSEvent.removeMonitor($0) }
            monitors.removeAll()
            timer?.invalidate()
            timer = nil
            panel?.ignoresMouseEvents = false
        }
    }

    func update() {
        guard isEnabled, !isSuspended, let panel else { return }
        let inside = holeOnScreen()?.insetBy(dx: 1, dy: 1).contains(NSEvent.mouseLocation) ?? false
        if panel.ignoresMouseEvents != inside {
            panel.ignoresMouseEvents = inside
        }
    }
}
