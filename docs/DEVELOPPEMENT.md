# Développement

[← Retour au README](../README.md)

- [Prérequis](#prérequis)
- [Compiler, lancer, tester](#compiler-lancer-tester)
- [Ce que fait build.sh](#ce-que-fait-buildsh)
- [Garder les autorisations entre deux builds](#garder-les-autorisations-entre-deux-builds)
- [Architecture](#architecture)
- [Intégration continue et publication d'une version](#intégration-continue-et-publication-dune-version)
- [Anciens noms : ConsoleFrame et PokéPad](#anciens-noms--consoleframe-et-poképad)
- [Icône](#icône)

## Prérequis

- macOS 14 ou plus récent
- Xcode, ou les outils de ligne de commande (`xcode-select --install`)

Le projet est un **Swift Package** (`Package.swift`), sans projet Xcode ni dépendance externe. Il s'ouvre aussi dans Xcode (`open Package.swift`).

## Compiler, lancer, tester

```bash
swift build          # compilation de développement
swift test           # tests unitaires (géométrie des coques, lecture des skins Delta…)
./build.sh           # app complète dans dist/PokePad.app
open dist/PokePad.app
```

Pour tester sans PokeMMO : Préférences → Avancé → application cible « TextEdit », ou :

```bash
defaults write local.pokepad.PokePad targetAppName TextEdit
```

Pour suivre le journal de l'app dans un Terminal pendant qu'elle tourne :

```bash
log stream --level info --predicate 'subsystem == "local.pokepad.PokePad"'
```

> [!WARNING]
> Lance toujours l'app avec `open dist/PokePad.app` (ou depuis le Finder), jamais en exécutant directement `dist/PokePad.app/Contents/MacOS/PokePad` dans un Terminal. Dans ce cas, macOS attribue les autorisations Accessibilité et Enregistrement de l'écran au Terminal, pas à PokePad : l'app se croit sans autorisation alors que PokePad est cochée dans les réglages.

## Ce que fait build.sh

1. Compile en release (`swift build -c release`).
2. Assemble `dist/PokePad.app` : programme `PokePad`, `Info.plist` (app de barre des menus `LSUIElement`, type de fichier `.deltaskin`), icône générée depuis `Resources/AppIcon.iconset`.
3. Signe l'app (ad hoc par défaut) et la vérifie.
4. Avec une signature ad hoc, efface les autorisations Accessibilité et Enregistrement de l'écran de l'identifiant `local.pokepad.PokePad`, devenues inutilisables.
5. Si une copie est installée dans `/Applications`, la remplace par la nouvelle version.

| Option | Effet |
|---|---|
| `CODESIGN_IDENTITY="PokePad Dev" ./build.sh` | Signe avec un certificat : les autorisations sont conservées entre deux builds |
| `UNIVERSAL=1 ./build.sh` | App universelle Apple Silicon + Intel (celle de la version à télécharger) |

La version affichée vient de la variable `VERSION` de `build.sh` ; le numéro de build est le nombre de commits.

## Garder les autorisations entre deux builds

Une app signée ad hoc change d'identité à chaque compilation : macOS oublie ses autorisations. Pour l'éviter :

1. Ouvre **Trousseau d'accès → Assistant de certification → Créer un certificat**.
2. Nom : `PokePad Dev`, type : **Signature de code**.
3. Compile avec `CODESIGN_IDENTITY="PokePad Dev" ./build.sh`.

## Architecture

```mermaid
flowchart LR
    App[AppDelegate] --> Menu[StatusMenuController<br/>icône et menu]
    App --> Shell[ShellController<br/>cœur de l'app]
    Menu --> Shell
    Menu --> Prefs[Preferences<br/>SwiftUI]
    Shell --> Locator[GameWindowLocator<br/>trouve la fenêtre du jeu]
    Shell --> Observer[GameWindowObserver<br/>notifications AX]
    Shell --> Mover[GameWindowMover<br/>déplace la fenêtre]
    Shell --> Mirror[GameMirror<br/>copie vidéo ScreenCaptureKit]
    Shell --> Panel[ShellPanel / ShellView<br/>fenêtre de la console]
    Panel --> Artwork{{ShellArtwork}}
    Artwork --> Builtin[DefaultShellArtwork<br/>coques dessinées en code]
    Artwork --> Skin[SkinArtwork<br/>skins Delta]
    Skin --> Library[SkinLibrary / DeltaSkin]
    Prefs -. UserDefaults .-> Shell
```

Le `ShellController` observe le jeu (notifications d'accessibilité, de `NSWorkspace` et un minuteur de secours toutes les 0,5 s), range la vraie fenêtre dans un coin de l'écran et fait afficher sa copie dans la console. Les réglages passent par `UserDefaults` : le contrôleur réagit à `UserDefaults.didChangeNotification`, et les Préférences SwiftUI écrivent dans les mêmes clés avec `@AppStorage`.

| Fichier | Rôle |
|---|---|
| `AppDelegate.swift` | Point d'entrée, attente de l'autorisation d'accessibilité, ouverture des `.deltaskin` depuis le Finder |
| **Shell/** | |
| `ShellController.swift` | Visibilité de la console, rangement et affichage de la vraie fenêtre, ouverture depuis la barre des menus, redimensionnement |
| `ShellPanel.swift` | Fenêtre non activante de la console et sa vue : dessin, clics, glisser, pincement, animation d'ouverture |
| `GameMirror.swift` | Copie vidéo de la fenêtre du jeu (ScreenCaptureKit, 60 images/s, affichée depuis la file de capture) |
| `ShellArtwork.swift` | Protocole commun des coques et géométrie (écran, marges cachées) |
| `DefaultShellArtwork.swift` | Les 4 coques dessinées en code |
| **Skins/** | |
| `DeltaSkin.swift` | Lecture de `info.json` et choix de la version paysage |
| `SkinArtwork.swift` | Coque à partir de l'image d'un skin (PDF ou PNG) |
| `SkinLibrary.swift` | Skins installés et import sécurisé (décompression avec `ditto`, refus des liens symboliques) |
| `SkinImportFlow.swift` | Import depuis le menu, le Finder ou un glisser-déposer |
| **Target/** | |
| `GameWindowLocator.swift` | Trouve l'app et la fenêtre du jeu (nom, bundle, chemin, repli Java) ; lecture de `CGWindowList` |
| `GameWindowObserver.swift` | Notifications AX de la fenêtre du jeu, et `GameWindowMover` qui la déplace sur une file dédiée |
| `Accessibility.swift` | Autorisation d'accessibilité et aides autour d'`AXUIElement` |
| **UI/** | |
| `StatusMenuController.swift` | Icône et menu de la barre des menus |
| `Preferences.swift` | Fenêtre des préférences |
| **Support/** | |
| `Settings.swift` | Réglages et migrations des anciennes versions |
| `Geometry.swift` | Conversions entre les repères AppKit (origine en bas) et Accessibilité (origine en haut) |
| `Log.swift` | Journal : `os.Logger` + tampon mémoire repris dans le diagnostic |
| **Diagnostics/** | |
| `Diagnostics.swift` | Rapport texte copié dans le presse-papiers |

### Principes

- **Aucune entrée simulée** : PokePad ne fait que lire des attributs de fenêtre, écrire position et taille, et mettre la fenêtre au premier plan. Pas de `CGEvent`, pas d'injection.
- **Une seule API privée**, en lecture seule : `_AXUIElementGetWindow` (numéro de fenêtre d'un élément AX), avec repli sur `CGWindowList`.
- **Tout le code d'interface est `@MainActor`** ; les images de la capture sont affichées depuis la file de ScreenCaptureKit, sans passer par le fil principal.

## Intégration continue et publication d'une version

| Workflow | Déclencheur | Ce qu'il fait |
|---|---|---|
| `build.yml` | Chaque push, sur toutes les branches | Compile sur macOS Apple Silicon et Intel (app universelle sur Intel), lance les tests, produit `PokePad.dmg` et `PokePad.zip` en artefacts |
| `release.yml` | Tag `vX.Y.Z` | Vérifie que le tag correspond à `VERSION` dans `build.sh`, compile l'app universelle et publie `PokePad.dmg` et `PokePad.zip` sur la page des versions, avec [`.github/release-notes.md`](../.github/release-notes.md) |

Pour publier une version :

1. Mets à jour `VERSION` dans `build.sh` et le [journal des versions](../CHANGELOG.md).
2. Crée le tag, au choix :
   - sur le site : **Releases → Draft a new release**, nouveau tag `vX.Y.Z`, **Publish release** ;
   - ou en ligne de commande : `git tag v0.11.0 && git push origin v0.11.0`.

## Anciens noms : ConsoleFrame et PokéPad

L'app s'est appelée **ConsoleFrame** jusqu'à la v0.8, puis **PokéPad** (avec accent) en v0.9 et v0.10.

- `build.sh` remplace une ancienne copie `ConsoleFrame.app` ou `PokéPad.app` des Applications par `PokePad.app`, et retire les autorisations de l'ancien identifiant.
- Au premier lancement, les réglages de l'ancien identifiant (`local.consoleframe.ConsoleFrame`) sont repris une fois, et le dossier `Application Support/ConsoleFrame` est déplacé vers `Application Support/PokePad`.

## Icône

L'icône reprend le logo rond de PokeMMO (anthracite #282828 et blanc), transformé en manette avec deux poignées, une croix et des boutons. Source : [`Resources/AppIcon.svg`](../Resources/AppIcon.svg), déclinée en PNG dans `Resources/AppIcon.iconset`.

L'icône de la barre des menus, elle, est celle de l'app PokeMMO installée sur le Mac, lue comme le fait le Dock : elle n'est pas incluse dans PokePad.
