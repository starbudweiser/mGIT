# Architecture de mGIT

Client Git natif macOS (style GitHub Desktop), en design **Flat Mat** (palette pastel, accent **orange sable** `#e8a872` sombre / `#d6935c` clair sable), avec **pilotage CLI** (`mgit`) et **serveur MCP** (`mgit mcp`) intégrés.

---

## 1. Pile technique et packaging

- **Application macOS** : Swift 6, SwiftUI + AppKit (macOS 14+), construite via Swift Package Manager (`Package.swift`) et empaquetée en `mGIT.app`.
- **Identifiants de paquet** :
  - Production : `fr.stephan.mgit` → installée dans `~/Applications/Applications Personnelles/mGIT.app`
  - Développement : `fr.stephan.mgit.dev` (dossier de données isolé `~/Library/Application Support/mGIT.dev`, remis à zéro pour les essais)
- **Zéro dépendance réseau tierce** : toutes les opérations Git passent par `/usr/bin/git` (ou `git` du PATH) et les opérations GitHub (clonage rapide, Pull Requests) par `gh` CLI authentifié.
- **Internationalisation** : 4 langues dès la v1 (`fr`, `en`, `es`, `it`), mêmes clés dans les quatre dictionnaires, langue du système (repli sur `en`).
- **Mises à jour automatiques** : reprise du modèle `mBACKUP` (`Updater.swift`, clés `upd.*`, vérification signature Developer ID).

---

## 2. Architecture des modules

```
mGIT/
├── Package.swift                 # 2 produits exécutables : mGIT (GUI) et mgit (CLI + serveur MCP stdio)
├── Sources/
│   ├── mGIT/
│   │   ├── App/
│   │   │   ├── mGITApp.swift         # Point d'entrée, menus macOS, raccourcis (⌘1..⌘3, ⌘K, ⇧⌘P, ⌘,)
│   │   │   ├── AppDelegate.swift     # Fenêtre Flat Mat, centrage au lancement, mode --silent / --capture
│   │   │   └── AppState.swift        # État central @Observable (dépôt actif, statut, diff, branches, PR, MCP)
│   │   ├── Theme/
│   │   │   ├── Theme.swift           # Couleurs Flat Mat pastel + orange sable (sombre & clair sable), .mat()
│   │   │   ├── AboutWindow.swift     # Fenêtre À propos (modèle Socle, 356 px, ♥ Soutenir le projet)
│   │   │   └── Updater.swift         # Vérification releases GitHub + signature Developer ID
│   │   ├── Git/
│   │   │   ├── GitRunner.swift       # Exécution Process asynchrone non bloquante (git & gh)
│   │   │   ├── StatusParser.swift    # Parseur git status --porcelain=v2 --branch
│   │   │   ├── DiffParser.swift      # Parseur diff unifié + projection côte à côte + hunks indexables
│   │   │   ├── RepoStore.swift       # Liste des dépôts (repositories.json), scan de dossier, FSEvents watcher
│   │   │   └── Models.swift          # Repo, FileChange, DiffHunk, CommitItem, BranchItem, PullRequestItem
│   │   ├── MCP/
│   │   │   └── MCPBridgeServer.swift # Serveur Unix socket local (mgit.sock), journal d'appels, garde-fou UI
│   │   ├── Views/
│   │   │   ├── MainWindowView.swift
│   │   │   ├── TopBarView.swift      # Grille 320px | 1fr, pastilles alignées sur la zone principale
│   │   │   ├── SidebarView.swift     # Onglets Modifications / Historique + filtre + liste + CommitComposer
│   │   │   ├── DiffView.swift        # Vue Unifié / Côte à côte, actions par bloc (Indexer / Écarter)
│   │   │   ├── HistoryDetailView.swift
│   │   │   ├── BranchesPopover.swift
│   │   │   ├── RepositoriesSheet.swift
│   │   │   ├── PullRequestsView.swift
│   │   │   ├── SettingsWindow.swift  # 620 px : Général, Git, MCP / IA, Mises à jour
│   │   │   └── EmptyWelcomeView.swift
│   │   └── I18n/
│   │       └── L10n.swift            # Clés fr / en / es / it
│   └── mgit-cli/
│       ├── main.swift                # Binaire unique mgit (Contents/MacOS/mgit) : sous-commandes CLI + `mgit mcp`
│       ├── CLIHandler.swift          # Sous-commandes CLI (sortie texte lisible ou --json)
│       └── MCPStdioServer.swift      # Serveur MCP JSON-RPC 2.0 sur stdio (`mgit mcp`)
├── build_app.sh                      # Compile mGIT + mgit, assemble .app, appelle DEV/_TOOLS/sign_app.sh
└── release.sh                        # Archive, notarise (DEV/_TOOLS/notarize_app.sh), publie release GitHub
```

---

## 3. Pilotage CLI (`mgit`) et serveur MCP (`mgit mcp`)

### Binaire compagnon unique et pont temps réel
- **Un seul binaire** : `mGIT.app/Contents/MacOS/mgit`, installable dans le PATH (`/usr/local/bin/mgit` ou `~/.local/bin/mgit`) en un clic depuis **Réglages → CLI & MCP**.
- **Mode CLI** : `mgit <commande> [options]` avec drapeau `--json` sur toutes les commandes pour le scripting et les agents.
- **Mode MCP** : `mgit mcp` démarre le serveur **MCP JSON-RPC 2.0 sur `stdio`** (compatible Antigravity, Claude Code, Claude Desktop, Gemini CLI).
- **Pont temps réel avec l'interface** :
  - `mGIT.app` écoute sur le socket Unix local `~/Library/Application Support/mGIT/mgit.sock` (permissions `0600`, utilisateur courant uniquement).
  - Quand l'appli est ouverte, `mgit` (en CLI comme en MCP) relaie l'action vers `MCPBridgeServer` : la fenêtre se met à jour en direct (changement de dépôt, ouverture d'un fichier dans le diff, rafraîchissement après commit).
  - Quand l'appli est fermée, `mgit` exécute les commandes directement en mode autonome sur le même `repositories.json`.

### Correspondance CLI ↔ Outils MCP

| Catégorie | Commandes CLI (`mgit …`) | Outils MCP (`mgit mcp`) |
| --- | --- | --- |
| Dépôts & UI | `repos`, `open <dépôt\|chemin>`, `add <chemin>`, `clone <url> [dossier]`, `ui <changes\|history\|prs> [--file <chemin>]` | `mgit_list_repos`, `mgit_select_repo`, `mgit_add_repo`, `mgit_clone_repo`, `mgit_open_view` |
| Lecture Git | `status`, `diff [fichier] [--staged]`, `log [-n 20]`, `show <sha>` | `mgit_status`, `mgit_diff`, `mgit_log`, `mgit_show_commit` |
| Staging & Commit | `stage <fichiers\|--all>`, `unstage <fichiers\|--all>`, `discard <fichiers>`, `commit -m <msg> [-b <desc>] [--amend]`, `undo` | `mgit_stage`, `mgit_unstage`, `mgit_discard`, `mgit_commit`, `mgit_amend_commit`, `mgit_undo_last_commit` |
| Branches & Stash | `branches`, `branch <nom>`, `checkout <nom>`, `merge <nom>`, `stash [list\|push\|pop]` | `mgit_list_branches`, `mgit_create_branch`, `mgit_checkout_branch`, `mgit_merge_branch`, `mgit_stash_list`, `mgit_stash_push`, `mgit_stash_pop` |
| Sync & GitHub | `fetch`, `pull`, `push`, `pr list`, `pr create` | `mgit_fetch`, `mgit_pull`, `mgit_push`, `mgit_list_prs`, `mgit_create_pr` |

### Garde-fous de sécurité
- Réglage activé par défaut : **« Confirmer avant push ou action destructrice »** (`push`, `discard`, suppression de branche) pour les appels MCP (en CLI interactif, option `--yes` disponible).
- Quand un agent appelle une action protégée, `mGIT` affiche une bannière de confirmation dans l'interface ; l'appel attend la validation ou le refus.
- Journal complet des appels CLI / MCP consultable dans **Réglages → CLI & MCP**.

---

## 4. Flux de données

1. **Modification sur disque** → `FSEvents` (debounced 250 ms) → `GitRunner.status` + `aheadBehind` → mise à jour `AppState` → rafraîchissement de la barre latérale et du diff actif.
2. **Action utilisateur ou appel MCP** → commande asynchrone `GitRunner` → journalisation (si MCP) → rafraîchissement immédiat de `AppState`.
3. **Persistance** : `~/Library/Application Support/mGIT/repositories.json` (dépôts enregistrés) et `UserDefaults` (thème, langue, éditeur externe, options MCP, mises à jour).
