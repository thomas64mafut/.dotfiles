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
targets=("$HOME/.claude/skills")
agy_dir="$HOME/.gemini/config/skills"
agy_json="$HOME/.gemini/config/skills.json"
trash="$HOME/.agents/.trash/$(date +%F)"
exclude=" synced " # ~/.claude/skills/synced is managed by claude.ai

added=0 moved=0 pruned=0
drift=()

fix() { [ "$mode" != "--check" ]; }
to_trash() { mkdir -p "$trash" && mv "$1" "$trash/$2-$(basename "$1")"; }

mkdir -p "$src"

# 1. Remove broken symlinks (never touch real directories).
while IFS= read -r link; do
  if fix; then rm "$link" && pruned=$((pruned + 1))
  else drift+=("broken symlink $link -> run sync-skills.sh"); fi
done < <(find "$src" "${targets[@]}" -maxdepth 1 -type l ! -exec test -e {} \; -print 2>/dev/null)

# 2. Move skills installed straight into a target into $src and link back.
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

# 3. Link every skill in $src into every target.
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

# 4. Antigravity: register $src in skills.json and prune duplicate copies.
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
    [ -L "$dir" ] || [ ! -e "$src/$name" ] && continue # symlinks belong to dev-skills/install.sh
    if diff -rq "$src/$name" "$dir" >/dev/null 2>&1; then
      if fix; then to_trash "$dir" antigravity && moved=$((moved + 1))
      else drift+=("$dir duplicates $src/$name -> run sync-skills.sh"); fi
    else
      drift+=("skill '$name' differs between $src and $agy_dir -> keep one in $src, delete the other")
    fi
  done
fi

# 5. Check broken @imports in ~/.claude/CLAUDE.md.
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

fix && echo "+$added linked, $moved moved to $src, -$pruned broken"
for d in "${drift[@]}"; do echo "DRIFT: $d"; done
[ ${#drift[@]} -eq 0 ]
