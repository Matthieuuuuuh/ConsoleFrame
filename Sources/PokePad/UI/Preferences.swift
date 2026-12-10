import AppKit
import SwiftUI

/// Préférences : utilisation, position de la console, réglage fin de la copie et app cible.
struct PreferencesView: View {
    /// Hauteur de barre de titre mesurée sur ce Mac (passée par la fenêtre, calculée sur le fil principal).
    let measuredTitleBar: CGFloat

    @AppStorage(SettingsKey.windowMode) private var windowMode = WindowMode.drawer.rawValue
    @AppStorage(SettingsKey.titleBarAuto) private var titleBarAuto = true
    @AppStorage(SettingsKey.titleBarHeight) private var titleBarHeight = SettingsDefault.titleBarHeight
    @AppStorage(SettingsKey.overlap) private var overlap = SettingsDefault.overlap
    @AppStorage(SettingsKey.targetAppName) private var targetAppName = SettingsDefault.targetAppName
    @AppStorage(SettingsKey.gameSize) private var gameSize = GameSize.w960.rawValue

    /// Nom d'app en cours de saisie : appliqué seulement à la validation (Entrée ou bouton).
    /// Appliquer chaque lettre relançait la recherche du jeu avec un nom partiel (« T », « Te »…),
    /// qui pouvait désigner une autre app ouverte et déplacer sa fenêtre dans un coin de l'écran.
    @State private var targetDraft = ""

    private var trimmedDraft: String { targetDraft.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func applyTarget() {
        guard !trimmedDraft.isEmpty else {
            targetDraft = targetAppName
            return
        }
        targetAppName = trimmedDraft
    }

    var body: some View {
        Form {
            Section("Utilisation") {
                Text("La console affiche une copie du jeu ; la vraie fenêtre de PokeMMO attend rangée dans un coin de l'écran. Rangée en haut : clique sur l'icône PokeMMO de la barre des menus pour ouvrir la console, clique à côté pour la refermer ; clic droit sur l'icône pour le menu. Clique sur la console puis joue au clavier. Pour la souris (connexion, menus), double-clique sur la console (ou menu « Montrer la vraie fenêtre ») : la vraie fenêtre apparaît au centre de l'écran ; elle se range quand tu passes à une autre app ou redouble-cliques. Pour la taille, tire un coin de la console ou pince le trackpad dessus.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Position") {
                Picker("Console", selection: $windowMode) {
                    ForEach(WindowMode.allCases, id: \.rawValue) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.radioGroup)
                Text("Rangée en haut : la console descend sous l'icône PokeMMO de la barre des menus et se referme dès que tu cliques ailleurs.\nFlottante : la console reste devant tes autres apps ; quand tu travailles ailleurs, l'écran continue d'afficher le jeu grâce à une copie vidéo (autorisation « Enregistrement de l'écran »). Clique sur la console pour reprendre la main.\nPosée : la console se comporte comme une fenêtre normale et passe derrière les autres apps.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Zoom du jeu (réglage précis)") {
                Picker("Fenêtre de PokeMMO", selection: $gameSize) {
                    ForEach(GameSize.allCases, id: \.rawValue) { size in
                        Text(size.displayName).tag(size.rawValue)
                    }
                }
                Text("Le zoom, c'est la taille de la vraie fenêtre de PokeMMO, copiée dans la console : plus elle est petite, plus tout est gros dans la console (sans changer la taille de la console). Sous 800 pt, PokeMMO coupe son interface. Le menu propose Grand (800), Normal (960) et Petit (1200).")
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

            Section("Avancé") {
                HStack {
                    TextField("Application cible", text: $targetDraft)
                        .onSubmit(applyTarget)
                    Button("Appliquer", action: applyTarget)
                        .disabled(trimmedDraft.isEmpty || trimmedDraft == targetAppName)
                }
                Text("Nom de l'app (ou du titre de fenêtre) à placer dans la console, appliqué avec Entrée ou « Appliquer ». « PokeMMO » par défaut ; mets « TextEdit » pour tester sans le jeu.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Valeurs par défaut") {
                    AppSettings.shared.resetAdjustments()
                    titleBarAuto = true
                    titleBarHeight = SettingsDefault.titleBarHeight
                    overlap = SettingsDefault.overlap
                    targetAppName = SettingsDefault.targetAppName
                    targetDraft = SettingsDefault.targetAppName
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { targetDraft = targetAppName }
        .onChange(of: targetAppName) { _, newValue in targetDraft = newValue }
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
            window.title = "Préférences de PokePad"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
