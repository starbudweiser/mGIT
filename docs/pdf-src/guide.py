"""mGIT, document « Guide d'utilisation » (FR | EN)."""
from socle_pdf import *

d = Doc("guide", ("Guide d'utilisation", "User Guide"), "cover-guide.jpg")
d.cover(("Chaque vue de mGIT expliquée pas à pas : diff par bloc, carte visuelle GitUp, CLI JSON et serveur MCP pour agents.",
         "Every view of mGIT explained step by step: hunk diffs, GitUp visual map, JSON CLI and MCP server for agents."))
d.toc()

# 1 -------------------------------------------------------------------------------------------------------------------------------
d.opener("1", ("Modifications et diff", "Changes and diff"),
         ("Relire ses fichiers, indexer bloc par bloc et committer sans quitter le clavier.",
          "Review changed files, stage hunk by hunk and commit without leaving the keyboard."),
         "workspace.jpg", ("Atelier", "Workspace"))

d.add(title(("Atelier", "Workspace"), ("L'espace de travail", "The workspace")) +
      shot_marked("workspace", [(38, 4), (14, 10), (84, 4), (14, 34), (14, 86), (62, 42)],
            [("Sélecteur de dépôt et de branche active, avec création, fusion et bascule immédiate.", "Repository and active branch picker, with instant create, merge and checkout."),
             ("Onglets de la barre latérale : Modifications en cours et Historique des commits.", "Sidebar tabs: active Changes and commit History."),
             ("Actions distantes (Fetch, Pull, Push), accès rapide à la Carte visuelle, aux PR, aux Statistiques, aux Retours, au Terminal et aux Réglages.", "Remote actions (Fetch, Pull, Push), quick access to the Visual Map, PRs, Statistics, Feedback, Terminal and Settings."),
             ("Liste des fichiers modifiés, ajoutés ou supprimés, avec filtre et cases d'indexation rapide.", "List of modified, added or deleted files with filter and quick staging checkboxes."),
             ("Zone de commit : résumé, description longue, annulation du dernier commit et stash.", "Commit composer: summary, extended description, undo last commit and stash."),
             ("Visionneuse de diff avec coloration des ajouts/suppressions et bouton « Indexer ce bloc ».", "Diff viewer with addition/deletion highlighting and per-hunk “Stage hunk” action.")]),
      ("Atelier", "Workspace"))

d.add(title(("Atelier", "Workspace"), ("L'historique des commits", "Commit history")) +
      shot("history", ("L'onglet Historique liste les commits de la branche, du plus récent au plus ancien. Un clic affiche le message, l'auteur et le diff complet du commit.",
                       "The History tab lists the branch's commits, newest first. Click one to see its message, author and full diff.")) +
      bullets([("La recherche filtre par message, auteur ou SHA.", "Search filters by message, author or SHA."),
               ("« Copier le SHA » met l'identifiant complet dans le presse-papiers.", "“Copy SHA” puts the full identifier on the clipboard."),
               ("« Annuler (Revert) » crée un commit qui défait celui-ci, sans réécrire l'historique.", "“Revert” creates a commit that undoes this one, without rewriting history.")]),
      ("Atelier", "Workspace"))

# 2 -------------------------------------------------------------------------------------------------------------------------------
d.opener("2", ("Carte visuelle GitUp", "GitUp visual map"),
         ("Lire l'histoire réelle des branches et réécrire des commits en toute sérénité.",
          "Read the true shape of your branches and reshape commits with confidence."),
         "map.jpg", ("Carte", "Map"), right=True)

d.add(title(("Carte", "Map"), ("Graphe topologique plein cadre", "Full-width topological graph")) +
      shot("map", ("Chaque branche occupe sa propre voie colorée. Les pastilles indiquent HEAD, les branches locales, les tags et les merges.",
                   "Each branch runs on its own colored lane. Badges mark HEAD, local branches, tags and merge commits.")) +
      bullets([("La barre de titre s'aligne dynamiquement sur la vue Carte : plus besoin de barre latérale pour lire l'historique.", "The topbar adapts dynamically to Map view: no sidebar gets in the way of reading the graph."),
               ("Un clic sur un nœud ouvre le tiroir latéral ; Échap ou un clic hors zone le referme aussitôt.", "Click any node to slide out the inspector drawer; press Escape or click outside to close it.")]),
      ("Carte", "Map"))

d.add(title(("Carte", "Map"), ("Tiroir d'inspection et réécriture", "Inspector drawer and rewriting")) +
      shot("drawer", ("Le tiroir de 540 px affiche le SHA complet, l'auteur, les fichiers touchés et les actions GitUp (Checkout, Cherry-pick, Rebase, Reset, Squash, Tag).",
                      "The 540 px drawer shows the full SHA, author, touched files and GitUp actions (Checkout, Cherry-pick, Rebase, Reset, Squash, Tag).")) +
      note(("Chaque opération de réécriture enregistre l'état précédent dans la pile interne. Un simple ⌘Z (ou le bouton Annuler) restaure la branche via le reflog Git.",
            "Every rewrite operation records the previous state on the internal stack. Pressing ⌘Z (or clicking Undo) restores the branch using Git's reflog.")),
      ("Carte", "Map"))

# 3 -------------------------------------------------------------------------------------------------------------------------------
d.opener("3", ("CLI et serveur MCP", "CLI and MCP server"),
         ("Piloter mGIT depuis le terminal ou depuis un agent IA, en direct ou sans fenêtre.",
          "Drive mGIT from the terminal or from an AI agent, live or completely headless."),
         "cli.jpg", ("Automatisation", "Automation"))

d.add(title(("Automatisation", "Automation"), ("Réglages CLI & MCP", "CLI & MCP settings")) +
      shot_side("settings",
                "<p>La fenêtre <b>Réglages</b> centralise tout ce qui touche à l'automatisation locale :</p>"
                "<ul><li>Installation en un clic du lien <code>mgit</code> dans <code>~/.local/bin</code>.</li>"
                "<li><b>Mode silencieux</b> : lance mGIT sans fenêtre pour servir les agents en arrière-plan.</li>"
                "<li><b>Garde-fou agent</b> : bloque les commandes destructrices (push, reset, discard) tant qu'elles ne sont pas confirmées.</li>"
                "<li>Bloc JSON MCP prêt à copier dans Antigravity, Claude Desktop ou Cursor.</li></ul>",
                "<p>The <b>Settings</b> window gathers every local automation switch in one place:</p>"
                "<ul><li>One-click install of the <code>mgit</code> symlink in <code>~/.local/bin</code>.</li>"
                "<li><b>Silent mode</b>: keeps mGIT running headless to serve agents in the background.</li>"
                "<li><b>Agent safety guard</b>: blocks destructive commands (push, reset, discard) until confirmed.</li>"
                "<li>Ready-to-paste MCP JSON block for Antigravity, Claude Desktop or Cursor.</li></ul>",
                width="62mm") +
      note(("Quand l'appli est ouverte, mgit parle à l'instance active via son socket Unix et rafraîchit l'interface en direct. Sinon, le CLI exécute Git en autonome.",
            "When the app is running, mgit talks to the live instance over its Unix socket and updates the UI in real time. Otherwise, the CLI runs Git standalone.")),
      ("Automatisation", "Automation"))

d.add(title(("Automatisation", "Automation"), ("Commandes CLI et outils MCP", "CLI commands and MCP tools")) +
      table((["Famille", "Exemples CLI / MCP"], ["Group", "CLI / MCP examples"]),
            [(["Dépôts", "mgit repos · mgit_list_repos · mgit_select_repo · mgit_clone_repo"], ["Repositories", "mgit repos · mgit_list_repos · mgit_select_repo · mgit_clone_repo"]),
             (["État & Diff", "mgit status --json · mgit diff · mgit_status · mgit_diff"], ["Status & Diff", "mgit status --json · mgit diff · mgit_status · mgit_diff"]),
             (["Index & Commit", "mgit stage --all · mgit commit -m … · mgit_stage · mgit_commit · mgit_undo_last_commit"], ["Stage & Commit", "mgit stage --all · mgit commit -m … · mgit_stage · mgit_commit · mgit_undo_last_commit"]),
             (["Branches & Stash", "mgit branches · mgit_create_branch · mgit_merge_branch · mgit_stash_push"], ["Branches & Stash", "mgit branches · mgit_create_branch · mgit_merge_branch · mgit_stash_push"]),
             (["Carte GitUp", "mgit_graph · mgit_cherry_pick · mgit_rebase · mgit_reset · mgit_squash · mgit_reflog"], ["GitUp Map", "mgit_graph · mgit_cherry_pick · mgit_rebase · mgit_reset · mgit_squash · mgit_reflog"]),
             (["Tags & PR", "mgit_list_tags · mgit_create_tag · mgit_list_prs · mgit_create_pr"], ["Tags & PRs", "mgit_list_tags · mgit_create_tag · mgit_list_prs · mgit_create_pr"]),
             (["Pilotage UI", "mgit open-view map · mgit_open_view · mgit_agent_logs"], ["UI control", "mgit open-view map · mgit_open_view · mgit_agent_logs"])]) +
      note(("Tous les appels CLI et MCP sont consignés dans agent_calls.jsonl (horodatage, dépôt, outil, statut) pour garder une trace vérifiable.",
            "Every CLI and MCP call is recorded in agent_calls.jsonl (timestamp, repository, tool, status) for a clean audit trail.")),
      ("Automatisation", "Automation"))

d.chapter("4", ("Statistiques et retours", "Statistics and feedback"))
d.add(title(("Statistiques", "Statistics"), ("La santé de vos dépôts publics", "How your public repositories are doing")) +
      shot_marked("stats", [(79, 9), (17, 17), (30, 33), (82, 36), (50, 73)],
            [("Période affichée : 14 jours, 90 jours ou tout l'historique.", "Time range: 14 days, 90 days or the whole history."),
             ("Totaux : téléchargements des releases, pages vues et étoiles.", "Totals: release downloads, page views and stars."),
             ("Visites par jour, ou par semaine sur une longue période.", "Visits per day, or per week over a long range."),
             ("Sites d'où viennent les visiteurs. GitHub ne la donne pas pour les téléchargements.", "Sites visitors come from. GitHub does not provide this for downloads."),
             ("Un dépôt par ligne, trié par téléchargements, visites ou étoiles. Un clic ouvre sa fiche.", "One row per repository, sorted by downloads, visits or stars. Click a row for its detail page.")]),
      ("Statistiques", "Statistics"))

d.add(title(("Retours", "Feedback"), ("Les messages de vos utilisateurs", "What your users tell you")) +
      shot_marked("feedback", [(15, 40), (55, 35), (50, 93), (89, 22), (89, 75)],
            [("Tickets, propositions de code et discussions ouverts par d'autres. Ceux qui attendent une réponse sont en tête.", "Issues, pull requests and discussions opened by other people. Those awaiting a reply come first."),
             ("La conversation, avec vos réponses en retrait.", "The conversation, with your replies indented."),
             ("« Publier sur GitHub » envoie la réponse aussitôt.", "“Post on GitHub” sends the reply right away."),
             ("Suivi et type du retour, modifiables d'un clic.", "Status and type, changed with one click."),
             ("Version corrigée et note privée, gardées sur votre Mac.", "Fixed version and private note, kept on your Mac.")]),
      ("Retours", "Feedback"))

d.add(title(("L'agent", "The agent"), ("Rédiger et planifier avec Claude Code", "Draft and plan with Claude Code")) +
      shot_marked("agent", [(65, 16), (26.5, 23), (26.5, 90), (71, 48), (71, 88)],
            [("« Préparer les réponses » et « Plan de mise à jour » lancent l'agent.", "“Draft replies” and “Update plan” start the agent."),
             ("Le plan : retours concernés, étapes, notes de version et points incertains.", "The plan: related threads, steps, release notes and open questions."),
             ("Suivre les retours, copier le plan ou l'ouvrir dans Claude Code.", "Track the threads, copy the plan or open it in Claude Code."),
             ("Onglet Agent : demandes en un clic ou en texte libre, brouillons de réponse.", "Agent tab: one-click or free-text requests, and reply drafts."),
             ("Lecture du code facultative. L'agent ne modifie et ne publie rien.", "Reading the code is optional. The agent changes and publishes nothing.")]) +
      note(("Claude Code doit être installé. Les retours traités, et le code si la case est cochée, sont envoyés à Anthropic par votre compte Claude.",
            "Claude Code must be installed. The threads it handles, and the code when the box is ticked, are sent to Anthropic through your Claude account.")),
      ("L'agent", "The agent"))

d.chapter("5", ("Raccourcis et mises à jour", "Shortcuts and updates"))
d.add(title(("Raccourcis", "Shortcuts"), ("Raccourcis clavier", "Keyboard shortcuts")) +
      table((["Raccourci", "Action"], ["Shortcut", "Action"]),
            [(["⌘1 / ⌘2 / ⌘3 / ⌘4", "Basculer entre Modifications, Carte visuelle, Historique et Pull Requests"], ["⌘1 / ⌘2 / ⌘3 / ⌘4", "Switch between Changes, Visual Map, History and Pull Requests"]),
             (["⌘R", "Actualiser l'état Git du dépôt courant"], ["⌘R", "Refresh Git status of the current repository"]),
             (["⌘↩", "Valider le commit courant"], ["⌘↩", "Commit staged changes"]),
             (["⌘Z / ⇧⌘Z", "Annuler ou rétablir une action sur la carte visuelle GitUp"], ["⌘Z / ⇧⌘Z", "Undo or redo an action on the GitUp visual map"]),
             (["⌘,", "Ouvrir les Réglages (Apparence, Langue, CLI & MCP)"], ["⌘,", "Open Settings (Appearance, Language, CLI & MCP)"]),
             (["Échap", "Fermer le tiroir d'inspection de la carte visuelle"], ["Esc", "Close the visual map inspector drawer"])]) +
      identity("mGIT · DESKTOP MAC TOOLKIT", "mGIT · DESKTOP MAC TOOLKIT") +
      note(("Les mises à jour automatiques vérifient les releases GitHub une fois par jour et contrôlent la signature Developer ID avant d'installer.",
            "Automatic updates check GitHub releases once a day and verify the Developer ID signature before installing.")),
      ("Raccourcis", "Shortcuts"))
