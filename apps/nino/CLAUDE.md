# Nino

A QML/Quickshell project: a personalised, customisable shell for Linux.
Current OS: NixOS. Current window manager: Mango.

The project is a panel window ("Nino") that changes behaviour, size, shape
and content depending on config, context and usage. Extremely modular,
heavy use of composition.

Reference (never copy-paste from): `/home/fwz/dotfiles/assets/scripts/quickshell/Nino`
— a prior, mature iteration (formerly "Nino1"). Read for ideas, not for code.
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
