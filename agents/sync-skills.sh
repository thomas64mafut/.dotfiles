#!/usr/bin/env bash
# One source of truth for skills: ~/.agents/skills. Install there, link everywhere.
#   sync-skills.sh          fix what is safe, print summary + drift
#   sync-skills.sh --check  report only, change nothing (exit 1 on drift)
#   sync-skills.sh --hook   fix, then print SessionStart JSON only if drift
# Readers of ~/.agents/skills:
#   Codex        reads it natively
#   Antigravity  reads it through ~/.gemini/config/skills.json
#   Claude Code  needs a symlink per skill in ~/.claude/skills (targets below)
set -u

mode="${1:-}"
src="$HOME/.agents/skills"
targets=("$HOME/.claude/skills") # add a dir here for any agent that cannot read $src
agy_dir="$HOME/.gemini/config/skills"
agy_json="$HOME/.gemini/config/skills.json"
trash="$HOME/.agents/.trash/$(date +%F)"
state="$HOME/.cache/agents-sync.state"
exclude=" synced " # ~/.claude/skills/synced is managed by claude.ai

added=0 moved=0 pruned=0 plugins="skip"
drift=()

fix() { [ "$mode" != "--check" ]; }
to_trash() { mkdir -p "$trash" && mv "$1" "$trash/$2-$(basename "$1")"; }

mkdir -p "$src"

# 1. broken symlinks (only symlinks, never real dirs)
while IFS= read -r link; do
  if fix; then rm "$link" && pruned=$((pruned + 1))
  else drift+=("broken symlink $link -> run sync-skills.sh"); fi
done < <(find "$src" "${targets[@]}" -maxdepth 1 -type l ! -exec test -e {} \; -print 2>/dev/null)

# 2. skills installed straight into a target: move them into $src
for t in "${targets[@]}"; do
  tool="$(basename "$(dirname "$t")")" tool="${tool#.}"
  for dir in "$t"/*/; do
    dir="${dir%/}" name="$(basename "$dir")"
    [[ "$exclude" == *" $name "* ]] && continue
    [ -L "$dir" ] || [ ! -f "$dir/SKILL.md" ] && continue
    s="$src/$name"
    if [ -L "$s" ] && [ "$(realpath "$s")" = "$(realpath "$dir")" ]; then
      fix && rm "$s" && mv "$dir" "$s" && ln -s "$s" "$dir" && moved=$((moved + 1)) && continue
    elif [ ! -e "$s" ]; then
      fix && mv "$dir" "$s" && ln -s "$s" "$dir" && moved=$((moved + 1)) && continue
    elif diff -rq "$s" "$dir" >/dev/null 2>&1; then
      fix && to_trash "$dir" "$tool" && ln -s "$s" "$dir" && moved=$((moved + 1)) && continue
    else
      drift+=("skill '$name' differs between $src and $t -> keep one in $src, delete the other, run sync-skills.sh")
      continue
    fi
    drift+=("skill '$name' is a real dir in $t -> run sync-skills.sh")
  done
done

# 3. every skill in $src linked into every target
for dir in "$src"/*/; do
  dir="${dir%/}" name="$(basename "$dir")"
  [ -f "$dir/SKILL.md" ] || continue
  for t in "${targets[@]}"; do
    dst="$t/$name"
    [ -e "$dst" ] && [ "$(realpath "$dst")" = "$(realpath "$dir")" ] && continue
    ! fix && [ -d "$dst" ] && [ ! -L "$dst" ] && continue # already reported in step 2
    if [ -e "$dst" ] || [ -L "$dst" ]; then
      drift+=("$dst is not a link to $dir -> replace it with: ln -sfn $dir $dst")
    elif fix; then
      mkdir -p "$t" && ln -s "$dir" "$dst" && added=$((added + 1))
    else
      drift+=("skill '$name' not linked in $t -> run sync-skills.sh")
    fi
  done
done

# 4. Antigravity: $src registered in skills.json, no stale copies in its own skills dir
if [ -d "$HOME/.gemini/config" ]; then
  if ! jq -e --arg p "$src" '.entries[]? | select(.path == $p)' "$agy_json" >/dev/null 2>&1; then
    if fix; then
      tmp="$(mktemp)"
      { [ -s "$agy_json" ] && cat "$agy_json" || echo '{}'; } |
        jq --arg p "$src" '.entries = ((.entries // []) + [{path: $p}])' >"$tmp" && mv "$tmp" "$agy_json"
    else
      drift+=("$agy_json does not list $src -> run sync-skills.sh")
    fi
  fi
  while IFS= read -r p; do
    [ -e "${p/#\~/$HOME}" ] || drift+=("$agy_json lists missing dir $p -> remove that entry")
  done < <(jq -r '.entries[]?.path' "$agy_json" 2>/dev/null)
  for dir in "$agy_dir"/*/; do
    dir="${dir%/}" name="$(basename "$dir")"
    [ -L "$dir" ] || [ ! -e "$src/$name" ] && continue # links there belong to dev-skills/install.sh
    if diff -rq "$src/$name" "$dir" >/dev/null 2>&1; then
      if fix; then to_trash "$dir" antigravity && moved=$((moved + 1))
      else drift+=("$dir duplicates $src/$name -> run sync-skills.sh"); fi
    else
      drift+=("skill '$name' differs between $src and $agy_dir -> keep one in $src, delete the other")
    fi
  done
fi

# 5. Claude plugins in Codex (only when enabledPlugins changed or last run had drift)
if ! command -v codex >/dev/null 2>&1; then
  drift+=("codex not in PATH -> install codex CLI")
else
  enabled="$(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$HOME/.claude/settings.json" 2>/dev/null)"
  if command -v shasum >/dev/null 2>&1; then
    plugins_hash="$(printf '%s' "$enabled" | shasum | cut -c1-12)"
  else
    plugins_hash="$(printf '%s' "$enabled" | sha1sum | cut -c1-12)"
  fi
  last_hash="$(sed -n 's/^plugins=//p' "$state" 2>/dev/null)"

  plugin_drift=0
  if [ "$mode" = "--check" ] || [ "$plugins_hash" != "$last_hash" ]; then
    plugins="ok"
    list="$(codex plugin list 2>/dev/null)"
    while IFS= read -r p; do
      [ -n "$p" ] || continue
      name="${p%@*}" mkt="${p#*@}"
      awk -v n="$name" 'index($1, n "@") == 1 && /installed, enabled/ { found=1 } END { exit !found }' <<<"$list" && continue # any marketplace
      [ -e "$src/$name" ] && continue # covered as plain skill (e.g. caveman)
      if fix; then
        path="$HOME/.claude/plugins/marketplaces/$mkt"
        codex plugin marketplace list 2>/dev/null | grep -q "^$mkt " ||
          codex plugin marketplace add "$path" >/dev/null 2>&1
        codex plugin add "$p" >/dev/null 2>&1 && continue
      fi
      plugin_drift=1
      drift+=("plugin '$p' enabled in Claude but not in Codex -> codex plugin marketplace add ~/.claude/plugins/marketplaces/$mkt && codex plugin add $p")
    done <<<"$enabled"
    [ "$plugin_drift" = 1 ] && plugins="drift"
  fi
  # ponytail: store hash only when clean, so plugin drift gets re-checked every run
  if fix; then
    mkdir -p "$(dirname "$state")"
    [ "$plugin_drift" = 1 ] && plugins_hash="$last_hash"
    printf 'plugins=%s\n' "$plugins_hash" >"$state"
  fi
fi

# 6. mode rules in Codex
for m in caveman ponytail; do
  grep -qi "$m" "$HOME/.codex/AGENTS.md" 2>/dev/null ||
    drift+=("~/.codex/AGENTS.md does not enable $m -> add the $m default-mode paragraph")
done

# 7. broken @imports in ~/.claude/CLAUDE.md
while IFS= read -r imp; do
  f="${imp/#\~/$HOME}"
  [ -e "$f" ] || drift+=("~/.claude/CLAUDE.md imports missing file $imp -> fix or remove that @line")
done < <(sed -n 's/^@\([^ ]*\).*/\1/p' "$HOME/.claude/CLAUDE.md" 2>/dev/null)

if [ "$mode" = "--hook" ]; then
  [ ${#drift[@]} -eq 0 ] && exit 0
  msg="agents-sync DRIFT (agent skills/config):"
  for d in "${drift[@]}"; do msg+=$'\n'"- $d"; done
  jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
  exit 0
fi

fix && echo "+$added linked, $moved moved to $src, -$pruned broken, plugins: $plugins"
for d in "${drift[@]}"; do echo "DRIFT: $d"; done
[ ${#drift[@]} -eq 0 ]
