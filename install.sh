#!/usr/bin/env bash
# Installs dotfiles: Homebrew packages, config symlinks, tmux plugin manager,
# and herdr plugins. Safe to rerun; never clobbers without asking.
set -uo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="$(date +%Y%m%d%H%M%S)"

DRY_RUN=0
SKIP_BREW=0
CONFLICT_MODE=ask   # ask | backup | skip
SKILLS_MODE=ask     # ask | all | none

usage() {
  cat <<'USAGE'
usage: ./install.sh [options]

  --dry-run         Show what would happen, change nothing
  --backup-all      Back up every conflict instead of prompting
  --all-skills      Install every skill in skills/ without asking
  --skip-conflicts  Leave every conflict untouched instead of prompting
  --no-brew         Skip `brew bundle`
  -h, --help        Show this message

Each skill in skills/ is confirmed individually before it is installed at the
user level in ~/.claude/skills.

Existing files and directories are never deleted. A backup moves the current
path to <name>.bak.<timestamp> alongside it, then creates the symlink. An
existing symlink pointing elsewhere is replaced without asking.
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --backup-all) CONFLICT_MODE=backup ;;
    --all-skills) SKILLS_MODE=all ;;
    --skip-conflicts) CONFLICT_MODE=skip ;;
    --no-brew) SKIP_BREW=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

# Non-interactive runs cannot answer prompts, so fall back to leaving things alone.
if [ ! -t 0 ]; then
  if [ "$CONFLICT_MODE" = ask ]; then
    CONFLICT_MODE=skip
    echo "note: stdin is not a terminal, conflicts will be skipped"
  fi
  if [ "$SKILLS_MODE" = ask ]; then
    SKILLS_MODE=none
    echo "note: stdin is not a terminal, skills will be skipped"
  fi
fi

LINKED=0 ALREADY=0 BACKED_UP=0 SKIPPED=0
SKIPPED_PATHS=()

info() { printf '  %s\n' "$1"; }
step() { printf '\n== %s\n' "$1"; }
run()  { if [ "$DRY_RUN" = 1 ]; then info "would: $*"; else "$@"; fi; }

# link <source-relative-to-dotfiles> <absolute-target> [backup-path]
# A backup-path is needed when the target sits in a directory that is scanned
# for content: a <name>.bak.<stamp> left inside ~/.claude/skills would be
# loaded as a second, duplicate skill.
link() {
  local src="$DOTFILES/$1" target="$2" backup_override="${3:-}" current

  if [ ! -e "$src" ]; then
    info "missing in repo, skipping: $1"
    return
  fi

  # A parent directory symlinked into the repo makes the target the source
  # itself; backing it up and linking would leave a self-referencing symlink.
  local parent
  parent="$(cd "$(dirname "$target")" 2>/dev/null && pwd -P)"
  if [ -n "$parent" ] && [ "$parent/$(basename "$target")" = "$(cd "$(dirname "$src")" && pwd -P)/$(basename "$src")" ]; then
    SKIPPED=$((SKIPPED + 1))
    SKIPPED_PATHS+=("$target")
    info "skipped $target: $(dirname "$target") is a symlink into this repo; replace it with a real directory"
    return
  fi

  if [ -L "$target" ]; then
    # Compare resolved paths so relative or differently spelled links still match.
    if [ "$(realpath "$target" 2>/dev/null)" = "$(realpath "$src")" ]; then
      ALREADY=$((ALREADY + 1))
      return
    fi
    # A symlink holds no data, so replace it rather than prompting or backing it up.
    current="$(readlink "$target")"
    run rm "$target" || { info "could not unlink $target"; return; }
    run ln -s "$src" "$target"
    LINKED=$((LINKED + 1))
    info "relinked $target -> $src (was -> $current)"
    return
  fi

  if [ -e "$target" ]; then
    local action="$CONFLICT_MODE" reply
    if [ "$action" = ask ]; then
      local kind="file"
      [ -L "$target" ] && kind="symlink -> $(readlink "$target")"
      [ -d "$target" ] && [ ! -L "$target" ] && kind="directory"
      printf '  %s exists (%s)\n' "$target" "$kind"
      # Read from the terminal so this still works under `curl | bash`.
      read -r -p "    [b]ack up and link, [s]kip? " reply </dev/tty
      case "$reply" in
        b|B) action=backup ;;
        *)   action=skip ;;
      esac
    fi

    if [ "$action" = skip ]; then
      SKIPPED=$((SKIPPED + 1))
      SKIPPED_PATHS+=("$target")
      info "skipped $target"
      return
    fi

    local backup="${backup_override:-$target}.bak.$STAMP"
    run mkdir -p "$(dirname "$backup")"
    run mv "$target" "$backup" || { info "could not back up $target"; return; }
    BACKED_UP=$((BACKED_UP + 1))
    info "backed up -> $backup"
  fi

  run mkdir -p "$(dirname "$target")"
  run ln -s "$src" "$target"
  LINKED=$((LINKED + 1))
  info "linked $target -> $src"
}

step "Homebrew packages"
if [ "$SKIP_BREW" = 1 ]; then
  info "skipped (--no-brew)"
elif ! command -v brew >/dev/null 2>&1; then
  info "Homebrew not found, skipping. Install it from https://brew.sh then rerun."
else
  if [ "$DRY_RUN" = 1 ]; then
    brew bundle check --file "$DOTFILES/Brewfile" || true
  else
    brew bundle --file "$DOTFILES/Brewfile"
  fi
fi

step "Mermaid renderer"
# Homebrew's mermaid-cli skips puppeteer's postinstall, so mmdc has no browser
# to render with. Its bundled installer fetches the matching headless shell;
# rerun after `brew upgrade mermaid-cli`.
if ! command -v brew >/dev/null 2>&1 || ! brew list mermaid-cli >/dev/null 2>&1; then
  info "mermaid-cli not installed, skipping"
else
  PUPPETEER_INSTALL="$(brew --prefix mermaid-cli)/libexec/lib/node_modules/@mermaid-js/mermaid-cli/node_modules/puppeteer/install.mjs"
  run env PUPPETEER_CHROME_SKIP_DOWNLOAD=true PUPPETEER_FIREFOX_SKIP_DOWNLOAD=true \
    "$(brew --prefix node)/bin/node" "$PUPPETEER_INSTALL"
fi

step "Config symlinks"
link fish  "$HOME/.config/fish"
link kitty "$HOME/.config/kitty"
link nvim  "$HOME/.config/nvim"
link tmux  "$HOME/.config/tmux"
link mddog "$HOME/.config/mddog"
link herdr/config.toml "$HOME/.config/herdr/config.toml"
link rex/init.lua "$HOME/.config/rex/init.lua"
link herdr-app/mods/orchestra "$HOME/.config/herdr-app/mods/orchestra" "$HOME/.config/herdr-app/backups/mods/orchestra"
link herdr-app/themes/neon.json "$HOME/.config/herdr-app/themes/neon.json"
link herdr-app/mods/vim-nav "$HOME/.config/herdr-app/mods/vim-nav" "$HOME/.config/herdr-app/backups/mods/vim-nav"
link herdr-app/mods/prefix "$HOME/.config/herdr-app/mods/prefix" "$HOME/.config/herdr-app/backups/mods/prefix"
link herdr-app/layouts/main-vim-nav.json "$HOME/.config/herdr-app/layouts/main-vim-nav.json"
link herdr-app/keys.json "$HOME/.config/herdr-app/keys.json"

# Global agent instructions. Kept per-agent because the wording differs
# (each file names its own agent).
link claude/CLAUDE.md "$HOME/.claude/CLAUDE.md"
# herdr hooks live in the orch skill; every session uses herdr-context.sh, so they
# are linked even when the skill itself is declined below.
link skills/orch/hooks/herdr-context.sh "$HOME/.claude/hooks/herdr-context.sh"
link skills/orch/hooks/orch-worker-activity.sh "$HOME/.claude/hooks/orch-worker-activity.sh"
link codex/AGENTS.md  "$HOME/.codex/AGENTS.md"
# pi rewrites this file itself (theme, lastChangelogVersion), so expect churn.
link pi/settings.json "$HOME/.pi/agent/settings.json"

# Skills land in ~/.claude/skills, where they apply to every project, so each one
# is opt-in per run rather than linked wholesale.
step "Claude skills"
if [ "$SKILLS_MODE" = none ]; then
  info "skipped (no approval possible non-interactively; use --all-skills)"
else
  for skill in "$DOTFILES"/skills/*/; do
    [ -d "$skill" ] || continue
    name="$(basename "$skill")"
    target="$HOME/.claude/skills/$name"
    if [ -L "$target" ] && [ "$(readlink "$target")" = "${DOTFILES}/skills/$name" ]; then
      ALREADY=$((ALREADY + 1))
      continue
    fi
    if [ "$SKILLS_MODE" = ask ]; then
      printf '  skill "%s" -> %s\n' "$name" "$target"
      read -r -p "    install at the user level? [y/N] " reply </dev/tty
      case "$reply" in
        y|Y) ;;
        *) SKIPPED=$((SKIPPED + 1)); SKIPPED_PATHS+=("$target"); info "declined $name"; continue ;;
      esac
    fi
    link "skills/$name" "$target" "$HOME/.claude/skill-backups/$name"
  done
fi

step "Agent hook permissions"
if [ -f "$DOTFILES/agents/agent-status-hook.sh" ] && [ ! -x "$DOTFILES/agents/agent-status-hook.sh" ]; then
  run chmod +x "$DOTFILES/agents/agent-status-hook.sh"
  info "made agent-status-hook.sh executable"
else
  info "agent-status-hook.sh already executable"
fi

step "Agent status hooks"
# tmux-agent-status reads Claude Code and Codex lifecycle hooks. Codex loads a
# whole hooks.json, so it can simply be linked. Claude Code keeps hooks inside
# settings.json alongside unrelated settings, so that one is merged, not linked.
link agents/codex-hooks.json "$HOME/.codex/hooks.json"
# pi ships no hooks file, so the reporter is a pi extension instead. It resolves
# agent-status-hook.sh as a sibling through this symlink.
link agents/pi-agent-status.ts "$HOME/.pi/agent/extensions/pi-agent-status.ts"
info "enable Codex hooks: add [features] hooks = true to ~/.codex/config.toml,"
info "then run /hooks inside Codex and trust the commands"

CLAUDE_SETTINGS="$HOME/.claude/settings.json"
CLAUDE_HOOKS="$DOTFILES/agents/claude-hooks.json"
# Hooks are added by command, so hooks configured outside this repo are kept
# and rerunning never duplicates an entry.
MISSING_HOOKS_JQ='[.[0].hooks // {} | .[][]?.hooks[]?.command] as $have
  | [.[1].hooks[][].hooks[].command | select(. as $c | $have | any(. == $c) | not)]'
ADD_HOOKS_JQ='reduce (.[1].hooks | to_entries[]) as $e (.[0];
  reduce $e.value[] as $grp (.;
    reduce $grp.hooks[] as $h (.;
      if [.hooks[$e.key][]?.hooks[]?.command] | any(. == $h.command) then .
      else .hooks[$e.key] = ((.hooks[$e.key] // []) + [$grp | .hooks = [$h]]) end)))'
if ! command -v jq >/dev/null 2>&1; then
  info "jq not found; skipping Claude Code hook merge"
else
  settings_json() { cat "$CLAUDE_SETTINGS" 2>/dev/null || echo '{}'; }
  missing="$(jq -rs "$MISSING_HOOKS_JQ | .[]" <(settings_json) "$CLAUDE_HOOKS")"
  if [ -z "$missing" ]; then
    info "Claude Code hooks already installed"
  else
    reply=y
    if [ "$CONFLICT_MODE" = ask ]; then
      printf '  add these hooks to %s?\n' "$CLAUDE_SETTINGS"
      printf '%s\n' "$missing" | sed 's/^/    /'
      read -r -p "    existing hooks are kept [y/N] " reply </dev/tty
    fi
    case "$reply" in
      y|Y)
        if [ "$DRY_RUN" = 1 ]; then
          info "would add hooks to $CLAUDE_SETTINGS:"
          printf '%s\n' "$missing" | sed 's/^/    /'
        else
          [ -f "$CLAUDE_SETTINGS" ] && cp "$CLAUDE_SETTINGS" "$CLAUDE_SETTINGS.bak.$STAMP"
          mkdir -p "$(dirname "$CLAUDE_SETTINGS")"
          if jq -s "$ADD_HOOKS_JQ" <(settings_json) "$CLAUDE_HOOKS" \
               > "$CLAUDE_SETTINGS.tmp" && mv "$CLAUDE_SETTINGS.tmp" "$CLAUDE_SETTINGS"; then
            info "added hooks to $CLAUDE_SETTINGS"
          else
            rm -f "$CLAUDE_SETTINGS.tmp"
            info "merge failed; $CLAUDE_SETTINGS left unchanged"
          fi
        fi
        ;;
      *) info "skipped Claude Code hook merge" ;;
    esac
  fi
fi

step "herdr hooks"
# After the agent-status merge above: jq's * replaces whole hook arrays, which
# would drop these entries. install-hooks only appends what is missing.
if command -v jq >/dev/null 2>&1; then
  run "$DOTFILES/skills/orch/scripts/install-hooks" --register-only
else
  info "jq not found; skipping herdr hook registration"
fi

step "tmux plugin manager"
TPM="$HOME/.tmux/plugins/tpm"
if [ -d "$TPM" ]; then
  info "already installed at $TPM"
else
  run git clone https://github.com/tmux-plugins/tpm "$TPM"
  info "run tmux and press prefix + I to install plugins"
fi

step "herdr plugins"
# herdr has no way to declare plugins in config.toml, so herdr/plugins.txt
# lists them and anything missing is installed here.
PLUGIN_LIST="$DOTFILES/herdr/plugins.txt"
if ! command -v herdr >/dev/null 2>&1; then
  info "herdr not installed, skipping"
elif [ ! -f "$PLUGIN_LIST" ]; then
  info "no herdr/plugins.txt, skipping"
else
  # herdr prints an install preview; keep it only when the command fails.
  herdr_plugin() {
    local done_msg="$1" out; shift
    if [ "$DRY_RUN" = 1 ]; then info "would: herdr plugin $*"; return; fi
    if out="$(herdr plugin "$@" 2>&1)"; then info "$done_msg"
    else info "failed: herdr plugin $*"; printf '%s\n' "$out" | sed 's/^/    /'; fi
  }
  installed="$(herdr plugin list 2>/dev/null)"
  # Prints the `herdr plugin list` block (entry line plus its indented lines) matching $1.
  plugin_block() {
    printf '%s\n' "$installed" | awk -v m="$1" '/^- / { show = index($0, m) > 0 } show'
  }
  # A registered plugin whose files are gone still lists, but with this warning.
  plugin_broken() { printf '%s\n' "$1" | grep -q 'manifest unavailable'; }
  plugin_id() { printf '%s\n' "$1" | sed -n 's/^- \([^ ]*\) .*/\1/p'; }
  wanted=()
  while read -r line; do
    line="${line%%#*}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -n "$line" ] || continue
    case "$line" in
      ./*)
        path="$DOTFILES/herdr/${line#./}"
        wanted+=("[local:$path]")
        block="$(plugin_block "[local:$path]")"
        if [ -z "$block" ]; then
          herdr_plugin "linked $line" link "$path"
        elif plugin_broken "$block"; then
          herdr_plugin "unlinked broken $(plugin_id "$block")" unlink "$(plugin_id "$block")"
          herdr_plugin "relinked $line" link "$path"
        else
          info "$line already linked"
        fi
        ;;
      *)
        spec="${line%@*}" ref=""
        [ "$spec" != "$line" ] && ref="${line##*@}"
        wanted+=("[github:$spec@")
        block="$(plugin_block "[github:$spec@")"
        if [ -z "$block" ]; then
          herdr_plugin "installed $spec" install "$spec" ${ref:+--ref "$ref"} --yes
        elif plugin_broken "$block"; then
          herdr_plugin "removed broken $(plugin_id "$block")" uninstall "$(plugin_id "$block")"
          herdr_plugin "reinstalled $spec" install "$spec" ${ref:+--ref "$ref"} --yes
        else
          info "$spec already installed"
        fi
        ;;
    esac
  done < "$PLUGIN_LIST"

  # Report, never remove, plugins that were installed by hand.
  while read -r entry; do
    known=0
    for w in "${wanted[@]}"; do
      case "$entry" in *"$w"*) known=1 ;; esac
    done
    [ "$known" = 1 ] || info "not in plugins.txt: ${entry#- }"
  done < <(printf '%s\n' "$installed" | grep '^- ')
fi

step "Summary"
info "linked: $LINKED, already correct: $ALREADY, backed up: $BACKED_UP, skipped: $SKIPPED"
if [ "$SKIPPED" -gt 0 ]; then
  info "left untouched:"
  for p in "${SKIPPED_PATHS[@]}"; do info "  $p"; done
fi
[ "$DRY_RUN" = 1 ] && info "dry run, nothing was changed"
exit 0
