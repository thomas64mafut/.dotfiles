_bash_source_cached() {
  local name="$1" bin="$2"
  shift 2
  local cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/bash"
  local cache_file="$cache_dir/$name.bash"
  if [[ ! -r "$cache_file" || ! -s "$cache_file" || "$bin" -nt "$cache_file" || "${bin%/*}" -nt "$cache_file" ]]; then
    if mkdir -p "$cache_dir" 2>/dev/null; then
      local tmp_file
      if tmp_file="$(mktemp "$cache_dir/$name.XXXXXX" 2>/dev/null)"; then
        if "$@" >"$tmp_file" && [[ -s "$tmp_file" ]]; then
          mv -f "$tmp_file" "$cache_file"
        else
          rm -f "$tmp_file"
          return 1
        fi
      fi
    fi
  fi
  if [[ -r "$cache_file" && -s "$cache_file" ]]; then
    source "$cache_file"
  else
    eval "$("$@")"
  fi
}

if [[ -z ${HOMEBREW_PREFIX-} || ":$PATH:" != *":$HOMEBREW_PREFIX/bin:"* ]]; then
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    if [[ -x "$brew_bin" ]]; then
      _bash_source_cached brew "$brew_bin" env -u HOMEBREW_PREFIX PATH=/usr/bin:/bin "$brew_bin" shellenv bash
      break
    fi
  done
  unset brew_bin
fi

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export EDITOR=nvim VISUAL=nvim
[[ -d "$XDG_CONFIG_HOME/eza" ]] && export EZA_CONFIG_DIR="$XDG_CONFIG_HOME/eza"
[[ -r "$XDG_CONFIG_HOME/ripgrep/config" ]] && export RIPGREP_CONFIG_PATH="$XDG_CONFIG_HOME/ripgrep/config"
[[ -r "$XDG_CONFIG_HOME/glow/kanagawa-dragon.json" ]] && export GLAMOUR_STYLE="$XDG_CONFIG_HOME/glow/kanagawa-dragon.json"
export PNPM_HOME="$HOME/.local/share/pnpm"
for path_entry in "$PNPM_HOME" "$HOME/.volta/bin" "$HOME/.antigravity-ide/antigravity-ide/bin" "$HOME/.t3/bin" "$HOME/.local/bin"; do
  case ":$PATH:" in
    *":$path_entry:"*) ;;
    *) export PATH="$path_entry:$PATH" ;;
  esac
done
unset path_entry

if [[ $- != *i* ]]; then
  unset -f _bash_source_cached
  return 0
fi

HISTFILE="$HOME/.bash_history"
HISTSIZE=50000
HISTFILESIZE=50000
HISTCONTROL=ignoreboth:erasedups
HISTIGNORE='ls:ll:lss:cd:cd -:pwd:exit:clear:gs:lg:ld'
HISTTIMEFORMAT='%F %T '
shopt -s histappend autocd cdspell dirspell interactive_comments checkwinsize histverify globstar extglob

if hash bat 2>/dev/null; then
  export MANPAGER="sh -c 'col -bx | bat -l man -p'"
fi

if hash vivid 2>/dev/null; then
  _vivid_ls_colors() {
    local colors
    colors="$("${BASH_CMDS[vivid]}" generate "$1")" || return 1
    printf 'export LS_COLORS=%q\n' "$colors"
  }
  _vivid_theme_file="${XDG_CONFIG_HOME:-$HOME/.config}/vivid/themes/kanagawa-dragon.yml"
  if [[ -r "$_vivid_theme_file" ]]; then
    _bash_source_cached vivid-kanagawa-dragon "$_vivid_theme_file" _vivid_ls_colors kanagawa-dragon
  else
    _bash_source_cached vivid-ansi "${BASH_CMDS[vivid]}" _vivid_ls_colors ansi
  fi
  unset -f _vivid_ls_colors
  unset _vivid_theme_file
fi

if [[ -n ${HOMEBREW_PREFIX-} ]]; then
  if [[ -r "$HOMEBREW_PREFIX/etc/profile.d/bash_completion.sh" ]]; then
    source "$HOMEBREW_PREFIX/etc/profile.d/bash_completion.sh"
  else
    for completion in "$HOMEBREW_PREFIX/etc/bash_completion.d/"*; do
      [[ ! -f "$completion" || ! -r "$completion" ]] || source "$completion"
    done
    unset completion
  fi
elif [[ -r /usr/share/bash-completion/bash_completion ]]; then
  source /usr/share/bash-completion/bash_completion
fi

if hash carapace 2>/dev/null; then
  export CARAPACE_BRIDGES='zsh,fish,bash,insubshell'
  _bash_source_cached carapace "${BASH_CMDS[carapace]}" "${BASH_CMDS[carapace]}" _carapace bash
fi

if [[ -n ${HOMEBREW_PREFIX-} && -r "$HOMEBREW_PREFIX/etc/bash_completion.d/git-completion.bash" ]]; then
  declare -F __git_complete >/dev/null || source "$HOMEBREW_PREFIX/etc/bash_completion.d/git-completion.bash"
elif [[ -r /usr/share/git/completion/git-completion.bash ]]; then
  declare -F __git_complete >/dev/null || source /usr/share/git/completion/git-completion.bash
fi
if declare -F __git_complete >/dev/null; then
  __git_complete g __git_main
fi

if [[ -n ${HOMEBREW_PREFIX-} ]]; then
  if [[ -r "$HOMEBREW_PREFIX/etc/bash_completion.d/bun" ]]; then
    declare -F _bun_completions >/dev/null || source "$HOMEBREW_PREFIX/etc/bash_completion.d/bun"
    if declare -F _bun_completions >/dev/null; then
      _complete_bun() {
        # Bun 1.4.4 leaves this regex unset, which Bash on macOS rejects.
        local re_comp_word_script='(^$)(.)'
        if [[ ${COMP_LINE-} == *:* ]] && declare -F _comp_get_words >/dev/null; then
          local bun_word bun_index
          local -a bun_words
          _comp_get_words -n : -c bun_word -i bun_index -w bun_words
          local COMP_WORDS=("${bun_words[@]}") COMP_CWORD="$bun_index"
          _bun_completions "$@"
          _comp_ltrim_colon_completions "$bun_word"
          return
        fi
        _bun_completions "$@"
      }
      complete -F _complete_bun bun
    fi
  fi
fi

if [[ -r "$HOME/.orbstack/shell/init.bash" ]]; then
  source "$HOME/.orbstack/shell/init.bash"
fi

if [[ ${BASH_USE_BLE:-1} != 0 && -t 0 && -t 1 && -t 2 && -r "$HOME/.local/share/blesh/ble.sh" ]]; then
  source "$HOME/.local/share/blesh/ble.sh" --attach=none
fi

alias which='type -a'
alias ll='eza -l --icons --no-user'
alias ls='eza -la --no-permissions --icons --no-user'
alias lss='eza -la -s modified --no-permissions --icons --no-user'
alias tree='eza --tree -l --no-permissions --icons --no-user'
alias cdh='cd "$HOME"'
alias ..='cd ..'
alias ...='cd ../..'
alias g='git'
alias gs='git status -sb'
alias lg='lazygit'
alias ld='lazydocker'
alias reload='exec "$BASH" -l'
alias list-npm-globals='npm list -g --depth=0'
gcob() {
  local branch
  branch="$(git branch --format='%(refname:short)' | fzf)" || return
  [[ -n "$branch" ]] && git checkout "$branch"
}
mkcd() { mkdir -p "$1" && cd "$1"; }
rgf() {
  local selection file line
  selection="$(
    rg --color=always --line-number --no-heading --smart-case "${*:-}" |
      fzf --ansi --delimiter : \
        --preview 'bat --style=numbers --color=always --highlight-line {2} -- {1}' \
        --preview-window 'up,60%,border-bottom,+{2}+3/3,~3'
  )" || return
  IFS=: read -r file line _ <<<"$selection"
  [[ -n "$file" ]] && "${EDITOR:-nvim}" "+${line:-1}" "$file"
}

export FZF_DEFAULT_COMMAND="rg --files --hidden --glob '!.git'"
if hash fd 2>/dev/null; then
  export FZF_CTRL_T_COMMAND="fd --type f --hidden --exclude .git"
  export FZF_ALT_C_COMMAND="fd --type d --hidden --exclude .git"
fi
export FZF_DEFAULT_OPTS="--height=40% --layout=reverse --border --margin=1 --padding=1 \
  --color=bg:-1,bg+:#282727,fg:#c5c9c5,fg+:#c5c9c5,hl:#8ba4b0,hl+:#8ba4b0 \
  --color=info:#c4b28a,prompt:#8992a7,pointer:#c4746e,marker:#87a987,spinner:#a292a3,header:#737c73,border:#737c73"
export FZF_CTRL_T_OPTS="--preview 'bat -n --color=always -- {}'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --level=2 --color=always -- {}'"
if hash pbcopy 2>/dev/null; then
  export FZF_CTRL_R_OPTS="--bind 'ctrl-y:execute-silent(echo -n {2..} | pbcopy)+abort'"
fi
# zoxide replaces its own fzf defaults when this variable is set.
export _ZO_FZF_OPTS="$FZF_DEFAULT_OPTS --exact --no-sort --bind=ctrl-z:ignore,btab:up,tab:down \
  --cycle --keep-right --info=inline --tabstop=1 --exit-0 \
  --preview 'eza --tree --level=2 --color=always -- {2..}'"

if [[ ${BLE_VERSION-} ]]; then
  if hash fzf 2>/dev/null; then
    [[ -n ${HOMEBREW_PREFIX-} && -d "$HOMEBREW_PREFIX/opt/fzf" ]] && _ble_contrib_fzf_base="$HOMEBREW_PREFIX/opt/fzf"
    ble-import integration/fzf-completion
    ble-import integration/fzf-key-bindings
  fi
else
  # Re-read the file because concurrent writers can advance history -n's offset.
  PROMPT_COMMAND="${PROMPT_COMMAND:+${PROMPT_COMMAND};}if history -a && [[ -r \"\$HISTFILE\" ]]; then history -c; history -r; fi"
  bind '"\e\e": "\C-asudo \C-e"'
  if hash fzf 2>/dev/null; then
    _bash_source_cached fzf "${BASH_CMDS[fzf]}" "${BASH_CMDS[fzf]}" --bash
  fi
fi

if [[ -r "$HOME/.local/share/fzf-git/fzf-git.sh" ]]; then
  source "$HOME/.local/share/fzf-git/fzf-git.sh"
fi

if hash atuin 2>/dev/null; then
  _bash_source_cached atuin "${BASH_CMDS[atuin]}" "${BASH_CMDS[atuin]}" init bash --disable-up-arrow
fi

if hash zoxide 2>/dev/null; then
  _bash_source_cached zoxide "${BASH_CMDS[zoxide]}" "${BASH_CMDS[zoxide]}" init --cmd cd bash
fi
if hash direnv 2>/dev/null; then
  _bash_source_cached direnv "${BASH_CMDS[direnv]}" "${BASH_CMDS[direnv]}" hook bash
fi
if hash starship 2>/dev/null; then
  _bash_source_cached starship "${BASH_CMDS[starship]}" "${BASH_CMDS[starship]}" init bash --print-full-init
fi

unset -f _bash_source_cached

if [[ ${BLE_VERSION-} ]]; then
  ble-attach
fi
