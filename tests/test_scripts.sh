#!/usr/bin/env bash
set -euo pipefail

config_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

bash -n "$config_dir/install.sh"
bash -n "$config_dir/sync.sh"
bash -n "$config_dir/agents/sync-skills.sh"
bash -n "$config_dir/bash/.bashrc"

# 1. Verify sync.sh --dry-run and --update propagation.
out_sync=$("$config_dir/sync.sh" --dry-run)
for expected in \
  "git -C $config_dir pull --ff-only" \
  "stow -d $config_dir -t $HOME bash" \
  "dev-skills/install.sh --dry-run" \
  "CLAUDE-rules.md" \
  "sync-skills.sh --check"; do
  grep -Fq "$expected" <<<"$out_sync" || {
    printf 'FAIL (sync.sh): missing %s\n' "$expected" >&2
    exit 1
  }
done

out_sync_upd=$("$config_dir/sync.sh" --dry-run --update)
grep -Fq "dev-skills/install.sh --dry-run --update" <<<"$out_sync_upd" || {
  printf 'FAIL (sync.sh --update): --update not forwarded\n' >&2
  exit 1
}

# 2. Verify Arch/CachyOS install.sh --dry-run, order (graphify before sync.sh), and lean profile.
out_arch=$(INSTALL_TARGET_OS=arch "$config_dir/install.sh" --dry-run)
for expected in \
  "sudo pacman -Syu --needed --noconfirm" \
  "sudo systemctl enable --now sshd tailscaled" \
  "sudo loginctl enable-linger" \
  "sudo chsh -s /usr/bin/bash" \
  "bash -l -o pipefail -c" \
  "rex server install" \
  "graphify install" \
  "git config --global init.defaultBranch main" \
  "sync.sh --dry-run"; do
  grep -Fq "$expected" <<<"$out_arch" || {
    printf 'FAIL (install.sh arch): missing %s\n' "$expected" >&2
    exit 1
  }
done

graphify_line=$(grep -nF "graphify install" <<<"$out_arch" | head -n1 | cut -d: -f1)
sync_line=$(grep -nF "sync.sh --dry-run" <<<"$out_arch" | head -n1 | cut -d: -f1)
if [[ "$graphify_line" -ge "$sync_line" ]]; then
  printf 'FAIL (install.sh arch): graphify install must run before sync.sh\n' >&2
  exit 1
fi

for excluded in fastfetch glow vivid carapace atuin lazydocker zsh; do
  if grep -Fq " $excluded" <<<"$out_arch"; then
    printf 'FAIL (install.sh arch): unexpected bloat package %s\n' "$excluded" >&2
    exit 1
  fi
done

# 3. Verify macOS install.sh --dry-run and --install-blesh --dry-run (no filesystem writes).
out_mac=$(INSTALL_TARGET_OS=macos "$config_dir/install.sh" --dry-run)
grep -Fq "brew install" <<<"$out_mac" || { printf 'FAIL (install.sh macos): missing brew install\n' >&2; exit 1; }
grep -Fq "sync.sh --dry-run" <<<"$out_mac" || { printf 'FAIL (install.sh macos): missing sync.sh\n' >&2; exit 1; }

tmp_home=$(mktemp -d)
trap 'rm -rf -- "$tmp_home"' EXIT
out_blesh=$(HOME="$tmp_home" "$config_dir/install.sh" --install-blesh --dry-run)
grep -Fq "DRY-RUN: install ble.sh" <<<"$out_blesh" || {
  printf 'FAIL (--install-blesh --dry-run): expected dry-run output\n' >&2
  exit 1
}
[[ ! -e "$tmp_home/.local/share/blesh" ]] || {
  printf 'FAIL (--install-blesh --dry-run): modified filesystem\n' >&2
  exit 1
}

# 4. Real (non-dry-run) sync.sh test in isolated HOME: dirty repo warning + idempotent CLAUDE.md + Bash 3.2 safety.
fake_dev="$tmp_home/dev/dev-skills"
mkdir -p "$fake_dev" "$tmp_home/bin"
git -C "$fake_dev" init -q
printf '#!/usr/bin/env bash\nexit 0\n' > "$fake_dev/install.sh"
chmod +x "$fake_dev/install.sh"
printf 'dirty\n' > "$fake_dev/dirty.txt"
# Stub stow so isolated HOME does not need real stow writes.
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp_home/bin/stow"
chmod +x "$tmp_home/bin/stow"

run_shell_bin=/bin/bash
[[ -x "$run_shell_bin" ]] || run_shell_bin=bash

sync_err=$(HOME="$tmp_home" DEV_SKILLS_DIR="$fake_dev" PATH="$tmp_home/bin:$PATH" "$run_shell_bin" "$config_dir/sync.sh" 2>&1 >/dev/null || true)
grep -Fq "uncommitted changes; skipping git pull" <<<"$sync_err" || {
  printf 'FAIL (sync.sh dirty): expected dirty repo warning, got: %s\n' "$sync_err" >&2
  exit 1
}
# Run a second time to verify idempotency of CLAUDE.md import.
HOME="$tmp_home" DEV_SKILLS_DIR="$fake_dev" PATH="$tmp_home/bin:$PATH" "$run_shell_bin" "$config_dir/sync.sh" >/dev/null 2>&1 || true
count=$(grep -Fc '@~/.config/agents/CLAUDE-rules.md' "$tmp_home/.claude/CLAUDE.md" || true)
if [[ "$count" -ne 1 ]]; then
  printf 'FAIL (sync.sh CLAUDE.md): expected 1 import line, got %s\n' "$count" >&2
  exit 1
fi

# 5. Reject invalid flags and invalid INSTALL_TARGET_OS.
if "$config_dir/install.sh" --bad-flag >/dev/null 2>&1; then
  printf 'FAIL: install.sh should reject invalid flags\n' >&2
  exit 1
fi
if INSTALL_TARGET_OS=windows "$config_dir/install.sh" --dry-run >/dev/null 2>&1; then
  printf 'FAIL: install.sh should reject invalid INSTALL_TARGET_OS\n' >&2
  exit 1
fi
if "$config_dir/sync.sh" --bad-flag >/dev/null 2>&1; then
  printf 'FAIL: sync.sh should reject invalid flags\n' >&2
  exit 1
fi

printf 'OK: install.sh, sync.sh, sync-skills.sh and .bashrc passed all checks\n'
