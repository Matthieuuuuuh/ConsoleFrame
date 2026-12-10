# Journal des versions

Les versions suivent `VERSION` dans [`build.sh`](build.sh).

## 0.11.0 — 10 décembre 2026

Première version publiée en téléchargement (`PokePad.dmg`).

- L'app s'appelle **PokePad** partout, sans accent : package, dossiers, identifiant `local.pokepad.PokePad`, `.dmg`.
- Les réglages de ConsoleFrame sont repris une fois au premier lancement ; les skins passent dans `Application Support/PokePad/Skins`.
- `build.sh` remplace une ancienne copie `ConsoleFrame.app` ou `PokéPad.app` des Applications et retire leurs anciennes autorisations.
- Préférences : l'application cible s'applique avec Entrée ou le bouton « Appliquer ». Avant, chaque lettre tapée relançait la recherche du jeu, et un nom partiel pouvait désigner une autre app ouverte et déplacer sa fenêtre.
- Compilation sans aucun avertissement avec Swift 6 ; le framework Carbon, inutilisé, n'est plus lié.
- Documentation réorganisée : README court, [guide complet](docs/GUIDE.md), [développement](docs/DEVELOPPEMENT.md), modèles de tickets.

## 0.10.0 — 8 décembre 2026

- Nouvelle icône : le logo rond de PokeMMO transformé en manette.

## 0.9.0 — 8 décembre 2026

- Copie du jeu à **60 images par seconde** (30 avant), affichée directement depuis la file de capture : plus de micro-saccades.
- Fermeture plus fiable : un clic sur l'icône referme toujours la console ; clic dans la marge invisible compté comme « à côté » ; fin d'animation garantie.
- Petite, Moyenne et Grande : passage en douceur d'une taille à l'autre.
- Version toute prête à télécharger : `.dmg` universel publié par la CI à chaque tag.

## 0.8.0 — 8 décembre 2026

- Recliquer pendant l'animation : la console repart dans l'autre sens sans à-coup.
- **Taille de la console** simplifiée : Petite, Moyenne, Grande, ou sur mesure.
- « Résolution du jeu » devient **Zoom du jeu** : Grand (800 pt), Normal (960 pt), Petit (1200 pt).

## 0.7.0 — 8 décembre 2026

- La console **sort de l'icône** de la barre des menus et y rentre (animation Core Animation).
- La dernière image du jeu reste affichée pendant la réouverture.
- Un simple clic dans un coin ne redimensionne plus la console (il faut glisser).
- Retrait de l'onglet sous la barre des menus et des raccourcis clavier globaux.

## 0.6.0 — 8 décembre 2026

- Mode rangé : un clic sur l'icône de la barre des menus ouvre ou referme la console ; clic droit pour le menu.
- Menu « Lancer PokeMMO » quand le jeu n'est pas ouvert, et « Pause » pour rendre la fenêtre du jeu.

## 0.5.0 — 8 décembre 2026

- Nouveau mode par défaut : **console rangée en haut de l'écran**.
- Icône originale de l'app.

## 0.4.0 — 8 décembre 2026

- La vraie fenêtre de PokeMMO reste rangée dans un coin ; **double-clic** pour la montrer au centre de l'écran le temps d'utiliser la souris.
- Plus aucun clic ni touche simulés.

## 0.3.0 — 7 décembre 2026

- **Mini console** (1/8 de l'écran) avec une copie vidéo réduite du jeu, redimensionnable en tirant un coin ou en pinçant le trackpad.

## 0.2.0 — 7 décembre 2026

- La console suit la fenêtre de PokeMMO ; modes **flottant** et **posé**.
- Import des **skins Delta** de la communauté (double-clic, glisser-déposer, import multiple).

## 0.1.0 — 7 décembre 2026

- Première bêta, sous le nom **ConsoleFrame** : app de barre des menus, détection de la fenêtre de PokeMMO, coque dessinée en code, préférences, diagnostic.
