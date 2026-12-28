# .dotfiles (`~/.config`)

Single personal repo for shell (`bash`), CLI configs, agent rules/sync (`agents/`) and cross-platform setup (`macOS` + `CachyOS`). Shared team skills live in `dev-skills` and are synced automatically by `sync.sh`.

## Scripts

- `install.sh [--dry-run]`: first-time machine setup. Detects macOS (`brew`) or CachyOS/Arch (`pacman` lean headless agent-box set with SSH, Tailscale, Rex server, T3 Code, Claude Code, Codex, Graphify), then runs `sync.sh`.
- `sync.sh [--dry-run] [--update]`: daily sync on any machine. Pulls `~/.config`, runs `stow bash`, updates `~/dev/dev-skills` and runs its installer, links `rex` skill, and runs `agents/sync-skills.sh`.

## CachyOS remote setup (from fresh machine)

### 1. Enable SSH on CachyOS (local console, once)

```bash
sudo pacman -Syu --needed openssh tailscale git
sudo systemctl enable --now sshd tailscaled
ip -4 -brief addr show
```

### 2. Copy SSH key from Mac

```bash
ssh-copy-id <user>@<cachyos-lan-ip>
ssh <user>@<cachyos-lan-ip>
```

Optional hardening (`/etc/ssh/sshd_config.d/99-hardening.conf`):

```sshconfig
PasswordAuthentication no
PermitRootLogin no
```

Then `sudo systemctl reload sshd`.

### 3. Clone into `~/.config` and run `install.sh`

```bash
cd ~/.config
git init -b main
git remote add origin https://github.com/thomas64mafut/.dotfiles.git
git fetch origin
git checkout -f main

~/.config/install.sh --dry-run
~/.config/install.sh
```

> If `stow` reports existing `~/.bashrc` or `~/.bash_profile` created by CachyOS, move them aside (`mv ~/.bashrc ~/.bashrc.bak`) and re-run `~/.config/sync.sh`.

### 4. Auth and remote services (on CachyOS)

```bash
sudo tailscale up --ssh
gh auth login --web && gh auth setup-git
claude
codex
t3 up --connect --lan
t3 service protect
```

After T3 Code installs the Antigravity runtime, run `~/.config/sync.sh` once more so `dev-skills/install.sh` links Antigravity skills into `~/.gemini/config/skills`.

### 5. Connect from Mac

Add to `~/.ssh/config` on the Mac using the Tailscale IP/hostname (`tailscale ip -4`):

```sshconfig
Host cachy
  HostName <tailscale-ip-or-host>
  User <user>
  ServerAliveInterval 30
```

- **Rex**: `Rex.app` -> Add Remote Host -> `ssh://cachy` (or `rex -S ssh://cachy ls`).
- **T3 Code**: open the `t3 up --connect --lan` link/code, or `Settings -> Add SSH Host -> cachy`.

## Syncing changes between machines

Edit in `~/.config`, commit and push. On the other machine:

```bash
~/.config/sync.sh            # pull dotfiles, re-stow, sync dev-skills and skills
~/.config/sync.sh --update   # also update Claude/Codex/Antigravity plugins
```
