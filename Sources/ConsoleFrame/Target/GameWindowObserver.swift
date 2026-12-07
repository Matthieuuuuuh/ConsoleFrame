import AppKit
import ApplicationServices

/// Événements de la fenêtre du jeu reçus par AXObserver.
enum GameWindowEvent {
    case movedOrResized
    case minimizedChanged
    case destroyed
    case windowsChanged
    case activationChanged
    case hiddenChanged
}

/// Rappel C d'AXObserver (fonction globale, donc sans isolation), relayé sur le fil principal.
private func gameWindowObserverCallback(_ observer: AXObserver,
                                        _ element: AXUIElement,
                                        _ notification: CFString,
                                        _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let name = notification as String
    let object = Unmanaged<GameWindowObserver>.fromOpaque(refcon).takeUnretainedValue()
    MainActor.assumeIsolated {
        object.dispatch(name)
    }
}

/// Observe la fenêtre du jeu (déplacement, taille, réduction, fermeture) et son application.
@MainActor
final class GameWindowObserver {
    private var observer: AXObserver?
    private let target: GameTarget
    private let handler: (GameWindowEvent) -> Void

    private static let windowNotifications: [String] = [
        kAXMovedNotification,
        kAXResizedNotification,
        kAXWindowMiniaturizedNotification,
        kAXWindowDeminiaturizedNotification,
        kAXUIElementDestroyedNotification,
    ]

    private static let appNotifications: [String] = [
        kAXWindowCreatedNotification,
        kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification,
        kAXApplicationActivatedNotification,
        kAXApplicationDeactivatedNotification,
        kAXApplicationHiddenNotification,
        kAXApplicationShownNotification,
    ]

    init?(target: GameTarget, handler: @escaping (GameWindowEvent) -> Void) {
        self.target = target
        self.handler = handler

        var created: AXObserver?
        guard AXObserverCreate(target.pid, gameWindowObserverCallback, &created) == .success, let created else {
            Log.warn("AXObserverCreate a échoué pour le PID \(target.pid)")
            return nil
        }
        observer = created

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.windowNotifications {
            AXObserverAddNotification(created, target.window, name as CFString, refcon)
        }
        for name in Self.appNotifications {
            AXObserverAddNotification(created, target.appElement, name as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }

    func invalidate() {
        guard let observer else { return }
        for name in Self.windowNotifications {
            AXObserverRemoveNotification(observer, target.window, name as CFString)
        }
        for name in Self.appNotifications {
            AXObserverRemoveNotification(observer, target.appElement, name as CFString)
        }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.observer = nil
    }

    fileprivate func dispatch(_ name: String) {
        guard observer != nil else { return }
        switch name {
        case kAXMovedNotification, kAXResizedNotification:
            handler(.movedOrResized)
        case kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification:
            handler(.minimizedChanged)
        case kAXUIElementDestroyedNotification:
            handler(.destroyed)
        case kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification:
            handler(.windowsChanged)
        case kAXApplicationActivatedNotification, kAXApplicationDeactivatedNotification:
            handler(.activationChanged)
        case kAXApplicationHiddenNotification, kAXApplicationShownNotification:
            handler(.hiddenChanged)
        default:
            break
        }
    }
}

/// Déplace / redimensionne la fenêtre du jeu sur une file d'attente dédiée.
/// Les demandes sont fusionnées : seule la plus récente est appliquée (utile pendant un glisser).
final class GameWindowMover {
    private let queue = DispatchQueue(label: "local.consoleframe.mover", qos: .userInteractive)
    private let lock = NSLock()
    private var pending: Request?
    private var running = false
    private var lastSetTime = Date.distantPast

    private struct Request {
        let window: AXUIElement
        let frame: CGRect          // repère AX
        let moveOnly: Bool
        let completion: ((CGRect?) -> Void)?
    }

    /// Vrai si un déplacement est en cours ou vient de se terminer (pour ignorer nos propres notifications).
    var isBusy: Bool {
        lock.lock()
        defer { lock.unlock() }
        return running || pending != nil || Date().timeIntervalSince(lastSetTime) < 0.35
    }

    /// `completion` est appelé sur le fil principal avec le cadre réellement obtenu (repère AX).
    func setFrame(_ frame: CGRect, of window: AXUIElement, moveOnly: Bool = false, completion: ((CGRect?) -> Void)? = nil) {
        lock.lock()
        pending = Request(window: window, frame: frame, moveOnly: moveOnly, completion: completion)
        let shouldStart = !running
        if shouldStart { running = true }
        lock.unlock()
        if shouldStart {
            queue.async { [weak self] in self?.drain() }
        }
    }

    private func drain() {
        while true {
            lock.lock()
            guard let request = pending else {
                running = false
                lastSetTime = Date()
                lock.unlock()
                return
            }
            pending = nil
            lock.unlock()

            apply(request)
            let actual = AX.frame(request.window)
            lock.lock()
            lastSetTime = Date()
            lock.unlock()
            if let completion = request.completion {
                DispatchQueue.main.async { completion(actual) }
            }
        }
    }

    private func apply(_ request: Request) {
        let window = request.window
        if request.moveOnly {
            AX.setPosition(window, request.frame.origin)
            return
        }
        // Position, taille, puis position à nouveau : macOS peut contraindre la taille selon la position.
        AX.setPosition(window, request.frame.origin)
        AX.setSize(window, request.frame.size)
        if let current = AX.frame(window), !current.origin.equalTo(request.frame.origin) {
            AX.setPosition(window, request.frame.origin)
        }
    }
}
