---
id: nvi-1kh9
status: open
deps: []
links: []
created: 2026-12-30T12:06:14Z
type: feature
priority: 3
assignee: Alexander Q
tags: [ai, plugin]
---
# Extract ai_helpers into a public Neovim plugin

Move lua/config/ai_helpers.lua into its own plugin, public on GitHub, and use it from this config. Start after using the tabs/switching work (nvi-r2ia) with real agents for a few days.

## Design

What changes on extraction:
- Prefs: JSON via vim.json instead of YAML via config.utils, dropping the lyaml dependency. Existing ai_helpers.yaml needs a one-time move.
- Claude work/personal accounts, ~/.claude-personal and sync-personal-links.sh stay in this config, passed through setup({ helpers = ... }).
- API keys from pass (ai_helper_env.yaml): a helper's env may be a function; this config's function calls pass.
- The module name hardcoded in the winbar string (config.ai_helpers) becomes the plugin's.
- Terminal zoom stays in 10-snacks.lua. It must keep its state in term.opts, which is what switching carries over.
- Keymaps stay in 30-ai.lua; the plugin README suggests some.
- title.lua only changes its require.
- snacks.nvim stays a required dependency.

Tests and CI from the start:
- swap_window changes private snacks fields (win, augroup, backdrop, opts, vim.w.snacks_win), so a snacks update can break it. Test with dummy agents (cat): same window reused, size and zoom unchanged, one agent visible, the other still running.
- vim.ui.select falls back to the built-in prompt when no UI is attached, so menu tests need a pseudo-terminal.
- Run CI against current snacks as well as on push.

Before publishing:
- Pick a name and a license.
- Start with fresh git history; check that nothing personal is in the repo.

Afterwards, designed separately in the plugin: messaging between agents (Neovim can type into any agent's terminal; agents can call back through $NVIM).

## Acceptance Criteria

Plugin is public on GitHub with passing CI; this config uses it with the same behavior and keymaps; lua/config/ai_helpers.lua is gone.

