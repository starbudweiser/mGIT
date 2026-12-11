"""mGIT, document « Présentation » (FR | EN)."""
from socle_pdf import *

d = Doc("presentation", ("Présentation", "Overview"), "cover-presentation.jpg")
d.cover(("Un client Git natif pour macOS : diff par bloc, carte visuelle des commits, CLI JSON et serveur MCP intégré.",
         "A native macOS Git client: hunk-level diffs, visual commit map, JSON CLI and built-in MCP server."))
d.toc()

# 1 -------------------------------------------------------------------------------------------------------------------------------
d.opener("1", ("Pourquoi mGIT", "Why mGIT"),
         ("Suivre ses dépôts sans quitter le Mac, sans Electron et sans abonnement. mGIT réunit l'essentiel de GitHub Desktop et la carte de GitUp.",
          "Manage your repositories natively on Mac, with no Electron and no subscription. mGIT combines GitHub Desktop clarity with GitUp's visual map."),
         "why.jpg", ("Présentation", "Overview"))

d.add(title(("Présentation", "Overview"), ("Ce que fait mGIT", "What mGIT does")) +
      cards([("Diff lisible et indexation fine", "Visualisez chaque fichier modifié côte à côte ou unifié, indexez un fichier entier ou un seul bloc (hunk), et annulez un commit en un clic.",
              "Readable diffs & hunk staging", "Inspect changed files line by line, stage whole files or individual hunks, and undo the last commit in one click."),
             ("Carte visuelle à la GitUp", "Parcourez tout le graphe topologique des branches et merges, avec un tiroir glissant de 540 px pour inspecter chaque commit et ses fichiers.",
              "GitUp-style visual commit map", "Navigate the full topological branch and merge graph, with a 540 px slide-over drawer to inspect any commit and its changed files."),
             ("CLI et serveur MCP natif", "Le binaire compagnon mgit expose 37 outils MCP pour vos agents IA, avec mode silencieux en arrière-plan et garde-fou sur les actions destructrices.",
              "Built-in CLI & MCP server", "The companion mgit binary exposes 37 MCP tools for AI agents, with a silent background mode and a safety guard on destructive actions."),
             ("100 % natif et hors ligne", "Écrit en Swift et SwiftUI pour Apple Silicon, binaire léger, thèmes sombre commun et clair sable, et quatre langues complètes.",
              "100% native and offline", "Written in Swift and SwiftUI for Apple Silicon, lightweight binary, shared dark and sand light themes, and four complete languages.")]),
      ("Présentation", "Overview"))

d.add(title(("Atelier", "Workspace"), ("L'écran principal", "The main window")) +
      shot("workspace", ("À gauche, les fichiers modifiés et le bloc de commit. À droite, le diff coloré avec indexation par bloc. En haut, une barre unifiée qui suit la vue active.",
                         "On the left, modified files and the commit box. On the right, the syntax-colored diff with hunk staging. On top, a unified bar that adapts to the active view.")),
      ("Présentation", "Overview"))

# 2 -------------------------------------------------------------------------------------------------------------------------------
d.opener("2", ("Comment ça marche", "How it works"),
         ("Ajouter vos dépôts, relire chaque changement, explorer le graphe et piloter Git depuis un agent.",
          "Add your repositories, review every change, explore the graph and drive Git from an AI agent."),
         "how.jpg", ("Fonctionnement", "How it works"), right=True)

d.add(title(("Fonctionnement", "How it works"), ("En quatre étapes", "In four steps")) +
      steps([("<b>Ouvrir vos dépôts locaux.</b> Ajoutez un dossier Git existant ou clonez une URL distante. mGIT détecte automatiquement la branche, l'état et les commits en avance ou en retard.",
              "<b>Open your local repositories.</b> Add an existing Git folder or clone a remote URL. mGIT automatically tracks the active branch, status and ahead/behind counts."),
             ("<b>Relire et indexer.</b> Cochez les fichiers ou cliquez sur « Indexer ce bloc » dans le diff. Rédigez le résumé, validez le commit ou amendement, ou annulez le dernier commit.",
              "<b>Review and stage.</b> Tick files or click “Stage hunk” inside the diff. Write a summary, commit or amend, or undo the last commit cleanly."),
             ("<b>Explorer la carte visuelle.</b> Basculez sur l'onglet Carte pour voir les branches, lancer un cherry-pick, un rebase, un squash ou créer un tag, avec annulation immédiate (⌘Z).",
              "<b>Explore the visual map.</b> Switch to the Map tab to inspect branches, run cherry-pick, rebase, squash or tag actions, with instant undo (⌘Z)."),
             ("<b>Brancher vos agents IA.</b> Installez mgit dans le PATH depuis les Réglages et copiez le bloc MCP JSON. Vos agents pilotent l'appli en direct ou sans interface.",
              "<b>Connect your AI agents.</b> Install mgit in PATH from Settings and copy the MCP JSON snippet. Agents can drive the live app or run headless.")]) +
      note(("En mode silencieux, mGIT reste joignable par socket Unix sans ouvrir sa fenêtre ni prendre le focus. Chaque appel d'agent est journalisé localement.",
            "In silent mode, mGIT stays reachable over its Unix socket without opening a window or stealing focus. Every agent call is logged locally.")),
      ("Fonctionnement", "How it works"))

d.add(title(("Carte", "Map"), ("La carte visuelle et son tiroir", "The visual map and its drawer")) +
      shot("drawer", ("Le graphe topologique reste au centre. Un clic sur un commit fait glisser le tiroir latéral avec le message, le SHA, les fichiers modifiés et les actions rapides.",
                      "The topological graph stays front and center. Clicking a commit slides out the right drawer with the message, SHA, modified files and quick actions.")),
      ("Fonctionnement", "How it works"))

d.add(title(("Statistiques", "Statistics"), ("Suivre vos dépôts publics", "Follow your public repositories")) +
      shot("stats", ("Téléchargements, visites, provenance des visiteurs et étoiles. GitHub ne garde les visites que 14 jours ; mGIT les relève chaque jour tant qu'il est ouvert et conserve l'historique.",
                     "Downloads, visits, visitor sources and stars. GitHub only keeps visits for 14 days, so mGIT collects them daily while it is open and keeps the history.")),
      ("Fonctionnement", "How it works"))

d.add(title(("Retours", "Feedback"), ("Répondre à vos utilisateurs", "Answer your users")) +
      shot("feedback", ("Les tickets, propositions de code et discussions de vos dépôts publics au même endroit, avec réponse depuis mGIT. Le statut et la note privée restent sur votre Mac.",
                        "Issues, pull requests and discussions from your public repositories in one place, with replies from mGIT. Status and private note stay on your Mac.")),
      ("Fonctionnement", "How it works"))

d.add(title(("L'agent", "The agent"), ("Des retours à la mise à jour", "From feedback to update")) +
      shot("agent", ("Avec Claude Code, l'agent lit les retours et, si vous l'autorisez, votre code. Il prépare les réponses et propose un plan de mise à jour. Il ne modifie et ne publie rien.",
                     "With Claude Code, the agent reads the feedback and, if you allow it, your code. It drafts replies and proposes an update plan. It changes and publishes nothing.")),
      ("Fonctionnement", "How it works"))

# 3 -------------------------------------------------------------------------------------------------------------------------------
d.opener("3", ("En bref", "At a glance"),
         ("La fiche technique et les choix assumés de mGIT.",
          "Technical specs and the deliberate boundaries of mGIT."),
         "brief.jpg", ("En bref", "At a glance"))

d.add(title(("En bref", "At a glance"), ("Fiche technique", "Technical specs")) +
      table((["Sujet", "Détail"], ["Topic", "Detail"]),
            [(["Version", "1.4.1 · licence MIT"], ["Version", "1.4.1 · MIT license"]),
             (["Système", "macOS 14 ou plus · Apple Silicon"], ["System", "macOS 14 or later · Apple Silicon"]),
             (["Langues", "français, anglais, espagnol, italien"], ["Languages", "French, English, Spanish, Italian"]),
             (["Moteur", "Git système (/usr/bin/git) + gh CLI pour les Pull Requests, les Statistiques et les Retours ; Claude Code pour l'agent (facultatif)"], ["Engine", "System Git (/usr/bin/git) + gh CLI for Pull Requests, Statistics and Feedback; Claude Code for the agent (optional)"]),
             (["Automatisation", "CLI JSON (mgit) + serveur MCP stdio (37 outils)"], ["Automation", "JSON CLI (mgit) + stdio MCP server (37 tools)"]),
             (["Apparence", "sombre commun ou clair sable (Flat Mat, accent orange sable)"], ["Appearance", "shared dark or sand light (Flat Mat, sandy-orange accent)"])]) +
      h3(("Ce que mGIT ne fait pas", "What mGIT does not do")) +
      bullets([("Il ne réinvente pas Git : toutes les commandes passent par votre binaire git local et respectent votre configuration SSH/GPG.", "It does not reinvent Git: every operation uses your local git binary and honors your SSH/GPG setup."),
               ("Il ne pousse, ne supprime ni n'écrase jamais sans confirmation quand le garde-fou agent est actif.", "It never pushes, discards or deletes without confirmation when the agent safety guard is enabled."),
               ("Aucun compte mGIT, aucune télémétrie, aucun abonnement. Les fonctions GitHub passent par votre compte, via gh ; l'agent, par votre compte Claude.", "No mGIT account, no telemetry, no subscription. GitHub features use your own account through gh; the agent uses your Claude account.")]),
      ("En bref", "At a glance"))

d.chapter("4", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mGIT fait partie du DESKTOP MAC TOOLKIT.", "mGIT is part of the DESKTOP MAC TOOLKIT.") +
      text(["mGIT est publié sous <b>licence MIT</b>, en l'état et sans garantie. Le code source et les releases notarisées sont disponibles sur <b>github.com/starbudweiser/mGIT</b>."],
           ["mGIT is released under the <b>MIT license</b>, as is and without warranty. Source code and notarized releases are at <b>github.com/starbudweiser/mGIT</b>."], tags=True) +
      note(("<b>♥ Soutenir le projet</b> : entièrement facultatif, aucune fonction bloquée. Lien dans la fenêtre « À propos » : github.com/sponsors/starbudweiser.",
            "<b>♥ Support the project</b>: optional, no feature locked. Link in the “About” window: github.com/sponsors/starbudweiser.")) +
      stats([("37", ("outils MCP", "MCP tools")), ("4", ("langues", "languages")), ("2", ("thèmes", "themes")), ("1.4.1", ("version décrite ici", "version described here"))]),
      ("Licence", "License"))
