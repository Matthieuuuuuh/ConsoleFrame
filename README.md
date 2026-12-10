<p align="center">
  <img src="Resources/AppIcon.iconset/icon_256x256.png" width="128" alt="Icône de PokePad">
</p>

<h1 align="center">PokePad</h1>

<p align="center">
  <b>PokeMMO dans une console portable, rangée dans la barre des menus de ton Mac.</b><br>
  Un clic sur l'icône : la console sort. Un clic à côté : elle se range.
</p>

<p align="center">
  <a href="https://github.com/Matthieuuuuuh/PokePad/actions/workflows/build.yml"><img src="https://github.com/Matthieuuuuuh/PokePad/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple" alt="macOS 14 ou plus récent">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9 ou plus récent">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-blue" alt="Licence MIT"></a>
</p>

<p align="center">
  <img src="docs/images/coques-integrees.png" width="760" alt="Les quatre coques intégrées de PokePad : violet, gris, noir et fumé">
  <br>
  <sub>Les quatre coques intégrées. En jeu, l'écran affiche une copie en direct de la fenêtre de PokeMMO.<br>Tu peux aussi utiliser les centaines de skins Delta de la communauté.</sub>
</p>

## En bref

- **Une console qui sort de la barre des menus.** Clic sur l'icône PokeMMO : la console grandit depuis l'icône. Clic à côté : elle y rentre et ton app reprend la main.
- **On joue au clavier** dans la console. Double-clic pour faire apparaître la vraie fenêtre quand il faut la souris (connexion, menus, chat).
- **Trois positions** : rangée en haut (par défaut), posée sur le bureau ou flottante au-dessus des apps.
- **Coques et skins** : 4 coques intégrées, ou les skins `.deltaskin` de la communauté (double-clic pour importer).
- **Sans triche** : PokePad déplace et redimensionne la fenêtre du jeu et en affiche une copie vidéo, comme un logiciel de capture. Elle ne modifie pas le jeu, n'injecte rien, ne lit pas sa mémoire et ne simule aucune touche ni aucun clic.

## Installation

### Version toute prête

1. Télécharge **PokePad.dmg** sur la [page des versions](https://github.com/Matthieuuuuuh/PokePad/releases/latest).
2. Ouvre-le et glisse **PokePad** dans **Applications**.
3. Au premier lancement, macOS bloque l'app car elle n'est pas signée par Apple : va dans **Réglages Système → Confidentialité et sécurité**, tout en bas, et clique sur **Ouvrir quand même**.

App universelle (Apple Silicon et Intel), macOS 14 ou plus récent.

### Compiler soi-même

Il faut Xcode ou les outils de ligne de commande d'Apple.

```bash
git clone https://github.com/Matthieuuuuuh/PokePad.git
cd PokePad
./build.sh
open dist/PokePad.app
```

Signature, autorisations entre deux builds, version universelle : voir [docs/DEVELOPPEMENT.md](docs/DEVELOPPEMENT.md).

## Premier lancement : deux autorisations

| Autorisation | À quoi elle sert | Où l'activer |
|---|---|---|
| **Accessibilité** | Déplacer et redimensionner la fenêtre de PokeMMO | Réglages Système → Confidentialité et sécurité → Accessibilité |
| **Enregistrement de l'écran** | Afficher la copie vidéo du jeu dans la console. Seule la fenêtre de PokeMMO est capturée, rien n'est enregistré ni envoyé. | Réglages Système → Confidentialité et sécurité → Enregistrement de l'écran et de l'audio système |

Tant qu'une autorisation manque, l'icône de la barre des menus est un **triangle d'alerte**. Pendant que la console est ouverte, macOS affiche son indicateur violet de partage d'écran : c'est normal, il disparaît quand la console se range.

## Utilisation en 30 secondes

1. Lance PokeMMO, puis PokePad : l'**icône de PokeMMO** apparaît dans la barre des menus.
2. **Clic sur l'icône** : la console sort et le clavier commande le jeu.
3. **Clic à côté** : la console se range.
4. **Double-clic sur la console** : la vraie fenêtre apparaît au centre de l'écran, pour la souris.
5. **Clic droit sur l'icône** : le menu (taille, zoom, position, coque, préférences…).

Pour une petite console lisible : **Zoom du jeu → Grand**, puis **Taille de la console → Petite**.

## Documentation

| Document | Contenu |
|---|---|
| [Guide complet](docs/GUIDE.md) | Positions, taille et zoom, menu, réglages fins, skins, diagnostic, dépannage |
| [Développement](docs/DEVELOPPEMENT.md) | Compilation, architecture du code, tests, CI et publication d'une version |
| [Journal des versions](CHANGELOG.md) | Ce qui a changé depuis la v0.2 |

Un problème ? Clic droit sur l'icône → **Diagnostic** (le rapport est copié dans le presse-papiers), puis [ouvre un ticket](https://github.com/Matthieuuuuuh/PokePad/issues/new/choose) en le collant.

## Licence

Code sous licence MIT (voir [LICENSE](LICENSE)). PokePad est une app de fan : elle n'est pas affiliée à PokeMMO, Nintendo ni The Pokémon Company. Les skins Delta importés restent la propriété de leurs auteurs.
