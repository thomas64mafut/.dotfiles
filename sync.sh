#!/usr/bin/env bash
set -euo pipefail

dry_run=false
update=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    --update) update=true ;;
    -h|--help)
      printf 'Usage: %s [--dry-run] [--update]\n' "$0"
      exit 0
      ;;
    *)
      printf 'Unknown flag: %s\nUsage: %s [--dry-run] [--update]\n' "$arg" "$0" >&2
      exit 2
      ;;
  esac
done

config_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
dev_skills_repo="${DEV_SKILLS_REPO:-https://github.com/thomas64mafut/dev-skills.git}"
dev_skills_dir="${DEV_SKILLS_DIR:-$HOME/dev/dev-skills}"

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

pull_if_clean() {
  local dir=$1
  [[ -d "$dir/.git" ]] || return 0
  if "$dry_run"; then
    run git -C "$dir" pull --ff-only
  elif [[ -z "$(git -C "$dir" status --porcelain)" ]]; then
    run git -C "$dir" pull --ff-only
  else
    printf 'WARN: %s has uncommitted changes; skipping git pull.\n' "$dir" >&2
  fi
}

# 1. Pull dotfiles repo when clean.
pull_if_clean "$config_dir"

# 2. Re-apply Bash home symlinks from ~/.config (git/ignore is read natively by git).
if command -v stow >/dev/null 2>&1 || "$dry_run"; then
  run stow -d "$config_dir" -t "$HOME" bash
else
  printf 'WARN: stow not found; skipping dotfile symlinks.\n' >&2
fi

# 3. Sync shared dev-skills repo and run its installer.
if [[ ! -d "$dev_skills_dir/.git" ]]; then
  run mkdir -p "$(dirname "$dev_skills_dir")"
  run git clone "$dev_skills_repo" "$dev_skills_dir"
else
  pull_if_clean "$dev_skills_dir"
fi

install_args=()
"$dry_run" && install_args+=(--dry-run)
"$update" && install_args+=(--update)
if [[ -x "$dev_skills_dir/install.sh" ]] || "$dry_run"; then
  run "$dev_skills_dir/install.sh" ${install_args[@]+"${install_args[@]}"}
fi

# 4. Sync personal Claude rules, Rex skill and ~/.agents/skills links.
if "$dry_run"; then
  printf 'DRY-RUN: ensure @~/.config/agents/CLAUDE-rules.md in %s/.claude/CLAUDE.md\n' "$HOME"
else
  mkdir -p "$HOME/.claude/skills" "$HOME/.agents/skills"
  grep -qF '@~/.config/agents/CLAUDE-rules.md' "$HOME/.claude/CLAUDE.md" 2>/dev/null ||
    printf '\n@~/.config/agents/CLAUDE-rules.md\n' >> "$HOME/.claude/CLAUDE.md"
fi

if command -v rex >/dev/null 2>&1 || "$dry_run"; then
  run rex skill setup
fi

if [[ -x "$config_dir/agents/sync-skills.sh" ]]; then
  if "$dry_run"; then
    run "$config_dir/agents/sync-skills.sh" --check
  else
    run "$config_dir/agents/sync-skills.sh" || true
  fi
fi
