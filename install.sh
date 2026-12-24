#!/usr/bin/env bash

set -e

install_blesh() (
  [[ ! -r "$HOME/.local/share/blesh/ble.sh" ]] || exit 0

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

install_fzf_git() (
  [[ ! -r "$HOME/.local/share/fzf-git/fzf-git.sh" ]] || exit 0
  mkdir -p "$HOME/.local/share/fzf-git"
  curl -fsSL -o "$HOME/.local/share/fzf-git/fzf-git.sh" \
    'https://raw.githubusercontent.com/junegunn/fzf-git.sh/main/fzf-git.sh'
)

load_brew_shellenv() {
  if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv bash)"
  elif [ -x /usr/local/bin/brew ]; then
    eval "$(/usr/local/bin/brew shellenv bash)"
  elif [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
    eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv bash)"
  fi
}

if [[ ${1-} == --install-blesh ]]; then
  load_brew_shellenv
  if ! command -v brew >/dev/null 2>&1; then
    printf '%s\n' 'Homebrew is required to locate Bash for --install-blesh.' >&2
    exit 1
  fi
  install_blesh "$(brew --prefix)/bin/bash"
  exit 0
fi

# install homebrew
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(
    curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
  )"
fi

# source it
load_brew_shellenv

# install packages
brew install \
  bash \
  bash-completion@2 \
  zsh \
  starship \
  git \
  git-credential-manager \
  gh \
  lazygit \
  lazydocker \
  neovim \
  fd \
  tree-sitter-cli \
  git-delta \
  stow \
  fzf \
  zoxide \
  ripgrep \
  direnv \
  bat \
  eza \
  gcc \
  fastfetch \
  volta \
  jq \
  atuin \
  carapace \
  vivid

# Install a fixed release for the Bash 5.3 and fzf integration.
bash_path="$(brew --prefix)/bin/bash"
install_blesh "$bash_path"
install_fzf_git

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
stow -d "$script_dir" -t "$HOME" git zsh bash
touch "$HOME/.hushlogin"

# Register Homebrew Bash as a login shell.
if ! grep -Fxq "$bash_path" /etc/shells; then
  printf '%s\n' "$bash_path" | sudo tee -a /etc/shells >/dev/null
fi

# Use Bash as the login shell.
if [ "$(uname -s)" = "Darwin" ]; then
  chsh -s "$bash_path"
else
  sudo chsh -s "$bash_path" "$USER"
fi

# set timezone
if command -v timedatectl >/dev/null 2>&1; then
  sudo timedatectl set-timezone America/Argentina/Tucuman
elif command -v systemsetup >/dev/null 2>&1; then
  sudo systemsetup -settimezone America/Argentina/Tucuman
fi

# login into github
gh auth login --web

# setup github user in git
gh auth setup-git

# prompt the user for their name and email
read -r -p "Enter your name: " name
read -r -p "Enter your email: " email

# set the name and email in the global .gitconfig file
git config --global user.name "$name"
git config --global user.email "$email"

git config --global init.defaultBranch main
git config --global include.path ~/.config/git/delta-kanagawa-dragon.gitconfig

# Rebuild bat theme cache (used by bat and git-delta) and link theme for Codex.
BAT_CONFIG_DIR="$HOME/.config/bat" bat cache --build >/dev/null
mkdir -p ~/.codex/themes
ln -sfn ~/.config/bat/themes/Kanagawa-Dragon.tmTheme ~/.codex/themes/kanagawa-dragon.tmTheme

# Apply Kanagawa Dragon styles to carapace completions.
carapace --style 'carapace.Value=#8ba4b0'
carapace --style 'carapace.Description=#737c73'
carapace --style 'carapace.Usage=#c4b28a'
carapace --style 'carapace.FlagArg=#8ea4a2'
carapace --style 'carapace.FlagMultiArg=#a292a3'
carapace --style 'carapace.FlagNoArg=#8992a7'
carapace --style 'carapace.FlagOptArg=#b6927b'

# agents: ~/.agents/skills is the source, linked into each agent
mkdir -p ~/.claude/skills ~/.agents/skills
grep -qF '@~/.config/agents/CLAUDE-rules.md' ~/.claude/CLAUDE.md 2>/dev/null ||
  printf '\n@~/.config/agents/CLAUDE-rules.md\n' >> ~/.claude/CLAUDE.md
~/.config/agents/sync-skills.sh || true
