# Guide de PokePad

[← Retour au README](../README.md)

- [Comment ça marche](#comment-ça-marche)
- [Utilisation](#utilisation)
- [Position de la console](#position-de-la-console)
- [Taille de la console et zoom du jeu](#taille-de-la-console-et-zoom-du-jeu)
- [Le menu](#le-menu)
- [Skins de la communauté](#skins-de-la-communauté)
- [Réglages fins](#réglages-fins)
- [Dépannage](#dépannage)
- [Diagnostic](#diagnostic)

## Comment ça marche

L'interface de PokeMMO ne sait pas rétrécir : dans une petite fenêtre, elle est coupée. PokePad laisse donc la **vraie fenêtre** de PokeMMO à une taille confortable et la **range dans un coin de l'écran**, presque entièrement hors de l'écran (il en reste un point visible, pour que macOS continue de l'afficher). La console montre une **copie vidéo réduite** de cette fenêtre, comme le ferait un logiciel de capture.

PokePad n'envoie jamais de clic ni de touche au jeu. Un clic dans la copie ne peut donc pas atteindre PokeMMO : c'est pour ça qu'on fait apparaître la vraie fenêtre le temps des actions à la souris. Quand tu quittes PokePad ou que tu masques la console, la fenêtre du jeu revient au milieu de l'écran.

## Utilisation

1. Lance PokePad. Son icône apparaît dans la **barre des menus** : c'est **l'icône de PokeMMO** (celle de l'app installée sur ton Mac).
   - Une **manette** veut dire que PokeMMO n'est pas ouvert.
   - Un **triangle** veut dire qu'une autorisation manque (voir [Dépannage](#dépannage)).
2. **Clic sur l'icône PokeMMO** : la console **sort de l'icône** en grandissant, et **le clavier commande le jeu**.
3. **Clic à côté de la console** (ou sur l'icône) : elle **rentre dans l'icône** et l'app que tu utilisais reprend la main.
4. **Clic droit sur l'icône** (ou ⌥-clic) : le menu de PokePad.

Dans la console :

| Geste | Effet |
|---|---|
| Clic sur la console | Remet PokeMMO au premier plan (clavier) |
| Tirer un coin (cliquer, garder appuyé, glisser) | Change la taille ; la console reste accrochée en haut. Un simple clic dans un coin ne change rien. |
| Pincer le trackpad sur la console | Change la taille |
| Double-clic | Fait apparaître la **vraie fenêtre** de PokeMMO au milieu de l'écran, pour la souris (connexion, menus, chat). La console se range pendant ce temps. |
| Glisser un fichier `.deltaskin` | Importe le skin et l'applique |

La vraie fenêtre se range toute seule dès que tu passes à une autre app. Tu peux aussi cliquer sur l'icône PokeMMO de la barre des menus : la console ressort.

## Position de la console

| Position | Comportement |
|---|---|
| **Rangée en haut de l'écran** (par défaut) | L'icône PokeMMO de la barre des menus ouvre la console (elle en sort) ; un clic à côté la referme (elle y rentre). |
| **Posée sur le bureau** | Une petite console (environ 1/8 de l'écran) en bas à droite, qui se comporte comme une fenêtre normale : quand tu cliques dans une autre app, elle passe derrière. Glisser la console la déplace. |
| **Flottante au-dessus des apps** | La console reste toujours devant, comme l'Aide-mémoire. Le jeu continue de s'y afficher pendant que tu travailles ailleurs. |

## Taille de la console et zoom du jeu

Deux réglages indépendants :

- **Taille de la console** : la place que prend la console sur ton écran. **Petite**, **Moyenne** (par défaut) ou **Grande** ; ou **sur mesure** en tirant un coin de la console ou en pinçant le trackpad. Le jeu grandit ou rapetisse avec la console, sans rien changer d'autre.
- **Zoom du jeu** : la taille de tout ce qu'affiche PokeMMO **dans** la console (texte, menus, personnages), sans changer la taille de la console. **Grand** (texte plus gros), **Normal** (conseillé) ou **Petit** (plus de place, texte plus petit).

Pour une **petite console lisible** : zoom **Grand**, puis console **Petite** (ou un coin tiré). Le skin compte aussi : un skin aux bords épais (comme beaucoup de skins Game Boy) laisse un écran deux fois plus petit que la console ; les coques intégrées ont des bords plus fins.

En coulisses, le zoom est la largeur de la **vraie fenêtre** de PokeMMO, copiée dans la console :

| Zoom | Largeur de la vraie fenêtre |
|---|---|
| Grand | 800 pt |
| Normal | 960 pt |
| Petit | 1200 pt |

Plus elle est petite, plus tout est gros dans la console ; sous 800 pt, PokeMMO coupe son interface. Les autres valeurs (880, 1080, 1440 pt, « la plus grande possible », « ne pas toucher à la fenêtre ») sont dans les **Préférences**, section « Zoom du jeu (réglage précis) ».

## Le menu

Clic droit sur l'icône de la barre des menus (ou ⌥-clic) :

| Élément | Rôle |
|---|---|
| Ouvrir / Refermer la console | Rangée en haut : ouvrir ou refermer la console. Autres positions : l'afficher ou la masquer. |
| Lancer PokeMMO | Quand le jeu n'est pas ouvert |
| Montrer la vraie fenêtre | Faire apparaître ou ranger la vraie fenêtre du jeu pour la souris (aussi par double-clic sur la console) |
| Taille de la console | Petite, Moyenne, Grande ; « Sur mesure » se coche quand tu as tiré un coin |
| Pause : rendre la fenêtre du jeu | Range la console et remet la vraie fenêtre de PokeMMO au milieu de l'écran |
| Taille par défaut | Console posée ou flottante : revenir à environ 1/8 de l'écran |
| Position | Rangée en haut de l'écran, posée sur le bureau, ou flottante au-dessus des apps |
| Zoom du jeu | Grand, Normal (conseillé), Petit |
| Coque | Skins importés (en premier), import, suppression, dossier des skins ; coques intégrées |
| Trouver des skins | Liens vers les galeries de skins de la communauté |
| Replacer la console | Console posée ou flottante : retour en bas à droite |
| Préférences… | Position, zoom précis, barre de titre, recouvrement, app cible |
| Diagnostic | Copier un rapport dans le presse-papiers |
| Ouvrir au démarrage | Lancer PokePad à l'ouverture de session (l'app doit être dans **Applications**) |

## Skins de la communauté

PokePad utilise les skins créés pour l'émulateur **Delta** (fichiers `.deltaskin`) : il en existe des centaines, faits par la communauté. Ils ne sont pas inclus dans l'app (ils appartiennent à leurs auteurs) : tu les télécharges toi-même.

1. Menu **Trouver des skins** : ouvre une galerie (Delta Docs, GitHub…) et télécharge un skin **avec une version paysage** (horizontale).
2. Pour l'installer, au choix : double-clic sur le fichier `.deltaskin` dans le Finder, glisser-déposer sur la console, ou **Coque → Importer des skins…** (plusieurs fichiers à la fois).
3. Le skin s'applique aussitôt et reste disponible dans **Coque**.

La version paysage est choisie automatiquement (iPad si elle existe, sinon iPhone). L'image du skin sert de coque et son écran accueille le jeu. Si les proportions diffèrent, le skin est agrandi pour que le jeu tienne en entier (bandes noires éventuelles dans l'écran du skin). Les boutons du skin sont décoratifs.

Les skins sont rangés dans `~/Library/Application Support/PokePad/Skins`.

## Réglages fins

Dans les **Préférences** :

- **Une bande de barre de titre est visible** en haut de l'écran de la console : décoche la mesure automatique et augmente la hauteur.
- **On voit un coin arrondi ou un bord** : augmente un peu « Recouvrement des bords » (3 pt par défaut ; plus haut, l'interface du jeu est rognée).
- **Tester sans PokeMMO** : mets « TextEdit » comme application cible, puis valide avec Entrée ou **Appliquer**.

## Dépannage

### macOS refuse d'ouvrir l'app

L'app est signée « ad hoc », sans certificat Apple. Va dans **Réglages Système → Confidentialité et sécurité**, tout en bas, et clique sur **Ouvrir quand même**. Sur macOS 14, tu peux aussi faire **clic droit → Ouvrir** sur `PokePad.app`, puis confirmer.

### L'icône reste un triangle d'alerte

Une autorisation manque. Le menu (clic sur le triangle) propose d'ouvrir le bon réglage.

- **Accessibilité** : active **PokePad** dans **Réglages Système → Confidentialité et sécurité → Accessibilité**. Inutile de relancer l'app : elle démarre toute seule dès que l'autorisation est accordée.
- **Enregistrement de l'écran** : active PokePad dans la liste correspondante, puis relance l'app si macOS le propose. macOS peut redemander cette autorisation de temps en temps.

Si l'icône reste un triangle alors que PokePad est cochée : sélectionne-la dans la liste, supprime-la avec le bouton **–**, puis relance l'app.

### Les autorisations disparaissent après une mise à jour ou une recompilation

macOS considère chaque nouvelle version d'une app signée « ad hoc » comme une nouvelle app : l'ancienne autorisation reste affichée mais ne fonctionne plus. Réactive simplement PokePad dans les deux listes. Si tu compiles toi-même, [docs/DEVELOPPEMENT.md](DEVELOPPEMENT.md#garder-les-autorisations-entre-deux-builds) explique comment l'éviter.

### « Ouvrir au démarrage » ne fonctionne pas

macOS exige que l'app soit dans le dossier **Applications**. Si le réglage reste « en attente d'approbation », valide-le dans **Réglages Système → Général → Ouverture**.

### La console ne s'affiche pas

La console se cache quand le jeu est masqué (⌘H), réduit dans le Dock, en plein écran ou sur un autre bureau. Le menu indique la raison sur sa première ligne.

## Diagnostic

Menu **Diagnostic** : le rapport copié contient les apps et fenêtres détectées (PID, nom, bundle, numéro, position, taille), l'état des autorisations, la taille et la position de la console et du jeu, l'état de la copie vidéo, les réglages et le journal récent. Colle-le tel quel quand tu [signales un problème](https://github.com/Matthieuuuuuh/PokePad/issues/new/choose).
