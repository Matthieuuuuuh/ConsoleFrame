# PokePad

*(anciennement ConsoleFrame : les réglages et les skins de l'ancienne app sont repris automatiquement)*

Petite app de barre des menus pour macOS (14 ou plus récent). Elle affiche **PokeMMO** dans une **console portable horizontale** : rangée dans l'icône PokeMMO de la barre des menus, elle en sort d'un clic et y rentre dès que tu cliques ailleurs. On joue au clavier dans la console.

PokePad ne fait que **déplacer** et **redimensionner** la fenêtre du jeu, dessiner la coque et **afficher une copie vidéo** de la fenêtre dans la console (comme un logiciel de capture). Elle ne modifie pas le jeu, n'injecte rien, ne lit pas sa mémoire et ne simule aucune touche ni aucun clic.

## Installation

### Le plus simple : la version toute prête

Télécharge **PokePad.dmg** sur la [page des versions](https://github.com/Matthieuuuuuh/PokePad/releases/latest), ouvre-le et glisse PokePad dans **Applications**. Pas besoin de Terminal ni d'outils Apple. La première ouverture se débloque dans **Réglages Système → Confidentialité et sécurité → Ouvrir quand même** (voir plus bas).

### Ou compiler soi-même

Il faut Xcode (ou les outils de ligne de commande) sur le Mac.

```bash
git clone https://github.com/Matthieuuuuuh/PokePad.git
cd PokePad
git checkout dev
./build.sh
open dist/PokePad.app
```

Pour une mise à jour : `git pull`, puis `./build.sh`. Si une copie de PokePad est installée dans `/Applications`, `./build.sh` la remplace par la nouvelle version.


Conseil : copie `dist/PokePad.app` dans `/Applications`. C'est nécessaire pour l'option « Ouvrir au démarrage ».

## Ouvrir une app non signée

L'app est signée « ad hoc », sans certificat Apple. Si macOS refuse de l'ouvrir :

- va dans **Réglages Système → Confidentialité et sécurité**, tout en bas, et clique sur **Ouvrir quand même** ;
- sur macOS 14, tu peux aussi faire **clic droit → Ouvrir** sur `PokePad.app`, puis confirmer.

## Autorisation d'accessibilité

Au premier lancement, macOS demande l'autorisation d'**Accessibilité**. Elle sert uniquement à déplacer et redimensionner la fenêtre de PokeMMO. Active **PokePad** dans **Réglages Système → Confidentialité et sécurité → Accessibilité**. Inutile de relancer l'app : elle démarre toute seule dès que l'autorisation est accordée.

**Après chaque recompilation**, macOS considère l'app comme nouvelle et l'ancienne autorisation ne fonctionne plus. `./build.sh` l'efface donc automatiquement : au lancement suivant, réactive simplement PokePad dans la liste Accessibilité. Tant que l'autorisation manque, l'icône de la barre des menus est un **triangle d'alerte** et la console reste cachée.

Si l'icône reste un triangle alors que PokePad est cochée : sélectionne-la, supprime-la avec le bouton **–**, puis relance l'app.

Pour éviter de recommencer à chaque fois (facultatif) : crée un certificat auto-signé de type « Signature de code » dans **Trousseau d'accès → Assistant de certification**, nommé par exemple `PokePad Dev`. Compile ensuite avec `CODESIGN_IDENTITY="PokePad Dev" ./build.sh`.

## Autorisation « Enregistrement de l'écran »

La console affiche une copie vidéo du jeu. macOS demande donc l'autorisation **Enregistrement de l'écran et de l'audio système** : active PokePad dans **Réglages Système → Confidentialité et sécurité**, puis relance l'app si macOS le propose. Seule la fenêtre de PokeMMO est capturée, rien n'est enregistré ni envoyé. macOS peut redemander cette autorisation de temps en temps, et après chaque recompilation (comme pour l'accessibilité).

Pendant que la console est ouverte, macOS affiche son **indicateur violet de partage d'écran** dans la barre des menus (comme avec OBS ou une visio). C'est une protection de la vie privée de macOS : aucune app ne peut le cacher. PokePad arrête la copie dès que la console est refermée, et l'indicateur disparaît alors.

## Utilisation

1. Lance PokePad. Son icône apparaît dans la **barre des menus** : c'est **l'icône de PokeMMO** (celle de l'app installée sur ton Mac). Une manette veut dire que PokeMMO n'est pas ouvert ; un triangle, qu'une autorisation manque.
2. **Clic sur l'icône PokeMMO** : la console **sort de l'icône** en grandissant, et **le clavier commande le jeu**.
3. **Clic à côté de la console** (ou sur l'icône) : elle **rentre dans l'icône** et l'app que tu utilisais reprend la main.
4. **Clic droit sur l'icône** (ou ⌥-clic) : le menu de PokePad.
5. Dans la console :
   - **un clic sur la console** remet PokeMMO au premier plan (clavier) ;
   - **tirer un coin** de la console (cliquer, garder appuyé et glisser), ou **pincer le trackpad** dessus, change sa taille (elle reste accrochée en haut) ; un simple clic dans un coin ne change rien ; le menu **Taille de la console** propose aussi Petite, Moyenne et Grande ;
   - **double-clic** sur la console (ou menu **Montrer la vraie fenêtre**) : la **vraie fenêtre de PokeMMO** apparaît au milieu de l'écran, pour te servir **de la souris** (connexion, menus, chat). Pendant ce temps, la console se range. La vraie fenêtre se range toute seule dès que tu passes à une autre app ; tu peux aussi cliquer sur l'icône PokeMMO de la barre des menus (la console ressort).

### Comment ça marche

L'interface de PokeMMO ne sait pas rétrécir : dans une petite fenêtre, elle est coupée. La vraie fenêtre de PokeMMO garde donc une taille confortable et attend **rangée dans un coin de l'écran** (presque entièrement hors de l'écran, il en reste un point visible pour que macOS continue de l'afficher). La console en montre une copie vidéo réduite.

PokePad n'envoie jamais de clic ni de touche au jeu : un clic dans la copie ne peut pas atteindre PokeMMO, d'où la vraie fenêtre qu'on fait apparaître le temps des actions à la souris. Quand tu quittes PokePad ou masques la console, la fenêtre du jeu revient au milieu de l'écran.

### Position : rangée en haut, posée ou flottante

| Position | Comportement |
|---|---|
| **Rangée en haut de l'écran** (par défaut) | L'icône PokeMMO de la barre des menus ouvre la console (elle en sort) ; un clic à côté la referme (elle y rentre). |
| **Posée sur le bureau** | Une petite console (environ 1/8 de l'écran) en bas à droite, qui se comporte comme une fenêtre normale : quand tu cliques dans une autre app, elle passe derrière. Glisser la console la déplace. |
| **Flottante au-dessus des apps** | La console reste toujours devant, comme l'Aide-mémoire. Le jeu continue de s'y afficher pendant que tu travailles ailleurs. |

### Taille de la console et zoom du jeu

Deux réglages, indépendants l'un de l'autre :

- **Taille de la console** : la place que prend la console sur ton écran. **Petite**, **Moyenne** (par défaut) ou **Grande** ; ou **sur mesure** en tirant un coin de la console (ou en pinçant le trackpad dessus). Le jeu grandit ou rapetisse avec la console, sans rien changer d'autre.
- **Zoom du jeu** : la taille de tout ce qu'affiche PokeMMO **dans** la console (texte, menus, personnages), sans changer la taille de la console. **Grand** (texte plus gros), **Normal** (conseillé) ou **Petit** (plus de place, texte plus petit).

Pour une **petite console lisible** : zoom **Grand**, puis console **Petite** (ou un coin tiré). Le skin compte aussi : un skin aux bords épais (comme beaucoup de skins Game Boy) laisse un écran deux fois plus petit que la console ; les coques intégrées ont des bords plus fins.

En coulisses, le zoom est la taille de la **vraie fenêtre** de PokeMMO, copiée dans la console : Grand = 800 pt, Normal = 960 pt, Petit = 1200 pt. Plus elle est petite, plus tout est gros dans la console ; sous 800 pt, PokeMMO coupe son interface. Les autres valeurs sont dans les **Préférences** (« Zoom du jeu, réglage précis »).

### Menu

| Élément | Rôle |
|---|---|
| Ouvrir / Refermer la console | Rangée en haut : ouvrir ou refermer la console (autres positions : l'afficher ou la masquer) |
| Lancer PokeMMO | Quand le jeu n'est pas ouvert |
| Taille de la console | Petite, Moyenne, Grande ; « Sur mesure » se coche quand tu as tiré un coin |
| Pause : rendre la fenêtre du jeu | Range la console et remet la vraie fenêtre de PokeMMO au milieu de l'écran |
| Montrer la vraie fenêtre | Faire apparaître / ranger la vraie fenêtre du jeu pour la souris (aussi par double-clic sur la console) |
| Taille par défaut (posée, flottante) | Revenir à environ 1/8 de l'écran |
| Position | Rangée en haut de l'écran, posée sur le bureau, ou flottante au-dessus des apps |
| Zoom du jeu | Grand, Normal (conseillé), Petit : grossit ce qu'affiche PokeMMO dans la console |
| Coque | Skins importés (en premier), import, suppression ; coques intégrées de secours |
| Trouver des skins | Liens vers les galeries de skins de la communauté |
| Replacer la console | Console posée ou flottante : retour en bas à droite |
| Préférences… | Position, barre de titre, recouvrement, app cible |
| Diagnostic | Copier un rapport dans le presse-papiers |
| Ouvrir au démarrage | Lancer PokePad à l'ouverture de session |

### Réglages fins

- **Une bande de barre de titre est visible** en haut de l'écran de la console : dans les Préférences, décoche la mesure automatique et augmente la hauteur.
- **On voit un coin arrondi ou un bord** : augmente un peu « Recouvrement » (3 pt par défaut ; plus haut, l'interface du jeu est rognée).
- **Pour tester sans PokeMMO** : mets « TextEdit » comme app cible dans les Préférences.

## Skins de la communauté

PokePad utilise les skins créés pour l'émulateur **Delta** (fichiers `.deltaskin`) : il en existe des centaines, faits par la communauté. Ils ne sont pas inclus dans l'app (ils appartiennent à leurs auteurs) : tu les télécharges toi-même.

1. Menu **Trouver des skins** : ouvre une galerie (Delta Docs, GitHub…) et télécharge un skin **avec une version paysage** (horizontale).
2. Pour l'installer, au choix : double-clic sur le fichier `.deltaskin` dans le Finder, glisser-déposer sur la console, ou **Coque → Importer des skins…** (plusieurs fichiers à la fois).
3. Le skin s'applique aussitôt et reste disponible dans **Coque**.

La version paysage est choisie automatiquement (iPad si elle existe, sinon iPhone). L'image du skin sert de coque, son écran accueille le jeu : si les proportions diffèrent, le skin est agrandi pour que le jeu tienne en entier (bandes noires éventuelles dans l'écran du skin). Les boutons du skin sont décoratifs. Les skins sont rangés dans `~/Library/Application Support/PokePad/Skins`.

## Diagnostic

Menu **Diagnostic** : le rapport copié contient les apps et fenêtres détectées (PID, nom, bundle, numéro, position, taille), l'état des autorisations, la taille et la position de la console et du jeu, l'état de la copie vidéo, les réglages et le journal récent. Colle-le tel quel quand tu signales un problème.

## Développement

- Swift Package (`Package.swift`), sans projet Xcode. Compiler : `swift build`. Tests : `swift test`.
- `./build.sh` : compile en release, assemble `dist/PokePad.app` (LSUIElement, programme `PokePad`), puis la signe. Identifiant `local.pokepad.PokePad`. Une ancienne copie `ConsoleFrame.app` ou `PokéPad.app` (avec accent, v0.9-0.10) des Applications est remplacée par `PokePad.app` ; au premier lancement, les réglages de l'ancien identifiant (`local.consoleframe.ConsoleFrame`) et le dossier `Application Support/ConsoleFrame` sont repris.
- Code dans `Sources/PokePad`, tests dans `Tests/PokePadTests`. Un workflow GitHub Actions compile chaque push sur macOS (Apple Silicon et Intel) et publie `PokePad.dmg` et `PokePad.zip`.
- Version à télécharger : mettre `VERSION` à jour dans `build.sh`, puis créer le tag `vX.Y.Z` (sur le site : **Releases → Draft a new release**, nouveau tag sur la branche `dev`, **Publish release** ; ou `git tag v0.11.0 && git push origin v0.11.0`). Le workflow `release.yml` compile l'app universelle (`UNIVERSAL=1 ./build.sh`) et ajoute `PokePad.dmg` et le mode d'emploi à la version.

## Icône

L'icône de PokePad reprend le logo rond de PokeMMO (anthracite #282828 et blanc), transformé en manette avec deux poignées, une croix et des boutons : source dans `Resources/AppIcon.svg`. L'icône de la barre des menus affiche l'icône de **ton** app PokeMMO, lue sur ton Mac comme le fait le Dock ; elle n'est pas incluse dans PokePad.

## Licence

Code sous licence MIT (voir [LICENSE](LICENSE)). PokePad est une app de fan : elle n'est pas affiliée à PokeMMO, Nintendo ni The Pokémon Company et ne contient aucun de leurs éléments ; les skins Delta importés restent la propriété de leurs auteurs.
