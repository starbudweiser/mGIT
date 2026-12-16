# mGIT — Référence CLI & Serveur MCP

Version 1.0.0 · Pilotage par ligne de commande et agents IA (Antigravity, Claude, Gemini)

---

## 1. Principe de fonctionnement

Le binaire compagnon `mgit-cli` embarqué dans `mGIT.app/Contents/MacOS/mgit-cli` assure deux modes :

- **Mode CLI** : `mgit <commande> [options]` avec sortie texte lisible ou JSON structuré (`--json`).
- **Mode MCP** : `mgit mcp` démarre un serveur JSON-RPC 2.0 sur `stdio` (protocole `2024-11-05`).

### Mode connecté et mode autonome
- Si `mGIT.app` est ouverte (ou lancée en **mode silencieux**), `mgit-cli` relaie les commandes via le socket Unix local `~/Library/Application Support/mGIT/mgit.sock` (`0600`). L'interface se met à jour en direct.
- Si `mGIT.app` est fermée, `mgit-cli` exécute les commandes Git directement sur le même registre `repositories.json` et journalise chaque appel dans `agent_calls.jsonl`.

---

## 2. Installation du CLI et configuration MCP

### Installer la commande globale `mgit`
Dans **Réglages → CLI & MCP**, cliquez sur **Installer dans le PATH**, ou exécutez :

```sh
ln -sf "/Users/stephan/Applications/Applications Personnelles/mGIT.app/Contents/MacOS/mgit-cli" /usr/local/bin/mgit
```

### Déclarer le serveur MCP (Antigravity, Claude Desktop, Claude Code, Gemini CLI)

```json
{
  "mcpServers": {
    "mgit": {
      "command": "/Users/stephan/Applications/Applications Personnelles/mGIT.app/Contents/MacOS/mgit-cli",
      "args": ["mcp"]
    }
  }
}
```

---

## 3. Sécurité et garde-fous pour agents IA

Par rapport à l'exécution directe de commandes shell `git` :

- Les opérations destructrices hors cadre (`git push --force`, `git reset --hard`, `git clean -fd`, réécriture d'historique) ne sont pas exposées.
- Les actions sensibles (`mgit_push`, `mgit_discard`, `mgit_delete_branch`) sont soumises au réglage **Confirmer avant push ou action destructrice** (activé par défaut) :
  - Fenêtre ouverte : bannière **Autoriser / Refuser** dans mGIT.
  - Mode silencieux ou appli fermée : action refusée proprement avec message explicite.
- Rien n'est global par défaut : `stage`, `unstage` et `discard` exigent des fichiers ou `--all` (`all: true` en MCP).
- `-h` ou `--help`, sur n'importe quelle commande, affiche l'aide sans rien exécuter. Une option, un paramètre ou un argument non reconnu est refusé, et un dépôt introuvable n'est jamais remplacé par un autre. Après `--`, tout est lu comme un nom de fichier.
- Tous les appels (source `mcp` ou `cli`, méthode, résumé, statut) sont enregistrés en JSON Lines dans `~/Library/Application Support/mGIT/agent_calls.jsonl`.

---

## 4. Catalogue complet des commandes CLI et outils MCP

### Dépôts et pilotage de l'interface

| Commande CLI (`mgit …`) | Outil MCP | Rôle |
| --- | --- | --- |
| `repos [--json]` | `mgit_list_repos` | Liste les dépôts enregistrés |
| `open <dépôt\|chemin>` | `mgit_select_repo` | Sélectionne un dépôt actif |
| `add <chemin>` | `mgit_add_repo` | Ajoute un dépôt local au registre |
| `clone <url> <dest>` | `mgit_clone_repo` | Clone un dépôt et l'enregistre |
| `ui <changes\|history\|map\|prs\|show\|hide> [--file <chemin>]` | `mgit_open_view` | Change la vue (dont la Carte GitUp), affiche un fichier ou masque/affiche la fenêtre |
| `logs [-n 20] [--json]` | `mgit_agent_logs` | Lit les derniers appels enregistrés dans `agent_calls.jsonl` |

### Carte visuelle et commandes GitUp

| Commande CLI (`mgit …`) | Outil MCP | Rôle |
| --- | --- | --- |
| `graph [-n 120] [--json]` | `mgit_graph` | Graphe topologique complet (nœuds, pistes, arêtes, badges refs) |
| `cherry-pick <sha>` | `mgit_cherry_pick` | Applique un commit précis sur la branche courante |
| `rebase <cible>` | `mgit_rebase` | Rebase la branche courante (protégé en MCP) |
| `reset <sha> [--soft\|--mixed]` | `mgit_reset` | Déplace `HEAD` vers un commit (`mixed` protégé en MCP) |
| `squash <nb> -m <msg>` | `mgit_squash` | Fusionne les N derniers commits en un seul |
| `tag [list\|create <nom> [sha]\|delete <nom>]` | `mgit_list_tags`, `mgit_create_tag`, `mgit_delete_tag` | Gestion des tags (`delete` protégé en MCP) |
| `reflog [-n 25] [--json]` | `mgit_reflog` | Historique des déplacements `HEAD` |

### Lecture Git

| Commande CLI (`mgit …`) | Outil MCP | Rôle |
| --- | --- | --- |
| `status [--repo <chemin>] [--json]` | `mgit_status` | Branche, avance/retard et fichiers modifiés |
| `diff [fichier] [--staged] [--json]` | `mgit_diff` | Diff unifié global ou ciblé |
| `log [-n 20] [--json]` | `mgit_log` | Historique des derniers commits |
| `show <sha> [--json]` | `mgit_show_commit` | Diff structuré d'un commit |

### Staging et commits

| Commande CLI (`mgit …`) | Outil MCP | Rôle |
| --- | --- | --- |
| `stage <fichiers…> \| --all` | `mgit_stage` (`paths` ou `all`) | Indexe des fichiers, ou tout avec `--all` |
| `unstage <fichiers…> \| --all` | `mgit_unstage` (`paths` ou `all`) | Désindexe des fichiers, ou tout avec `--all` |
| `discard <fichiers…> \| --all` | `mgit_discard` (`paths` ou `all`) | Écarte les modifications locales (protégé en MCP) |
| `commit -m <msg> [-b <desc>] [--amend]` | `mgit_commit` | Crée ou modifie un commit |
| `undo` | `mgit_undo_last_commit` | Annule le dernier commit (`reset --soft HEAD~1`) |

### Branches, Stash, Synchronisation et Pull Requests

| Commande CLI (`mgit …`) | Outil MCP | Rôle |
| --- | --- | --- |
| `branches [--json]` | `mgit_list_branches` | Liste les branches locales |
| `branch <nom>` | `mgit_create_branch` | Crée et active une branche |
| `checkout <branche>` | `mgit_checkout_branch` | Bascule sur une branche |
| `merge <branche>` | `mgit_merge_branch` | Fusionne une branche |
| — | `mgit_delete_branch` | Supprime une branche locale (protégé en MCP) |
| `stash [list\|push\|pop]` | `mgit_stash_list`, `mgit_stash_push`, `mgit_stash_pop` | Gère les remises |
| `fetch` / `pull` / `push` | `mgit_fetch`, `mgit_pull`, `mgit_push` | Synchronise avec `origin` (`push` protégé en MCP) |
| `pr list` / `pr create --title …` | `mgit_list_prs`, `mgit_create_pr` | Liste ou crée des Pull Requests GitHub via `gh` |

---

## 5. Exemples rapides

```sh
# Statut JSON sur le dépôt courant
mgit status --json

# Ouvrir un diff précis dans la fenêtre
mgit ui changes --file Sources/GitRunner.swift

# Indexer et valider un commit
mgit stage Sources/GitRunner.swift
mgit commit -m "Corriger le parseur de statut"

# Masquer la fenêtre tout en gardant le pont MCP actif
mgit ui hide

# Consulter les 10 derniers appels agents
mgit logs -n 10
```
