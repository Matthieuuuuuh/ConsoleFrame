import AppKit
import SwiftUI

/// Préférences : mode, réglage fin du placement et solutions de repli.
struct PreferencesView: View {
    /// Hauteur de barre de titre mesurée sur ce Mac (passée par la fenêtre, calculée sur le fil principal).
    let measuredTitleBar: CGFloat

    @AppStorage(SettingsKey.consoleMode) private var consoleMode = ConsoleMode.mini.rawValue
    @AppStorage(SettingsKey.windowMode) private var windowMode = WindowMode.desktop.rawValue
    @AppStorage(SettingsKey.titleBarAuto) private var titleBarAuto = true
    @AppStorage(SettingsKey.titleBarHeight) private var titleBarHeight = SettingsDefault.titleBarHeight
    @AppStorage(SettingsKey.overlap) private var overlap = SettingsDefault.overlap
    @AppStorage(SettingsKey.clickThroughFallback) private var clickThroughFallback = false
    @AppStorage(SettingsKey.targetAppName) private var targetAppName = SettingsDefault.targetAppName

    var body: some View {
        Form {
            Section("Affichage") {
                Picker("Console", selection: $consoleMode) {
                    ForEach(ConsoleMode.allCases, id: \.rawValue) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.radioGroup)
                Text("Mini console : une petite console (environ 1/8 de l'écran) affiche une copie réduite du jeu, l'interface de PokeMMO en entier. La vraie fenêtre attend rangée dans un coin de l'écran. Clique sur la console puis joue au clavier. Double-clic : grand écran, pour te servir de la souris dans le jeu. Pour la taille, tire un coin de la console ou pince le trackpad dessus.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Position") {
                Picker("Console", selection: $windowMode) {
                    ForEach(WindowMode.allCases, id: \.rawValue) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.radioGroup)
                Text("Flottante : la console reste devant tes autres apps ; quand tu travailles ailleurs, l'écran continue d'afficher le jeu grâce à une copie vidéo (autorisation « Enregistrement de l'écran »). Clique sur la console pour reprendre la main.\nPosée : la console se comporte comme une fenêtre normale et passe derrière les autres apps.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Placement de l'écran") {
                Toggle("Barre de titre : hauteur mesurée automatiquement (\(Int(measuredTitleBar)) pt)", isOn: $titleBarAuto)
                HStack {
                    Text("Hauteur manuelle")
                    Spacer()
                    Stepper(value: $titleBarHeight, in: 0...80, step: 1) {
                        Text("\(Int(titleBarHeight)) pt").monospacedDigit().frame(minWidth: 48, alignment: .trailing)
                    }
                }
                .disabled(titleBarAuto)
                Text("Si une bande de barre de titre reste visible en haut de l'écran, augmente la valeur. Si le haut du jeu est caché, diminue-la.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text("Recouvrement des bords")
                    Spacer()
                    Stepper(value: $overlap, in: 0...40, step: 1) {
                        Text("\(Int(overlap)) pt").monospacedDigit().frame(minWidth: 48, alignment: .trailing)
                    }
                }
                Text("Marge du jeu cachée sous la coque (coins arrondis de la fenêtre). Garde-la petite pour ne rien couper de l'interface de PokeMMO.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Solutions de repli") {
                Toggle("Passage des clics par suivi de la souris", isOn: $clickThroughFallback)
                Text("À activer si un clic dans l'écran de la console n'arrive pas au jeu. S'active tout seul si ConsoleFrame détecte le problème.")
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
                    titleBarAuto = true
                    titleBarHeight = SettingsDefault.titleBarHeight
                    overlap = SettingsDefault.overlap
                    clickThroughFallback = false
                    targetAppName = SettingsDefault.targetAppName
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Fenêtre des préférences (une seule instance).
@MainActor
final class PreferencesWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: PreferencesView(measuredTitleBar: TitleBar.standardHeight))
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
