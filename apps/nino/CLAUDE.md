# Nino

A QML/Quickshell project: a personalised, customisable shell for Linux.
Current OS: NixOS. Current window manager: Mango.

The project is a panel window ("Nino") that changes behaviour, size, shape
and content depending on config, context and usage. Extremely modular,
heavy use of composition.

Reference (never copy-paste from): the prior, mature iteration (formerly
"Nino1"), deleted from the dotfiles 2026-12-03 — read it from git history:
`git -C ~/dotfiles show 77a07f7:assets/scripts/quickshell/Nino/<file>`
(`git -C ~/dotfiles ls-tree -r --name-only 77a07f7 assets/scripts/quickshell/Nino`
lists it). Read for ideas, not for code. The daily copy of *this* Nino
lives in `~/dotfiles/apps/nino` (made by `assets/scripts/sync-nino`).
This rebuild is free to deviate heavily from its internals, and aims for
more granular single-responsibility than that version achieved.

Platform facts that cost real time to discover: `../lore.md` (shared
across projects in this vault).

## Working relationship

Planning thoroughly first, executing later, together. General working
and coding rules: root `~/Claude/CLAUDE.md`. Nino-only rules:
`docs/code_rules.md`.

## Docs

- `docs/features.md` — feature inventory
- `docs/code_rules.md` — project-specific coding rules
- `docs/open_items.md` — open questions / unresolved decisions
- `docs/tasks.md` — confirmed task log
