# ConsoleFrame

Petite app de barre des menus pour macOS (14 ou plus récent). Elle pose une **coque de console portable horizontale** autour de la vraie fenêtre de **PokeMMO**. On joue normalement dans l'écran de la console, et l'ensemble se comporte comme un objet posé sur le bureau.

ConsoleFrame ne fait que **déplacer et redimensionner** la fenêtre du jeu et dessiner la coque autour. Elle ne modifie pas le jeu, n'injecte rien, ne lit pas sa mémoire et ne simule aucune touche ni aucun clic.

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

**Après chaque recompilation**, macOS peut considérer l'app comme nouvelle, et l'autorisation saute (le menu affiche « ⚠︎ Autorisation d'accessibilité requise »). Dans ce cas :

1. dans la liste Accessibilité, sélectionne ConsoleFrame et supprime-la avec le bouton **–** ;
2. relance l'app et accorde de nouveau l'autorisation.

Pour éviter de recommencer à chaque fois (facultatif) : crée un certificat auto-signé de type « Signature de code » dans **Trousseau d'accès → Assistant de certification**, nommé par exemple `ConsoleFrame Dev`. Compile ensuite avec `CODESIGN_IDENTITY="ConsoleFrame Dev" ./build.sh`.

## Utilisation

1. Lance PokeMMO, puis ConsoleFrame (icône de manette dans la barre des menus).
2. La console apparaît autour du jeu. La fenêtre de PokeMMO est placée dans l'écran de la console ; sa barre de titre et ses bords sont cachés sous la coque.
3. Pour jouer :
   - un clic dans l'écran va directement au jeu ;
   - un clic sur la coque met le jeu au premier plan, avec le clavier ;
   - glisser la coque déplace toute la console.
4. Quand tu cliques ailleurs, la console passe derrière tes autres fenêtres. Elle se masque si PokeMMO est réduit, en plein écran, fermé ou sur un autre bureau.

La fenêtre de PokeMMO doit rester ouverte sous la coque, car c'est elle qui affiche le jeu et reçoit le clavier. Elle ne peut donc pas être réduite pendant qu'on joue.

### Menu

| Élément | Rôle |
|---|---|
| Afficher la console (**⌃⌥⌘C**, partout) | Afficher ou masquer la coque |
| Taille | ×2, ×3 (720×480, par défaut) ou ×4 |
| Coque | Violet, Gris, Noir, Transparent fumé, et les skins importés |
| Importer un skin… | Ajouter un fichier `.deltaskin` (version paysage) |
| Replacer la console | Recentrer la console et remettre le jeu dedans |
| Préférences… | Hauteur de la barre de titre, recouvrement, solutions de repli, app cible |
| Solutions de repli | Passage des clics par suivi de la souris ; console toujours au premier plan |
| Diagnostic | Copier un rapport dans le presse-papiers |
| Ouvrir au démarrage | Lancer ConsoleFrame à l'ouverture de session |

### Réglages fins

- **Une bande de barre de titre est visible** en haut de l'écran : augmente « Hauteur de la barre de titre » dans les Préférences.
- **On voit un coin arrondi ou un bord** : augmente « Recouvrement ».
- **Un clic dans l'écran n'arrive pas au jeu** : active « Passage des clics par suivi de la souris ». ConsoleFrame l'active d'ailleurs toute seule si elle détecte le problème.
- **La coque passe derrière le jeu** : active « Garder la console toujours au premier plan ».
- **Pour tester sans PokeMMO** : mets « TextEdit » comme app cible dans les Préférences.

### Skins Delta

**Importer un skin…** accepte un fichier `.deltaskin` (archive zip avec `info.json`). La version paysage est choisie automatiquement : iPad si elle existe, sinon iPhone. L'image du skin sert de coque, l'écran devient le trou et les boutons du skin sont ignorés. Les skins importés sont rangés dans `~/Library/Application Support/ConsoleFrame/Skins`.

## Diagnostic

Menu **Diagnostic** : le rapport copié contient les apps et fenêtres détectées (PID, nom, bundle, numéro, position, taille), l'état de l'autorisation, les réglages et le journal récent. Colle-le tel quel quand tu signales un problème.

## Développement

- Swift Package (`Package.swift`), sans projet Xcode. Compiler : `swift build`. Tests : `swift test`.
- `./build.sh` : compile en release, assemble `dist/ConsoleFrame.app` (LSUIElement), puis la signe.
- Un workflow GitHub Actions compile chaque push sur macOS et publie `ConsoleFrame.zip`.

## Licence

Code sous licence MIT (voir [LICENSE](LICENSE)). ConsoleFrame n'est pas affilié à PokeMMO ni à Nintendo et ne contient aucun de leurs éléments ; les skins Delta importés restent la propriété de leurs auteurs.
