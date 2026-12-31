# dotfiles

![alt text](./neovim_and_tmux.png)

## Install

```sh
git clone https://github.com/<you>/dotfiles ~/Personal/dotfiles
cd ~/Personal/dotfiles
./install.sh
```

`install.sh` detects the system and installs its packages, symlinks each config into `~/.config`, clones TPM, and installs the herdr plugins listed in `herdr/plugins.txt` (add a line there to manage another one; plugins installed by hand are reported, not removed). It is safe to rerun: symlinks that already point at this repo are left alone, and nothing is ever deleted.

When a real file or directory already sits at a target path, the script stops and asks. Choosing **b** moves the existing path to `<name>.bak.<timestamp>` next to it and then links; choosing **s** leaves it untouched and reports it in the summary. Every skill in `skills/` is linked into `~/.claude/skills` without asking, so it applies to every project.

| Flag | Effect |
| --- | --- |
| `--dry-run` | Print what would happen, change nothing |
| `--backup-all` | Back up every conflict instead of prompting |
| `--skip-conflicts` | Leave every conflict untouched instead of prompting |
| `--no-packages` | Skip installing packages (`--no-brew` also works) |

Without a terminal on stdin (piped or CI), conflicts are skipped rather than guessed at.

Packages and links depend on the system:

| System | Packages | herdr and Rex |
| --- | --- | --- |
| macOS | `Brewfile` | Linked, with their hooks and plugins |
| Debian/Ubuntu | `Aptfile`, plus mddog and mermaid-cli from their own installers | Skipped |
| Other | None | Skipped |

On Ubuntu, mermaid-cli's headless Chrome needs an AppArmor profile (`apparmor/mermaid-headless-shell`) before it can start; the script asks before adding it.

What gets linked:

| Repo path | Target |
| --- | --- |
| `fish/` | `~/.config/fish` |
| `kitty/` | `~/.config/kitty` |
| `mddog/` | `~/.config/mddog` |
| `nvim/` | `~/.config/nvim` |
| `tmux/` | `~/.config/tmux` |
| `comfyui/comfy-desktop.desktop` | `~/.local/share/applications/comfy-desktop.desktop` (Debian/Ubuntu) |
| `comfyui/comfyui.png` | `~/.local/share/icons/comfyui.png` (Debian/Ubuntu) |
| `herdr/config.toml` | `~/.config/herdr/config.toml` |
| `rex/init.lua` | `~/.config/rex/init.lua` |
| `agents/codex-hooks.json` | `~/.codex/hooks.json` |
| `claude/CLAUDE.md` | `~/.claude/CLAUDE.md` |
| `codex/AGENTS.md` | `~/.codex/AGENTS.md` |
| `pi/settings.json` | `~/.pi/agent/settings.json` |
| `skills/<name>/` | `~/.claude/skills/<name>` |

The sections below describe each config and its manual setup, if you would rather not run the script.

## nvim

A Neovim configuration using [lazy.nvim](https://github.com/folke/lazy.nvim) as the plugin manager with the **Catppuccin Macchiato** color scheme and transparent background.

### Highlights

- **LSP** — LSP support via lsp-zero, mason, and nvim-lsp-config with auto-formatting
- **Completion** — nvim-cmp with LuaSnip snippets
- **Navigation** — Telescope, nvim-tree, oil.nvim, and vim-tmux-navigator
- **Git** — vim-fugitive and diffview.nvim
- **AI** — CodeCompanion and Ollama integration
- **UI** — lualine, noice, dashboard, indent-blankline, tint.nvim (dims inactive windows), and which-key
- **Editing** — treesitter, vim-surround, vim-commentary, undotree, trouble, nvim-ufo (folding), and zen mode
- **Org/Markdown** — orgmode, render-markdown, markdown-preview, and table-mode
- **Debugging** — nvim-dap

### Setup

Copy or symlink the `nvim` directory into `~/.config/nvim`:

```sh
ln -s /path/to/dotfiles/nvim ~/.config/nvim
```

Plugins will install automatically on first launch via lazy.nvim.

## tmux

### Setup

Install [TPM](https://github.com/tmux-plugins/tpm):

```sh
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
```

Copy or symlink the `tmux` directory into `~/.config/tmux`:

```sh
ln -s /path/to/dotfiles/tmux ~/.config/tmux
```

Open tmux and press `prefix + I` to install plugins.

## ComfyUI

App menu entry and icon for the ComfyUI desktop AppImage on Ubuntu. Download the AppImage separately, save it as `~/Applications/ComfyUi.AppImage` and make it executable; the entry stays hidden until it is there. `.desktop` files cannot expand `~`, so edit the `/home/taran` paths if the username differs.

The filename and `StartupWMClass` must match the window's ID (`comfy-desktop`), or GNOME will not focus the open window.

## Agent hooks

`install.sh` links `agents/codex-hooks.json` (herdr and Rex session hooks) to `~/.codex/hooks.json`. For Claude Code, `skills/orch/scripts/install-hooks` registers the herdr hooks in `~/.claude/settings.json`: `herdr-context.sh`, which tells Claude whether it is running in the herdr TUI or herdr-app, and `orch-worker-activity.sh`. Only missing hooks are added, so ones you configured yourself are kept.

Codex additionally needs hooks enabled and trusted:

```sh
# ~/.codex/config.toml
[features]
hooks = true
```

Then run `/hooks` inside Codex and trust the commands — Codex will not run non-managed command hooks until they are trusted.

## Agent configuration

Global instructions and settings for each agent, so a fresh machine gets the same behaviour:

| File | Purpose |
| --- | --- |
| `claude/CLAUDE.md` | Global Claude Code instructions |
| `codex/AGENTS.md` | Global Codex instructions (same rules, worded for Codex) |
| `pi/settings.json` | pi default provider, model, and theme |
| `skills/` | Claude skills, installed per-skill into `~/.claude/skills` |

**`~/.codex/config.toml` is deliberately not in this repo** — it holds the WorkWeave OTEL ingest token, plus machine-local state like per-project `trust_level` entries. To version it, move the token to an environment variable and commit the redacted file.

`~/.claude/settings.json` is also not versioned: it holds machine-local state, so `install.sh` adds just the herdr hooks to it instead of replacing the file.

Note that `pi/settings.json` is rewritten by pi itself (theme, `lastChangelogVersion`), so expect it to show up as modified from time to time.

## tmux theme

Catppuccin **macchiato** with neon accents, plus CPU/RAM, battery, and a prefix indicator.

Three latent bugs in the previous config were fixed while adding this — the settings looked right but were silently inert:

- The option is `@catppuccin_flavor`, not `@catppuccin_flavour`, so macchiato never applied and the bar had been rendering **mocha**.
- `@catppuccin_status_modules_left` / `_right` are the **v1** API, removed in the pinned v2. The status line is now composed explicitly with `#{E:@catppuccin_status_*}`.
- The `*_separator` and `*_fill` options were v1-only and did nothing.

Load order in `tmux.conf` matters and is not arbitrary: `catppuccin.tmux` runs first so its module variables exist, the status line is then baked with `set -agF`, and tpm runs afterwards so `tmux-cpu` and `tmux-battery` can substitute their placeholders into that baked string. Reordering these breaks the CPU and battery segments.

`tmux-net-speed` is deliberately not used — it supports Linux only, so RAM is shown via `tmux-cpu` instead.

## claude

Claude Code configuration and skills, split by context:

- **`claude/`** — personal skills
- **`claude-work/`** — work skills and settings

Each directory contains a `.claude/` folder with skills (and optionally `settings.json`). Use `--add-dir` to import them into a project:

```sh
claude --add-dir /path/to/dotfiles/claude-work
```

### Symlink settings

```sh
ln -sf /path/to/dotfiles/claude-work/.claude/settings.json ~/.claude/settings.json
```
