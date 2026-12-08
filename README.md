# ConsoleFrame

Petite app de barre des menus pour macOS (14 ou plus récent). Elle affiche **PokeMMO** dans une **console portable horizontale** : rangée en haut de l'écran, elle descend d'un clic sur l'onglet PokeMMO et remonte dès que tu cliques ailleurs. On joue au clavier dans la console.

ConsoleFrame ne fait que **déplacer** et **redimensionner** la fenêtre du jeu, dessiner la coque et **afficher une copie vidéo** de la fenêtre dans la console (comme un logiciel de capture). Elle ne modifie pas le jeu, n'injecte rien, ne lit pas sa mémoire et ne simule aucune touche ni aucun clic.

## Installation

Il faut Xcode (ou les outils de ligne de commande) sur le Mac.

```bash
git clone https://github.com/Matthieuuuuuh/ConsoleFrame.git
cd ConsoleFrame
git checkout dev
./build.sh
open dist/ConsoleFrame.app
```

Pour une mise à jour : `git pull`, puis `./build.sh`.

Autre possibilité : télécharger `ConsoleFrame.zip` dans l'onglet **Actions** du dépôt (dernier build réussi, section *Artifacts*).

Conseil : copie `dist/ConsoleFrame.app` dans `/Applications`. C'est nécessaire pour l'option « Ouvrir au démarrage ».

## Ouvrir une app non signée

L'app est signée « ad hoc », sans certificat Apple. Si macOS refuse de l'ouvrir :

- fais **clic droit → Ouvrir** sur `ConsoleFrame.app`, puis confirme ;
- sinon, va dans **Réglages Système → Confidentialité et sécurité** et clique sur **Ouvrir quand même**.

## Autorisation d'accessibilité

Au premier lancement, macOS demande l'autorisation d'**Accessibilité**. Elle sert uniquement à déplacer et redimensionner la fenêtre de PokeMMO. Active **ConsoleFrame** dans **Réglages Système → Confidentialité et sécurité → Accessibilité**. Inutile de relancer l'app : elle démarre toute seule dès que l'autorisation est accordée.

**Après chaque recompilation**, macOS considère l'app comme nouvelle et l'ancienne autorisation ne fonctionne plus. `./build.sh` l'efface donc automatiquement : au lancement suivant, réactive simplement ConsoleFrame dans la liste Accessibilité. Tant que l'autorisation manque, l'icône de la barre des menus est un **triangle d'alerte** et la console reste cachée.

Si l'icône reste un triangle alors que ConsoleFrame est cochée : sélectionne-la, supprime-la avec le bouton **–**, puis relance l'app.

Pour éviter de recommencer à chaque fois (facultatif) : crée un certificat auto-signé de type « Signature de code » dans **Trousseau d'accès → Assistant de certification**, nommé par exemple `ConsoleFrame Dev`. Compile ensuite avec `CODESIGN_IDENTITY="ConsoleFrame Dev" ./build.sh`.

## Autorisation « Enregistrement de l'écran »

La console affiche une copie vidéo du jeu. macOS demande donc l'autorisation **Enregistrement de l'écran et de l'audio système** : active ConsoleFrame dans **Réglages Système → Confidentialité et sécurité**, puis relance l'app si macOS le propose. Seule la fenêtre de PokeMMO est capturée, rien n'est enregistré ni envoyé. macOS peut redemander cette autorisation de temps en temps, et après chaque recompilation (comme pour l'accessibilité).

## Utilisation

1. Lance ConsoleFrame (icône de manette dans la barre des menus). Un petit **onglet avec l'icône de PokeMMO** apparaît en haut de l'écran, sous la barre des menus (au milieu, sous l'encoche). Si PokeMMO n'est pas ouvert, l'onglet est grisé : un clic le lance.
2. **Clic sur l'onglet** (il grossit quand la souris passe dessus), ou **⌃⌥⌘C** partout : la console **descend** du haut de l'écran, en grand, et **le clavier commande le jeu**.
3. **Clic à côté de la console** (ou sur l'onglet, ou ⌃⌥⌘C) : elle **remonte** et l'app que tu utilisais reprend la main.
4. Dans la console :
   - **un clic sur la console** remet PokeMMO au premier plan (clavier) ;
   - **tirer un coin** de la console, ou **pincer le trackpad** dessus, change sa taille (elle reste accrochée sous l'onglet) ;
   - **glisser l'onglet** le long du haut de l'écran le déplace (menu **Remettre l'onglet au milieu** pour revenir) ;
   - **double-clic** sur la console, ou **⌃⌥⌘P** (partout) : la **vraie fenêtre de PokeMMO** apparaît au milieu de l'écran, pour te servir **de la souris** (connexion, menus, chat). Pendant ce temps, la console remonte. La vraie fenêtre se range toute seule dès que tu passes à une autre app ; tu peux aussi la ranger avec **⌃⌥⌘P**, ou en cliquant sur l'onglet (la console redescend).

### Comment ça marche

L'interface de PokeMMO ne sait pas rétrécir : dans une petite fenêtre, elle est coupée. La vraie fenêtre de PokeMMO garde donc une taille confortable et attend **rangée dans un coin de l'écran** (presque entièrement hors de l'écran, il en reste un point visible pour que macOS continue de l'afficher). La console en montre une copie vidéo réduite.

ConsoleFrame n'envoie jamais de clic ni de touche au jeu : un clic dans la copie ne peut pas atteindre PokeMMO, d'où la vraie fenêtre qu'on fait apparaître le temps des actions à la souris. Quand tu quittes ConsoleFrame ou masques la console, la fenêtre du jeu revient au milieu de l'écran.

### Position : rangée en haut, posée ou flottante

| Position | Comportement |
|---|---|
| **Rangée en haut de l'écran** (par défaut) | Un onglet sous la barre des menus ouvre la console en grand ; un clic à côté la referme. |
| **Posée sur le bureau** | Une petite console (environ 1/8 de l'écran) en bas à droite, qui se comporte comme une fenêtre normale : quand tu cliques dans une autre app, elle passe derrière. Glisser la console la déplace. |
| **Flottante au-dessus des apps** | La console reste toujours devant, comme l'Aide-mémoire. Le jeu continue de s'y afficher pendant que tu travailles ailleurs. |

### Résolution du jeu

Ce menu règle la taille de la **vraie fenêtre** de PokeMMO, celle qui est copiée dans la console. Plus elle est petite, plus l'interface du jeu paraît grande dans la console. Par défaut **960 pt** (interface lisible) ; autres choix : 1080 à 1440 pt, **« La plus grande possible »** (plus de place, interface plus petite) ou **« Garder la taille actuelle de PokeMMO »** (ConsoleFrame ne touche pas à la taille du jeu).

### Menu

| Élément | Rôle |
|---|---|
| Ouvrir / Refermer la console (**⌃⌥⌘C**, partout) | Rangée en haut : ouvrir ou refermer la console (autres positions : l'afficher ou la masquer) |
| Onglet en haut de l'écran | Rangée en haut : décocher pour retirer l'onglet et rendre la fenêtre du jeu |
| Montrer la vraie fenêtre (**⌃⌥⌘P**, partout) | Faire apparaître / ranger la vraie fenêtre du jeu pour la souris (aussi par double-clic sur la console) |
| Taille par défaut | Revenir à la taille de départ (lisible en haut de l'écran, 1/8 de l'écran posée) |
| Position | Rangée en haut de l'écran, posée sur le bureau, ou flottante au-dessus des apps |
| Résolution du jeu | Taille de la vraie fenêtre de PokeMMO (960 pt par défaut) |
| Coque | Skins importés (en premier), import, suppression ; coques intégrées de secours |
| Trouver des skins | Liens vers les galeries de skins de la communauté |
| Remettre l'onglet au milieu / Replacer la console | Onglet sous l'encoche ; console posée : retour en bas à droite |
| Préférences… | Position, barre de titre, recouvrement, app cible |
| Diagnostic | Copier un rapport dans le presse-papiers |
| Ouvrir au démarrage | Lancer ConsoleFrame à l'ouverture de session |

### Réglages fins

- **Une bande de barre de titre est visible** en haut de l'écran de la console : dans les Préférences, décoche la mesure automatique et augmente la hauteur.
- **On voit un coin arrondi ou un bord** : augmente un peu « Recouvrement » (3 pt par défaut ; plus haut, l'interface du jeu est rognée).
- **Pour tester sans PokeMMO** : mets « TextEdit » comme app cible dans les Préférences.

## Skins de la communauté

ConsoleFrame utilise les skins créés pour l'émulateur **Delta** (fichiers `.deltaskin`) : il en existe des centaines, faits par la communauté. Ils ne sont pas inclus dans l'app (ils appartiennent à leurs auteurs) : tu les télécharges toi-même.

1. Menu **Trouver des skins** : ouvre une galerie (Delta Docs, GitHub…) et télécharge un skin **avec une version paysage** (horizontale).
2. Pour l'installer, au choix : double-clic sur le fichier `.deltaskin` dans le Finder, glisser-déposer sur la console, ou **Coque → Importer des skins…** (plusieurs fichiers à la fois).
3. Le skin s'applique aussitôt et reste disponible dans **Coque**.

La version paysage est choisie automatiquement (iPad si elle existe, sinon iPhone). L'image du skin sert de coque, son écran accueille le jeu : si les proportions diffèrent, le skin est agrandi pour que le jeu tienne en entier (bandes noires éventuelles dans l'écran du skin). Les boutons du skin sont décoratifs. Les skins sont rangés dans `~/Library/Application Support/ConsoleFrame/Skins`.

## Diagnostic

Menu **Diagnostic** : le rapport copié contient les apps et fenêtres détectées (PID, nom, bundle, numéro, position, taille), l'état des autorisations, la taille et la position de la console et du jeu, l'état de la copie vidéo, les réglages et le journal récent. Colle-le tel quel quand tu signales un problème.

## Développement

- Swift Package (`Package.swift`), sans projet Xcode. Compiler : `swift build`. Tests : `swift test`.
- `./build.sh` : compile en release, assemble `dist/ConsoleFrame.app` (LSUIElement), puis la signe.
- Un workflow GitHub Actions compile chaque push sur macOS et publie `ConsoleFrame.zip`.

## Icône

L'icône de ConsoleFrame est un dessin original (console imaginaire, paysage en pixels), sans logo ni console existante : source dans `Resources/AppIcon.svg`. L'onglet du haut de l'écran affiche l'icône de **ton** app PokeMMO, lue sur ton Mac comme le fait le Dock ; elle n'est pas incluse dans ConsoleFrame.

## Licence

Code sous licence MIT (voir [LICENSE](LICENSE)). ConsoleFrame n'est pas affilié à PokeMMO ni à Nintendo et ne contient aucun de leurs éléments ; les skins Delta importés restent la propriété de leurs auteurs.
