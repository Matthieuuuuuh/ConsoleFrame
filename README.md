# ConsoleFrame

Petite app de barre des menus pour macOS (14 ou plus récent). Elle pose une **coque de console portable horizontale** autour de la vraie fenêtre de **PokeMMO**. On joue normalement dans l'écran de la console.

ConsoleFrame ne fait que **déplacer** (et, si tu le demandes, **redimensionner**) la fenêtre du jeu, dessiner la coque autour et, en mode flottant, **afficher une copie vidéo** de la fenêtre (comme un logiciel de capture). Elle ne modifie pas le jeu, n'injecte rien, ne lit pas sa mémoire et ne simule aucune touche ni aucun clic.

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

## Autorisation « Enregistrement de l'écran » (mode flottant)

Le mode **Flottante** affiche une copie vidéo du jeu dans la console quand tu travailles dans une autre app. macOS demande alors l'autorisation **Enregistrement de l'écran et de l'audio système** : active ConsoleFrame dans **Réglages Système → Confidentialité et sécurité**, puis relance l'app si macOS le propose. Seule la fenêtre de PokeMMO est capturée, rien n'est enregistré ni envoyé. macOS peut redemander cette autorisation de temps en temps, et après chaque recompilation (comme pour l'accessibilité).

Le mode **Posée** n'a pas besoin de cette autorisation.

## Utilisation

1. Lance PokeMMO, puis ConsoleFrame (icône de manette dans la barre des menus).
2. **La console se cale autour de la fenêtre de PokeMMO, à sa taille actuelle** : le jeu n'est ni réduit ni rogné, toute son interface reste visible. Seuls la barre de titre et les bords de la fenêtre sont cachés sous la coque.
3. Pour jouer :
   - un clic dans l'écran va directement au jeu ;
   - un clic sur la coque met le jeu au premier plan, avec le clavier ;
   - glisser la coque déplace toute la console (le jeu suit).
4. Si PokeMMO bouge ou change de taille (par exemple avec un raccourci de gestion des fenêtres), la console le suit. Elle se masque si PokeMMO est réduit, en plein écran, fermé ou sur un autre bureau.

La fenêtre de PokeMMO doit rester ouverte sous la coque, car c'est elle qui affiche le jeu et reçoit le clavier.

### Deux modes

| Mode | Comportement |
|---|---|
| **Posée sur le bureau** (par défaut) | La console se comporte comme une fenêtre normale : quand tu cliques dans une autre app, elle passe derrière, comme un widget rangé sur le bureau. |
| **Flottante au-dessus des apps** | La console reste toujours devant, comme l'Aide-mémoire. Quand une autre app est au premier plan, l'écran continue d'afficher le jeu (copie vidéo). Un clic sur la console te rend la main sur le jeu. |

### Taille de l'écran

Par défaut, **« Ajuster à l'écran du Mac »** : la fenêtre du jeu prend la plus grande taille pour laquelle **toute la console (coque ou skin) tient à l'écran**, aux proportions de l'écran de la coque. Plus un skin a de boutons sur les côtés, plus l'écran du jeu est petit : un skin iPad laisse en général plus de place au jeu qu'un skin iPhone.

Autres choix : **« Suivre la taille de PokeMMO »** (ConsoleFrame ne touche pas à la taille du jeu, mais la coque peut alors sortir de l'écran) ou une largeur fixe (960 à 1440 pt).

### Menu

| Élément | Rôle |
|---|---|
| Afficher la console (**⌃⌥⌘C**, partout) | Afficher ou masquer la coque |
| Mode | Posée sur le bureau, ou flottante au-dessus des apps |
| Taille de l'écran | Ajuster à l'écran du Mac (par défaut), suivre PokeMMO, ou une largeur fixe |
| Coque | Skins importés (en premier), import, suppression ; coques intégrées de secours |
| Trouver des skins | Liens vers les galeries de skins de la communauté |
| Replacer la console | Recentrer la console sur l'écran où se trouve la souris |
| Préférences… | Mode, barre de titre, recouvrement, passage des clics, app cible |
| Diagnostic | Copier un rapport dans le presse-papiers |
| Ouvrir au démarrage | Lancer ConsoleFrame à l'ouverture de session |

### Réglages fins

- **Une bande de barre de titre est visible** en haut de l'écran : dans les Préférences, décoche la mesure automatique et augmente la hauteur.
- **On voit un coin arrondi ou un bord** : augmente un peu « Recouvrement » (3 pt par défaut ; plus haut, l'interface du jeu est rognée).
- **Un clic dans l'écran n'arrive pas au jeu** : active « Passage des clics par suivi de la souris ». ConsoleFrame l'active d'ailleurs toute seule si elle détecte le problème.
- **Pour tester sans PokeMMO** : mets « TextEdit » comme app cible dans les Préférences.

## Skins de la communauté

ConsoleFrame utilise les skins créés pour l'émulateur **Delta** (fichiers `.deltaskin`) : il en existe des centaines, faits par la communauté. Ils ne sont pas inclus dans l'app (ils appartiennent à leurs auteurs) : tu les télécharges toi-même.

1. Menu **Trouver des skins** : ouvre une galerie (Delta Docs, GitHub…) et télécharge un skin **avec une version paysage** (horizontale).
2. Pour l'installer, au choix : double-clic sur le fichier `.deltaskin` dans le Finder, glisser-déposer sur la console, ou **Coque → Importer des skins…** (plusieurs fichiers à la fois).
3. Le skin s'applique aussitôt et reste disponible dans **Coque**.

La version paysage est choisie automatiquement (iPad si elle existe, sinon iPhone). L'image du skin sert de coque, son écran accueille le jeu : si les proportions diffèrent, le skin est agrandi pour que le jeu tienne en entier (bandes noires éventuelles dans l'écran du skin). Les boutons du skin sont décoratifs. Les skins sont rangés dans `~/Library/Application Support/ConsoleFrame/Skins`.

## Diagnostic

Menu **Diagnostic** : le rapport copié contient les apps et fenêtres détectées (PID, nom, bundle, numéro, position, taille), l'état des autorisations, le mode, la taille suivie, l'état de la copie vidéo, les réglages et le journal récent. Colle-le tel quel quand tu signales un problème.

## Développement

- Swift Package (`Package.swift`), sans projet Xcode. Compiler : `swift build`. Tests : `swift test`.
- `./build.sh` : compile en release, assemble `dist/ConsoleFrame.app` (LSUIElement), puis la signe.
- Un workflow GitHub Actions compile chaque push sur macOS et publie `ConsoleFrame.zip`.

## Licence

Code sous licence MIT (voir [LICENSE](LICENSE)). ConsoleFrame n'est pas affilié à PokeMMO ni à Nintendo et ne contient aucun de leurs éléments ; les skins Delta importés restent la propriété de leurs auteurs.
