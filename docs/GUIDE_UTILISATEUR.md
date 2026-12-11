# mGIT — Guide utilisateur

Version 1.0.0 · macOS 14+ (Apple Silicon) · DESKTOP MAC TOOLKIT

---

## 1. Présentation

mGIT est un client Git natif pour macOS conçu pour deux usages complémentaires :

1. **Pilotage par agents IA et scripts** via le serveur MCP intégré (`mgit mcp`) et le binaire CLI (`mgit`), avec garde-fou de sécurité sur les actions irréversibles et journalisation complète.
2. **Contrôle visuel rapide** dans une interface native SwiftUI/AppKit au design Flat Mat (thèmes Sombre et Clair sable, accent orange sable, 4 langues : français, anglais, espagnol, italien).

mGIT s'appuie directement sur `git` (local) et `gh` (GitHub CLI authentifié pour les Pull Requests). Aucune donnée ne transite par un serveur tiers.

---

## 2. Installation et premier lancement

- L'application est installée dans `~/Applications/Applications Personnelles/mGIT.app`, signée et notarisée (Developer ID).
- Au premier lancement sans dépôt enregistré, l'écran d'accueil propose trois entrées :
  - **Ajouter un dépôt local** : sélectionne un dossier contenant `.git`.
  - **Scanner un dossier** : détecte automatiquement tous les dépôts Git d'un répertoire (par exemple `APPLICATIONS`).
  - **Cloner GitHub** / **Nouveau dépôt** : clone une URL ou un identifiant `utilisateur/depot`, ou initialise un nouveau dépôt `main`.

---

## 3. Interface principale

![Fenêtre principale mGIT en mode sombre](images/screenshot-dark.png)

### Barre supérieure dynamique
Alignée sur la même ligne horizontale que les trois boutons de fenêtre macOS, elle adapte automatiquement la position de ses pastilles à la vue active :
- En vue 2 colonnes (**Modifications**, **Historique**, **Pull Requests**), les pastilles `Dépôt courant` et `Branche courante` s'alignent sur le bord gauche de la zone principale (`328 px`).
- En vue **Carte visuelle** pleine largeur, elles glissent en ressort pour se rapprocher juste après `mGIT`.
- **Raccourcis à droite** : `Carte` (mapping visuel GitUp), `PR` (Pull Requests GitHub), `>_` (ouvrir dans le Terminal), `⚙` (Réglages).

### Carte visuelle (façon GitUp) et tiroir droit glissant
Accessible par l'icône de graphe à gauche de `PR` (ou `mgit ui map`) :
- **Graphe topologique pleine largeur** : en-têtes de pistes colorées (`main`, branches locales), pistes espacées avec courbes de Bézier `4 px` en palette pastel, gros nœuds cerclés avec halo sur `HEAD`, connecteurs horizontaux et lignes à 2 niveaux (sujet + badges, SHA + auteur + date).
- **Tiroir droit glissant (`540 px`)** : s'ouvre en ressort au clic sur n'importe quel commit (ou via le bouton `Inspecteur`) par-dessus la Carte, avec 6 actions directes (`Checkout`, `Branche ici`, `Tag`, `Cherry-pick`, `Rebase ici`, `Reset soft`) et le diff complet du commit.
- **Undo / Redo, Squash & Reflog** : pile d'annulation/rétablissement des opérations Git dans la barre d'outils de la Carte, bouton `Squash (2)` et popover `Reflog` pour restaurer un état `HEAD@{n}` en un clic.

![Carte visuelle GitUp avec tiroir droit glissant](images/map-drawer-open.png)

### Colonne gauche (320 px)
- **Onglet Modifications** : filtre en temps réel, case globale de sélection, liste des fichiers avec indicateurs pastel (`M` modifié, `A` ajouté, `D` supprimé) et compteurs `+N −M`.
- **Zone de commit** : résumé obligatoire, description facultative, bouton `Valider sur <branche>`, liens `Annuler le dernier commit` (`reset --soft HEAD~1`) et `Remiser (Stash)` / `Restaurer le stash`.
- **Onglet Historique** : recherche dans les commits par message, auteur ou SHA court.

### Zone principale (Diff, Historique, Pull Requests)
- **Diff unifié ou côte à côte** : bascule instantanée en haut à droite, coloration pastel des ajouts/suppressions, numéros de ligne alignés (`tabular-nums`).
- **Actions par bloc (hunk)** : `Indexer ce bloc` (`git apply --cached`) et `Écarter` (`git apply -R`) directement dans l'en-tête de chaque bloc `@@`.
- **Barre d'état** : branche amont, avance/retard, état du pont `CLI / MCP actif`, encodage et version de `git`.

![Fenêtre principale mGIT en mode clair sable](images/screenshot-light.png)

---

### Statistiques

L'icône graphique montre, pour vos dépôts publics, les téléchargements, les visites, la provenance des visiteurs et les étoiles. Un clic sur un dépôt ouvre sa fiche. GitHub ne garde les visites que 14 jours ; mGIT les relève chaque jour tant qu'il est ouvert et conserve l'historique.

### Retours

L'icône bulle réunit les tickets, propositions de code et discussions ouverts par d'autres sur vos dépôts publics. « Publier sur GitHub » envoie votre réponse aussitôt. Le suivi, le type, la version corrigée et la note privée restent sur votre Mac.

Les deux panneaux demandent la commande `gh`, connectée à votre compte.

#### L’agent

L’onglet « Agent », à côté de « Suivi », demande à Claude Code (à installer au préalable) de t’aider. Il résume un retour, cherche la cause dans le code et propose une réponse, que tu places dans ta zone de réponse. « Préparer les réponses » rédige un brouillon pour chaque retour en attente sans toucher à ce que tu as déjà écrit. « Plan de mise à jour » propose une version, les retours concernés, les étapes et les notes de version ; tu peux suivre ces retours, copier le plan ou l’ouvrir dans Claude Code en mode plan.

L’agent ne fait que lire et rédiger : il ne modifie rien et ne publie rien. Les retours qu’il traite, et le code si la case est cochée, sont envoyés à Anthropic par ton compte Claude et comptent dans ton abonnement. Relis chaque brouillon avant de publier.

## 4. Réglages et mode silencieux

Ouvrir avec `⌘,` ou le bouton `⚙` en haut à droite.

![Fenêtre Réglages CLI et MCP](images/settings-dark.png)

- **Général** : choix du thème (`Clair sable`, `Sombre`, `Auto`), langue (`Système`, `Français`, `English`, `Español`, `Italiano`), éditeur externe (`Cursor`, `Visual Studio Code`, `Xcode`, `Zed`, `TextEdit`).
- **Git** : lecture de l'identité globale (`user.name`, `user.email`) et de l'état du compte GitHub `gh`.
- **CLI & MCP** :
  - **Installer dans le PATH** : crée le lien symbolique `/usr/local/bin/mgit` (ou `~/.local/bin/mgit`) vers `mGIT.app/Contents/MacOS/mgit-cli`.
  - **Activer le pont CLI / MCP temps réel** : écoute sur `~/Library/Application Support/mGIT/mgit.sock` (permissions `0600`).
  - **Mode silencieux (arrière-plan)** : démarre sans ouvrir de fenêtre ni prendre le focus, et garde le pont actif après fermeture de la fenêtre (`⌘W`). Un clic sur l'icône du Dock ou la commande `mgit ui show` rouvre l'interface à tout moment.
  - **Confirmer avant push ou action destructrice** : demande une validation explicite dans mGIT avant `push`, `discard` ou suppression de branche via MCP. En mode silencieux sans fenêtre visible, ces actions sont bloquées par sécurité.
- **Mises à jour** : recherche quotidienne dans les releases GitHub `starbudweiser/mGIT`, vérification de la signature Developer ID (`35KLMK53PN`) et installation automatique optionnelle.

---

## 5. Raccourcis et fichiers de données

| Élément | Emplacement |
| --- | --- |
| Application installée | `~/Applications/Applications Personnelles/mGIT.app` |
| Binaire CLI / MCP | `mGIT.app/Contents/MacOS/mgit-cli` |
| Liste des dépôts | `~/Library/Application Support/mGIT/repositories.json` |
| Socket Unix local | `~/Library/Application Support/mGIT/mgit.sock` |
| Journal des appels agents | `~/Library/Application Support/mGIT/agent_calls.jsonl` |
| Données de l'édition Dev | `~/Library/Application Support/mGIT Dev/` |

---

## À propos

- **Auteurs** : Starbudweiser & Gemini (Google)
- **Collection** : DESKTOP MAC TOOLKIT
- **Licence** : MIT. © 2026 Starbudweiser.
- **Soutenir le projet** : https://github.com/sponsors/starbudweiser
