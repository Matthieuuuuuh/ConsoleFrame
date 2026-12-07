import AppKit
import ApplicationServices

/// La fenêtre du jeu trouvée, avec ce qu'il faut pour la piloter.
struct GameTarget {
    let app: NSRunningApplication
    let appElement: AXUIElement
    let window: AXUIElement
    let windowID: CGWindowID?
    /// Comment l'app a été reconnue (affiché dans le diagnostic).
    let matchReason: String

    var pid: pid_t { app.processIdentifier }
}

/// Trouve l'app et la fenêtre principale du jeu.
/// 1. par le nom de l'app, le bundle ID ou le chemin du bundle ;
/// 2. en repli, un processus « java » dont le chemin ou une fenêtre porte le nom cherché.
enum GameWindowLocator {
    private static let javaNames: Set<String> = ["java", "javaw", "jre", "javaapplicationstub", "jexec"]

    struct Candidate {
        let app: NSRunningApplication
        let reason: String
    }

    static func candidates(named rawName: String) -> [Candidate] {
        let name = rawName.lowercased()
        let ownPID = ProcessInfo.processInfo.processIdentifier
        var direct: [Candidate] = []
        var javaFallback: [Candidate] = []

        for app in NSWorkspace.shared.runningApplications where app.processIdentifier != ownPID && !app.isTerminated {
            let appName = (app.localizedName ?? "").lowercased()
            let bundleID = (app.bundleIdentifier ?? "").lowercased()
            let bundlePath = (app.bundleURL?.path ?? "").lowercased()
            let execPath = (app.executableURL?.path ?? "").lowercased()

            if appName.contains(name) {
                direct.append(Candidate(app: app, reason: "nom de l'app (\(app.localizedName ?? "?"))"))
            } else if bundleID.contains(name) {
                direct.append(Candidate(app: app, reason: "bundle ID (\(app.bundleIdentifier ?? "?"))"))
            } else if bundlePath.contains(name + ".app") || execPath.contains(name + ".app") {
                direct.append(Candidate(app: app, reason: "chemin (\(app.executableURL?.path ?? bundlePath))"))
            } else if isJava(app) {
                javaFallback.append(Candidate(app: app, reason: "repli java"))
            }
        }
        return direct + javaFallback
    }

    static func isJava(_ app: NSRunningApplication) -> Bool {
        let appName = (app.localizedName ?? "").lowercased()
        let execName = (app.executableURL?.lastPathComponent ?? "").lowercased()
        return javaNames.contains(appName) || javaNames.contains(execName)
    }

    /// Cherche la meilleure fenêtre du jeu. Nécessite l'autorisation d'accessibilité.
    static func locate(named name: String) -> GameTarget? {
        let lowered = name.lowercased()
        for candidate in candidates(named: name) {
            let appElement = AXUIElementCreateApplication(candidate.app.processIdentifier)
            AXUIElementSetMessagingTimeout(appElement, 0.6)
            let windows = AX.elements(appElement, kAXWindowsAttribute)
            let isJavaFallback = candidate.reason == "repli java"

            // Repli java : on n'accepte le processus que si son chemin ou une fenêtre porte le nom.
            if isJavaFallback {
                let execPath = (candidate.app.executableURL?.path ?? "").lowercased()
                let titled = windows.contains { (AX.string($0, kAXTitleAttribute) ?? "").lowercased().contains(lowered) }
                if !titled && !execPath.contains(lowered) { continue }
            }

            guard let window = bestWindow(windows, appElement: appElement, preferredTitle: lowered) else { continue }
            let reason = isJavaFallback ? "repli java (titre ou chemin contenant « \(name) »)" : candidate.reason
            return GameTarget(app: candidate.app,
                              appElement: appElement,
                              window: window,
                              windowID: windowID(for: window, pid: candidate.app.processIdentifier),
                              matchReason: reason)
        }
        return nil
    }

    /// Garde la plus grande fenêtre standard, en privilégiant celle dont le titre contient le nom.
    static func bestWindow(_ windows: [AXUIElement], appElement: AXUIElement, preferredTitle: String) -> AXUIElement? {
        struct Scored { let element: AXUIElement; let score: Double }
        var scored: [Scored] = []
        for window in windows {
            guard AX.string(window, kAXRoleAttribute) == (kAXWindowRole as String) else { continue }
            guard let frame = AX.frame(window), frame.width >= 160, frame.height >= 120 else { continue }
            var score = Double(frame.width * frame.height)
            let subrole = AX.string(window, kAXSubroleAttribute) ?? ""
            if subrole == (kAXStandardWindowSubrole as String) { score *= 4 }
            if (AX.string(window, kAXTitleAttribute) ?? "").lowercased().contains(preferredTitle) { score *= 2 }
            scored.append(Scored(element: window, score: score))
        }
        if let best = scored.max(by: { $0.score < $1.score }) {
            return best.element
        }
        return AX.element(appElement, kAXMainWindowAttribute) ?? AX.element(appElement, kAXFocusedWindowAttribute)
    }

    /// Numéro CGWindowID : API privée d'abord, puis correspondance PID + cadre dans CGWindowList.
    static func windowID(for window: AXUIElement, pid: pid_t) -> CGWindowID? {
        if let id = AX.windowID(window) { return id }
        guard let frame = AX.frame(window) else { return nil }
        for info in WindowList.windows(option: [.optionAll]) where info.ownerPID == pid && info.layer == 0 {
            if info.bounds.isClose(to: frame, tolerance: 2) { return info.number }
        }
        return nil
    }
}

/// Lecture de CGWindowList (aucune autorisation requise pour les numéros, PID et cadres).
struct WindowInfo {
    let number: CGWindowID
    let ownerPID: pid_t
    let ownerName: String
    let name: String?
    let layer: Int
    let bounds: CGRect
    let isOnscreen: Bool
    let alpha: Double
}

enum WindowList {
    static func windows(option: CGWindowListOption, relativeTo windowID: CGWindowID = kCGNullWindowID) -> [WindowInfo] {
        guard let raw = CGWindowListCopyWindowInfo(option, windowID) as? [[String: Any]] else { return [] }
        return raw.compactMap(parse)
    }

    static func info(for windowID: CGWindowID) -> WindowInfo? {
        windows(option: [.optionIncludingWindow], relativeTo: windowID).first { $0.number == windowID }
    }

    private static func parse(_ dict: [String: Any]) -> WindowInfo? {
        guard let number = (dict[kCGWindowNumber as String] as? NSNumber)?.uint32Value else { return nil }
        var bounds = CGRect.zero
        if let boundsDict = dict[kCGWindowBounds as String] as? NSDictionary,
           let rect = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) {
            bounds = rect
        }
        return WindowInfo(number: number,
                          ownerPID: (dict[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0,
                          ownerName: dict[kCGWindowOwnerName as String] as? String ?? "?",
                          name: dict[kCGWindowName as String] as? String,
                          layer: (dict[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
                          bounds: bounds,
                          isOnscreen: (dict[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false,
                          alpha: (dict[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1)
    }
}
