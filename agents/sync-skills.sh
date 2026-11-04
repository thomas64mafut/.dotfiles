#!/usr/bin/env bash
# Sync Claude Code skills/plugins into Codex and report config drift.
#   sync-skills.sh          fix what is safe, print summary + drift
#   sync-skills.sh --check  report only, change nothing (exit 1 on drift)
#   sync-skills.sh --hook   fix, then print SessionStart JSON only if drift
set -u

mode="${1:-}"
claude_skills="$HOME/.claude/skills"
codex_skills="$HOME/.agents/skills"
state="$HOME/.cache/agents-sync.state"
exclude=" synced .trash "

added=0 pruned=0 plugins="skip"
drift=()

fix() { [ "$mode" != "--check" ]; }

# 1. skills in Claude missing in Codex; 2. collisions
for dir in "$claude_skills"/*/; do
  name="$(basename "$dir")"
  [[ "$exclude" == *" $name "* ]] && continue
  [ -f "$dir/SKILL.md" ] || continue
  src="$(realpath "$dir")"
  dst="$codex_skills/$name"
  if [ ! -e "$dst" ]; then
    if fix; then ln -s "$src" "$dst" && added=$((added + 1))
    else drift+=("skill '$name' missing in Codex -> run sync-skills.sh"); fi
  elif [ "$(realpath "$dst")" != "$src" ] && ! diff -rq "$src" "$dst" >/dev/null 2>&1; then
    drift+=("skill '$name' differs between $claude_skills and $codex_skills -> pick one source, replace the other with a symlink")
  fi
done

# 3. broken symlinks (only symlinks, never real dirs)
while IFS= read -r link; do
  if fix; then rm "$link" && pruned=$((pruned + 1))
  else drift+=("broken symlink $link -> run sync-skills.sh"); fi
done < <(find "$claude_skills" "$codex_skills" -maxdepth 1 -type l ! -exec test -e {} \; -print 2>/dev/null)

# 4. Claude plugins in Codex (only when enabledPlugins changed or last run had drift)
codex_version="$(codex --version 2>/dev/null)"
if [ -z "$codex_version" ]; then
  drift+=("codex not in PATH -> install codex CLI")
else
  enabled="$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$HOME/.claude/settings.json" 2>/dev/null)"
  plugins_hash="$(printf '%s' "$enabled" | shasum | cut -c1-12)"
  last_hash="$(sed -n 's/^plugins=//p' "$state" 2>/dev/null)"
  last_version="$(sed -n 's/^codex=//p' "$state" 2>/dev/null)"
  [ -n "$last_version" ] && [ "$last_version" != "$codex_version" ] &&
    drift+=("codex changed $last_version -> $codex_version: check codex-delegate flags still work (codex exec --help)")

  plugin_drift=0
  if [ "$mode" = "--check" ] || [ "$plugins_hash" != "$last_hash" ]; then
    plugins="ok"
    list="$(codex plugin list 2>/dev/null)"
    for p in $enabled; do
      name="${p%@*}" mkt="${p#*@}"
      grep -q "^$p .*installed, enabled" <<<"$list" && continue
      [ -e "$codex_skills/$name" ] && continue # covered as plain skill (e.g. caveman)
      if fix; then
        path="$HOME/.claude/plugins/marketplaces/$mkt"
        codex plugin marketplace list 2>/dev/null | grep -q "^$mkt " ||
          codex plugin marketplace add "$path" >/dev/null 2>&1
        codex plugin add "$p" >/dev/null 2>&1 && continue
      fi
      plugin_drift=1
      drift+=("plugin '$p' enabled in Claude but not in Codex -> codex plugin marketplace add ~/.claude/plugins/marketplaces/$mkt && codex plugin add $p")
    done
    [ "$plugin_drift" = 1 ] && plugins="drift"
  fi
  # ponytail: store hash only when clean, so plugin drift gets re-checked every run
  if fix; then
    mkdir -p "$(dirname "$state")"
    [ "$plugin_drift" = 1 ] && plugins_hash="$last_hash"
    printf 'codex=%s\nplugins=%s\n' "$codex_version" "$plugins_hash" >"$state"
  fi
fi

# 5. mode rules in Codex
for m in caveman ponytail; do
  grep -qi "$m" "$HOME/.codex/AGENTS.md" 2>/dev/null ||
    drift+=("~/.codex/AGENTS.md does not enable $m -> add the $m default-mode paragraph")
done

# 6. broken @imports in ~/.claude/CLAUDE.md
while IFS= read -r imp; do
  f="${imp/#\~/$HOME}"
  [ -e "$f" ] || drift+=("~/.claude/CLAUDE.md imports missing file $imp -> fix or remove that @line")
done < <(sed -n 's/^@\([^ ]*\).*/\1/p' "$HOME/.claude/CLAUDE.md" 2>/dev/null)

if [ "$mode" = "--hook" ]; then
  [ ${#drift[@]} -eq 0 ] && exit 0
  msg="agents-sync DRIFT (Claude vs Codex config):"
  for d in "${drift[@]}"; do msg+=$'\n'"- $d"; done
  jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
  exit 0
fi

fix && echo "+$added skills, -$pruned broken, plugins: $plugins"
for d in "${drift[@]}"; do echo "DRIFT: $d"; done
[ ${#drift[@]} -eq 0 ]
