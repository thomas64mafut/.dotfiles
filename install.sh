#!/usr/bin/env bash
set -euo pipefail

dry_run=false
only_blesh=false
target_os="${INSTALL_TARGET_OS:-}"
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --install-blesh) only_blesh=true ;;
    -h|--help)
      printf 'Usage: %s [--dry-run] [--install-blesh]\n' "$0"
      exit 0
      ;;
    *)
      printf 'Unknown flag: %s\nUsage: %s [--dry-run] [--install-blesh]\n' "$arg" "$0" >&2
      exit 2
      ;;
  esac
done

if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
  printf 'ERROR: run as your normal user, not root (sudo is invoked only where needed).\n' >&2
  exit 1
fi

config_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
export PATH="$HOME/.local/bin:$HOME/.t3/bin:$PATH"

run() {
  if "$dry_run"; then
    printf 'DRY-RUN:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

run_shell() {
  local cmd=$1
  if "$dry_run"; then
    printf 'DRY-RUN: bash -l -o pipefail -c %q\n' "$cmd"
  else
    bash -l -o pipefail -c "$cmd"
  fi
}

install_blesh() (
  [[ ! -r "$HOME/.local/share/blesh/ble.sh" ]] || exit 0
  if "$dry_run"; then
    printf 'DRY-RUN: install ble.sh into %s/.local/share/blesh\n' "$HOME"
    exit 0
  fi
  scratch_dir=$(mktemp -d)
  trap 'rm -rf -- "$scratch_dir"' EXIT
  curl -fsSL -o "$scratch_dir/ble.tar.xz" \
    'https://github.com/akinomyoga/ble.sh/releases/download/nightly/ble-nightly-20261031+1529427.tar.xz'
  tar -xJf "$scratch_dir/ble.tar.xz" -C "$scratch_dir"
  shopt -s nullglob
  ble_scripts=("$scratch_dir"/*/ble.sh)
  [[ ! -f "$scratch_dir/ble.sh" ]] || ble_scripts+=("$scratch_dir/ble.sh")
  if [[ ${#ble_scripts[@]} != 1 || ! -f ${ble_scripts[0]} ]]; then
    printf '%s\n' 'Expected exactly one ble.sh installer in the release archive.' >&2
    exit 1
  fi
  "$1" "${ble_scripts[0]}" --install "$HOME/.local/share"
)

install_fzf_git() {
  [[ ! -r "$HOME/.local/share/fzf-git/fzf-git.sh" ]] || return 0
  run mkdir -p "$HOME/.local/share/fzf-git"
  run curl -fsSL -o "$HOME/.local/share/fzf-git/fzf-git.sh" \
    'https://raw.githubusercontent.com/junegunn/fzf-git.sh/main/fzf-git.sh'
}

load_brew_shellenv() {
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    if [[ -x "$b" ]]; then
      eval "$("$b" shellenv bash)"
      return
    fi
  done
}

apply_kanagawa_themes() {
  if command -v bat >/dev/null 2>&1 || "$dry_run"; then
    run env BAT_CONFIG_DIR="$config_dir/bat" bat cache --build
  fi
  run mkdir -p "$HOME/.codex/themes"
  run ln -sfn "$config_dir/bat/themes/Kanagawa-Dragon.tmTheme" "$HOME/.codex/themes/kanagawa-dragon.tmTheme"
}

if "$only_blesh"; then
  load_brew_shellenv
  if ! "$dry_run" && ! command -v brew >/dev/null 2>&1; then
    printf 'Homebrew is required for --install-blesh.\n' >&2
    exit 1
  fi
  bash_bin="$(command -v brew >/dev/null 2>&1 && printf '%s/bin/bash' "$(brew --prefix)" || printf bash)"
  install_blesh "$bash_bin"
  exit 0
fi

if [[ -z "$target_os" ]]; then
  if [[ "$(uname -s)" == Darwin ]]; then
    target_os=macos
  elif command -v pacman >/dev/null 2>&1; then
    target_os=arch
  else
    printf 'ERROR: unsupported OS (expected macOS or Arch/CachyOS with pacman).\n' >&2
    exit 1
  fi
fi

if [[ "$target_os" == macos ]]; then
  load_brew_shellenv
  if ! command -v brew >/dev/null 2>&1; then
    run_shell 'curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh | /bin/bash'
    "$dry_run" || load_brew_shellenv
  fi

  brew_pkgs=(
    bash bash-completion@2 starship git git-credential-manager gh
    lazygit lazydocker neovim fd tree-sitter-cli git-delta stow
    fzf zoxide ripgrep direnv bat eza gcc fastfetch volta jq
    atuin carapace vivid
  )
  run brew install "${brew_pkgs[@]}"

  bash_path="$(command -v brew >/dev/null 2>&1 && printf '%s/bin/bash' "$(brew --prefix)" || printf /opt/homebrew/bin/bash)"
  install_blesh "$bash_path"
  if ! "$dry_run"; then
    grep -Fxq "$bash_path" /etc/shells || printf '%s\n' "$bash_path" | sudo tee -a /etc/shells >/dev/null
    [[ "${SHELL:-}" == "$bash_path" ]] || chsh -s "$bash_path"
  fi

  if command -v carapace >/dev/null 2>&1 || "$dry_run"; then
    run carapace --style 'carapace.Value=#8ba4b0'
    run carapace --style 'carapace.Description=#737c73'
    run carapace --style 'carapace.Usage=#c4b28a'
    run carapace --style 'carapace.FlagArg=#8ea4a2'
    run carapace --style 'carapace.FlagMultiArg=#a292a3'
    run carapace --style 'carapace.FlagNoArg=#8992a7'
    run carapace --style 'carapace.FlagOptArg=#b6927b'
  fi

elif [[ "$target_os" == arch ]]; then
  # Lean headless agent-box set for CachyOS / Arch.
  pacman_pkgs=(
    git git-delta github-cli jq curl openssh tailscale
    nodejs npm uv
    bash bash-completion tmux stow starship neovim
    fzf zoxide ripgrep bat eza lazygit
  )
  run sudo pacman -Syu --needed --noconfirm "${pacman_pkgs[@]}"
  run sudo systemctl enable --now sshd tailscaled
  run sudo loginctl enable-linger "$USER"
  if [[ "${SHELL:-}" != /usr/bin/bash ]]; then
    run sudo chsh -s /usr/bin/bash "$USER"
  fi
  if command -v timedatectl >/dev/null 2>&1 &&
    [[ "$(timedatectl show -p Timezone --value 2>/dev/null || true)" != America/Argentina/Tucuman ]]; then
    run sudo timedatectl set-timezone America/Argentina/Tucuman
  fi

  if ! command -v rex >/dev/null 2>&1 || "$dry_run"; then
    run_shell 'curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh'
  fi
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  run rex server install

  if ! command -v t3 >/dev/null 2>&1 || "$dry_run"; then
    run_shell 'curl -fsSL https://t3.codes/install.sh | sh'
  fi

  if ! command -v claude >/dev/null 2>&1 || "$dry_run"; then
    run_shell 'curl -fsSL https://claude.ai/install.sh | bash'
  fi
  if ! command -v codex >/dev/null 2>&1 || "$dry_run"; then
    run_shell 'curl -fsSL https://chatgpt.com/codex/install.sh | sh'
  fi
  if ! command -v graphify >/dev/null 2>&1 || "$dry_run"; then
    run uv tool install --upgrade graphifyy
  fi
  run graphify install
else
  printf 'ERROR: invalid INSTALL_TARGET_OS=%s (expected macos or arch)\n' "$target_os" >&2
  exit 2
fi

# Shared non-interactive setup across macOS and CachyOS.
install_fzf_git
run touch "$HOME/.hushlogin"
apply_kanagawa_themes
run git config --global init.defaultBranch main
run git config --global include.path "$config_dir/git/delta-kanagawa-dragon.gitconfig"

if "$dry_run"; then
  run "$config_dir/sync.sh" --dry-run
else
  run "$config_dir/sync.sh"
fi

if [[ "$target_os" == arch ]]; then
  cat <<'EOF'

== Manual steps (once per CachyOS host)
1. Tailscale:
   sudo tailscale up --ssh
2. Git & GitHub:
   gh auth login --web && gh auth setup-git
3. Agent logins:
   claude
   codex
   # After enabling Antigravity in T3 Code, re-run ~/.config/sync.sh to link its skills.
4. T3 Code headless service:
   t3 up --connect --lan
   t3 service protect
5. Verify:
   rex server status && t3 status && tailscale ip -4
EOF
fi
