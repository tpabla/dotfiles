# Package installation for install.sh, which provides info, run and DRY_RUN.

# detect_platform <uname -s> <os-release path> -> macos | debian | unsupported
detect_platform() {
  local ids
  case "$1" in
    Darwin) echo macos; return ;;
    Linux) ;;
    *) echo unsupported; return ;;
  esac
  ids="$(sed -nE 's/^ID(_LIKE)?=//p' "$2" 2>/dev/null | tr -d '"' | tr '\n' ' ')"
  case " $ids " in
    *" debian "*|*" ubuntu "*) echo debian ;;
    *) echo unsupported ;;
  esac
}

# install_packages <platform> <dotfiles dir>
install_packages() {
  case "$1" in
    macos) install_brew_packages "$2/Brewfile" ;;
    debian)
      # Where mddog and mermaid-cli land; may not be on PATH yet on a new machine.
      local PATH="$HOME/.local/bin:$PATH"
      install_apt_packages "$2/Aptfile"
      install_mddog
      install_mermaid_cli "$2/apparmor/mermaid-headless-shell"
      ;;
    *) info "no package support for this system, skipping" ;;
  esac
}

install_brew_packages() {
  if ! command -v brew >/dev/null 2>&1; then
    info "Homebrew not found, skipping. Install it from https://brew.sh then rerun."
  elif [ "$DRY_RUN" = 1 ]; then
    brew bundle check --file "$1" || true
  else
    brew bundle --file "$1"
  fi
}

as_root() {
  if [ "$(id -u)" = 0 ]; then run "$@"; else run sudo "$@"; fi
}

read_aptfile() {
  sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$1"
}

missing_apt_packages() {
  local pkg
  for pkg in "$@"; do
    [ "$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null)" = installed ] || echo "$pkg"
  done
}

apt_has() {
  [[ "$(LC_ALL=C apt-cache policy "$1" 2>/dev/null)" =~ Candidate:\ [^\(] ]]
}

install_apt_packages() {
  local pkg wanted=() missing=() available=()
  while read -r pkg; do wanted+=("$pkg"); done < <(read_aptfile "$1")
  while read -r pkg; do missing+=("$pkg"); done < <(missing_apt_packages "${wanted[@]}")
  if [ "${#missing[@]}" = 0 ]; then
    info "apt packages already installed"
    return
  fi

  as_root apt-get update || info "apt update failed, using the existing package lists"
  # One unknown name makes apt-get install nothing at all.
  for pkg in "${missing[@]}"; do
    if apt_has "$pkg"; then available+=("$pkg"); else info "not available from apt: $pkg"; fi
  done
  [ "${#available[@]}" -gt 0 ] || return 0
  as_root apt-get install -y "${available[@]}" || info "apt install failed, continuing"
}

install_mddog() {
  local script
  if command -v mdd >/dev/null 2>&1; then
    info "mddog already installed"
    return
  fi
  if [ "$DRY_RUN" = 1 ]; then
    info "would: install mddog from https://mddog.dev/install.sh"
    return
  fi
  # Downloaded before running, so a partial script is never executed.
  script="$(mktemp)"
  if ! curl -fsSL -o "$script" https://mddog.dev/install.sh; then
    info "could not download the mddog installer, skipping"
  elif ! sh "$script"; then
    info "mddog install failed, continuing"
  fi
  rm -f "$script"
}

# mermaid-cli needs Node 22.13 or later
node_supported() {
  local version major minor
  version="$(node --version 2>/dev/null)"
  IFS=. read -r major minor _ <<<"${version#v}"
  [ "${major:-0}" -gt 22 ] || { [ "${major:-0}" = 22 ] && [ "${minor:-0}" -ge 13 ]; }
}

# install_mermaid_cli <apparmor profile>
install_mermaid_cli() {
  local out
  if ! command -v mmdc >/dev/null 2>&1; then
    if ! command -v npm >/dev/null 2>&1; then
      info "npm not found, skipping mermaid-cli. Install Node 22.13 or later, then rerun."
      return
    fi
    if ! node_supported; then
      info "mermaid-cli needs Node 22.13 or later, found $(node --version 2>/dev/null || echo none), skipping"
      return
    fi
    run env PUPPETEER_SKIP_DOWNLOAD=true npm install -g --prefix "$HOME/.local" @mermaid-js/mermaid-cli ||
      { info "mermaid-cli install failed, continuing"; return; }
  else
    info "mermaid-cli already installed"
  fi
  [ "$DRY_RUN" = 0 ] || return 0

  if ! out="$(mermaid_renders)" && [[ "$out" == *"Could not find"* ]]; then
    install_mermaid_browser
    out="$(mermaid_renders)"
  fi
  if [[ "$out" == *"No usable sandbox"* ]]; then
    allow_mermaid_browser "$1" || return 0
    out="$(mermaid_renders)"
  fi
  if [ -z "$out" ]; then
    info "mermaid diagrams render"
  else
    info "mermaid-cli cannot render diagrams:"
    printf '%s\n' "$out" | head -n 8 | sed 's/^/    /'
  fi
}

# Renders a small diagram. Prints nothing on success, mmdc's output on failure.
mermaid_renders() {
  local dir out status=0
  dir="$(mktemp -d)"
  echo 'graph TD; A-->B' >"$dir/in.mmd"
  out="$(mmdc -i "$dir/in.mmd" -o "$dir/out.svg" 2>&1)"
  if [ ! -s "$dir/out.svg" ]; then
    printf '%s\n' "${out:-mmdc produced no output}"
    status=1
  fi
  rm -rf "$dir"
  return "$status"
}

# Only the headless shell is needed, not full Chrome.
install_mermaid_browser() {
  local cli
  cli="$(dirname "$(dirname "$(realpath "$(command -v mmdc)")")")"
  env PUPPETEER_CHROME_SKIP_DOWNLOAD=true node "$cli/node_modules/puppeteer/install.mjs" ||
    info "browser download failed"
}

# allow_mermaid_browser <apparmor profile>
allow_mermaid_browser() {
  local reply target=/etc/apparmor.d/mermaid-headless-shell
  info "AppArmor blocks the sandbox of the browser mermaid-cli renders with"
  if [ ! -t 0 ]; then
    info "rerun ./install.sh in a terminal to add a profile for it"
    return 1
  fi
  read -r -p "    add $target for it (needs sudo)? [y/N] " reply </dev/tty
  case "$reply" in
    y|Y) ;;
    *) info "skipped, mermaid diagrams will not render"; return 1 ;;
  esac
  as_root install -m 644 "$1" "$target" && as_root apparmor_parser -r "$target" ||
    { info "could not load the AppArmor profile"; return 1; }
}
