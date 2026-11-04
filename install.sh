#!/usr/bin/env bash

set -e

# install homebrew
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(
    curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
  )"
fi

# source it
if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [ -x /usr/local/bin/brew ]; then
  eval "$(/usr/local/bin/brew shellenv)"
elif [ -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

# install packages
brew install \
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
  volta

# add zsh to shells
zsh_path="$(command -v zsh)"

if ! grep -Fxq "$zsh_path" /etc/shells; then
  echo "$zsh_path" | sudo tee -a /etc/shells >/dev/null
fi

# use zsh as main shell
if [ "$(uname -s)" = "Darwin" ]; then
  chsh -s "$zsh_path"
else
  sudo chsh -s "$zsh_path" "$USER"
fi

# set timezone
if command -v timedatectl >/dev/null 2>&1; then
  sudo timedatectl set-timezone America/Argentina/Tucuman
elif command -v systemsetup >/dev/null 2>&1; then
  sudo systemsetup -settimezone America/Argentina/Tucuman
fi

# stow
stow git
stow zsh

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

# agents: codex-delegate skill + Claude -> Codex skill sync
mkdir -p ~/.claude/skills ~/.agents/skills
ln -sfn ~/.config/agents/skills/codex-delegate ~/.claude/skills/codex-delegate
ln -sfn ~/.config/agents/skills/codex-delegate ~/.agents/skills/codex-delegate
grep -qF '@~/.config/agents/CLAUDE-rules.md' ~/.claude/CLAUDE.md 2>/dev/null ||
  printf '\n@~/.config/agents/CLAUDE-rules.md\n' >> ~/.claude/CLAUDE.md
~/.config/agents/sync-skills.sh || true
