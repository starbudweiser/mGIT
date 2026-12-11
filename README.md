# mGIT

Personal Git client for macOS with a CLI (`mgit`) and a built-in MCP server (`mgit mcp`) for AI agents.

## About

- **Authors:** Starbudweiser & Gemini (Google)
- **Collection:** DESKTOP MAC TOOLKIT
- **License:** MIT. © 2026 Starbudweiser.
- **Disclaimer:** Provided as is, without warranty.
- **Origin:** Inspired by GitHub Desktop, not affiliated with GitHub, Inc.
- Also accessible from the app menu: **About mGIT**.

## Features

- Native macOS SwiftUI / AppKit interface in Flat Mat design (pastel palette, sandy-orange accent, Dark and Sand Light themes).
- Four languages: French, English, Spanish, Italian.
- Highly legible font (Atkinson Hyperlegible Next), text size from 100 to 150% and interface size from 90 to 150% (⌥ + / ⌥ − / ⌥ 0).
- Repository management (local folders, folder scan, GitHub clone, new repository).
- Changes list with per-file and per-hunk staging/discard, unified and side-by-side diff viewer, commit, amend, undo last commit, and stash.
- Commit history viewer, branch creation/checkout/merge/delete, and GitHub Pull Requests via `gh`.
- Companion CLI (`mgit`) with `--json` output and real-time sync to the open window over a local Unix socket (`mgit.sock`).
- Built-in MCP server (`mgit mcp`) over `stdio` (JSON-RPC 2.0) with configurable confirmation guard for push and destructive actions.
- Statistics panel for your public repositories: release downloads, visits, visitor sources and stars. mGIT collects them daily through `gh`, so the history goes beyond the 14 days GitHub keeps.
- Feedback panel: issues, pull requests and discussions other people opened on your public repositories. You can reply from mGIT and keep a local status and private note for each one.
- Agent in the Feedback panel (needs Claude Code): it reads threads and, if you allow it, the local code, drafts replies and proposes an update plan. It is read-only and publishes nothing.
- Automatic updates from GitHub releases with Developer ID signature verification.

## CLI and MCP

```sh
mgit status --json
mgit diff Sources/GitRunner.swift
mgit stage --all
mgit commit -m "Add parser"
mgit ui changes --file Sources/GitRunner.swift
```

MCP configuration:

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

## Documentation & PDFs

- [Guide utilisateur (FR)](docs/GUIDE_UTILISATEUR.md)
- [Référence CLI & Serveur MCP (FR)](docs/CLI_ET_MCP.md)
- [User Guide & CLI/MCP Reference (EN)](docs/USER_GUIDE_EN.md)
- [Présentation PDF (FR / EN)](docs/mGIT-presentation-FR-EN.pdf)
- [Guide & Référence CLI/MCP PDF (FR / EN)](docs/mGIT-guide-FR-EN.pdf)

## Support / Soutenir

- [GitHub Sponsors — starbudweiser](https://github.com/sponsors/starbudweiser)
