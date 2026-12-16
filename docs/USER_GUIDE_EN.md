# mGIT — User Guide & CLI/MCP Reference

Version 1.0.0 · macOS 14+ (Apple Silicon) · DESKTOP MAC TOOLKIT

---

## 1. Overview

mGIT is a native macOS Git client designed for two workflows:

1. **AI agent & automation control** through the built-in MCP server (`mgit mcp`) and CLI (`mgit`), with safety guards on destructive operations and full call logging.
2. **Visual review** in a native SwiftUI/AppKit interface using the Flat Mat design (Dark and Sand Light themes, sandy-orange accent, 4 languages: French, English, Spanish, Italian).

All Git operations run locally via `git` and GitHub Pull Requests run through your authenticated `gh` CLI.

![mGIT main window](images/screenshot-dark.png)

---

## 2. Core Features

- **Repositories**: add local folders, scan a parent directory for Git repositories, clone from GitHub, or initialize a new repository.
- **Changes & Diff**: real-time file filter, per-file staging checkboxes, unified and side-by-side diff modes, per-hunk `Stage hunk` and `Discard`, commit summary/description, undo last commit (`reset --soft HEAD~1`), and stash push/pop.
- **History & Branches**: commit search, SHA copy, revert, and floating branch popover (checkout, create, merge, delete).
- **Visual Commit Map (GitUp style) & Sliding Drawer**: full-width topological graph with pastel 4 px Bézier tracks, lane header pills, large glowing `HEAD` node, spring-animated 540 px slide-over commit inspector, dynamic topbar alignment, Undo/Redo operation stack, Squash, Reflog popover, Cherry-pick, Rebase, Reset (`soft`/`mixed`), and Tags.
- **Pull Requests**: list open PRs via `gh`, inspect checks, checkout PR branch, and create new PRs.

![mGIT Visual Commit Map with sliding drawer](images/map-drawer-open.png)
- **Silent Mode**: starts without opening a window or stealing focus, keeps the local Unix socket bridge (`mgit.sock`) running when the window is closed, and reopens on Dock click or `mgit ui show`.

![mGIT Settings CLI & MCP](images/settings-light.png)

---

### Statistics

The chart icon shows downloads, visits, visitor sources and stars for your public repositories. Click a repository for its detail page. GitHub only keeps visits for 14 days, so mGIT collects them daily while it is open and keeps the history.

### Feedback

The speech bubble icon gathers the issues, pull requests and discussions other people opened on your public repositories. "Post on GitHub" sends your reply right away. Status, type, fixed version and private note stay on your Mac.

Both panels need the `gh` command, signed in to your account.

#### The agent

The “Agent” tab, next to the tracking tab, asks Claude Code (install it first) for help. It summarises a thread, looks for the cause in the code and drafts a reply that you can drop into your reply box. “Draft replies” writes one draft for each waiting thread and leaves anything you have typed alone. “Update plan” proposes a version, the related threads, the steps and the release notes; you can track those threads, copy the plan or open it in Claude Code in plan mode.

The agent only reads and writes drafts. It changes nothing and publishes nothing. The threads it handles, plus the code when the box is ticked, are sent to Anthropic through your Claude account and count against your plan. Read every draft before publishing.

## 3. CLI & MCP Setup

### Install the `mgit` CLI
Open **Settings → CLI & MCP** and click **Install in PATH**, or create the symlink manually:

```sh
ln -sf "/Users/stephan/Applications/Applications Personnelles/mGIT.app/Contents/MacOS/mgit-cli" /usr/local/bin/mgit
```

### MCP Configuration (Antigravity, Claude, Gemini)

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

### Safety & Audit
- Force-push, hard reset, and destructive clean commands are not exposed.
- `mgit_push`, `mgit_discard`, and `mgit_delete_branch` require confirmation when the guard is enabled (blocked cleanly in silent/headless mode).
- Nothing is global by default: `stage`, `unstage` and `discard` need file paths or `--all` (`all: true` over MCP).
- `-h` or `--help` on any command prints the help and runs nothing. Unknown options, parameters or extra arguments are rejected, and a repository that cannot be found is never replaced by another one.
- Every CLI and MCP call is appended to `~/Library/Application Support/mGIT/agent_calls.jsonl` and readable via `mgit logs` or `mgit_agent_logs`.

### Main Commands & Tools

- **Repositories & UI**: `repos` / `mgit_list_repos`, `open` / `mgit_select_repo`, `add` / `mgit_add_repo`, `clone` / `mgit_clone_repo`, `ui <changes|history|prs|show|hide>` / `mgit_open_view`, `logs` / `mgit_agent_logs`
- **Read**: `status` / `mgit_status`, `diff` / `mgit_diff`, `log` / `mgit_log`, `show` / `mgit_show_commit`
- **Write**: `stage` / `mgit_stage`, `unstage` / `mgit_unstage`, `discard` / `mgit_discard`, `commit` / `mgit_commit`, `undo` / `mgit_undo_last_commit`
- **Branches, Stash & Remote**: `branches` / `mgit_list_branches`, `branch` / `mgit_create_branch`, `checkout` / `mgit_checkout_branch`, `merge` / `mgit_merge_branch`, `stash` / `mgit_stash_*`, `fetch` / `pull` / `push`, `pr list|create` / `mgit_list_prs|mgit_create_pr`

---

## About

- **Authors**: Starbudweiser & Gemini (Google)
- **Collection**: DESKTOP MAC TOOLKIT
- **License**: MIT. © 2026 Starbudweiser.
- **Disclaimer**: Provided as is, without warranty. Inspired by GitHub Desktop, not affiliated with GitHub, Inc.
- **Support**: https://github.com/sponsors/starbudweiser
