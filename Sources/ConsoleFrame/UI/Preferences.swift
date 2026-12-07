import AppKit
import SwiftUI

/// Préférences : réglage fin du placement et solutions de repli.
struct PreferencesView: View {
    @AppStorage(SettingsKey.titleBarHeight) private var titleBarHeight = SettingsDefault.titleBarHeight
    @AppStorage(SettingsKey.overlap) private var overlap = SettingsDefault.overlap
    @AppStorage(SettingsKey.clickThroughFallback) private var clickThroughFallback = false
    @AppStorage(SettingsKey.alwaysOnTopFallback) private var alwaysOnTopFallback = false
    @AppStorage(SettingsKey.targetAppName) private var targetAppName = SettingsDefault.targetAppName

    var body: some View {
        Form {
            Section("Placement de la fenêtre du jeu") {
                HStack {
                    Text("Hauteur de la barre de titre")
                    Spacer()
                    Stepper(value: $titleBarHeight, in: 0...80, step: 1) {
                        Text("\(Int(titleBarHeight)) pt").monospacedDigit().frame(minWidth: 48, alignment: .trailing)
                    }
                }
                Text("Si une bande de barre de titre apparaît en haut de l'écran de la console, augmente cette valeur. Si le haut du jeu est trop coupé, diminue-la.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text("Recouvrement des bords")
                    Spacer()
                    Stepper(value: $overlap, in: 0...40, step: 1) {
                        Text("\(Int(overlap)) pt").monospacedDigit().frame(minWidth: 48, alignment: .trailing)
                    }
                }
                Text("Marge du jeu cachée sous la coque, pour ne voir ni coins arrondis ni bordures de fenêtre.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Solutions de repli") {
                Toggle("Passage des clics par suivi de la souris", isOn: $clickThroughFallback)
                Text("À activer si un clic dans l'écran de la console n'arrive pas au jeu. S'active tout seul si ConsoleFrame détecte le problème.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Garder la console toujours au premier plan", isOn: $alwaysOnTopFallback)
                Text("À activer si la coque passe parfois derrière la fenêtre du jeu. La console reste alors devant toutes les fenêtres.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Avancé") {
                TextField("Application cible", text: $targetAppName)
                Text("Nom de l'app (ou du titre de fenêtre) à placer dans la console. « PokeMMO » par défaut ; mets « TextEdit » pour tester sans le jeu.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Valeurs par défaut") {
                    AppSettings.shared.resetAdjustments()
                    titleBarHeight = SettingsDefault.titleBarHeight
                    overlap = SettingsDefault.overlap
                    clickThroughFallback = false
                    alwaysOnTopFallback = false
                    targetAppName = SettingsDefault.targetAppName
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Fenêtre des préférences (une seule instance).
@MainActor
final class PreferencesWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: PreferencesView())
            let window = NSWindow(contentViewController: hosting)
            window.title = "Préférences de ConsoleFrame"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
