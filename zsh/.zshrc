# homebrew
for b in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  [ -x "$b" ] && eval "$($b shellenv)" && break
done

export EDITOR=nvim VISUAL=nvim

# options
setopt auto_cd correct interactive_comments

# bindings
bindkey -e
bindkey '^F' autosuggest-accept
bindkey '^p' history-search-backward
bindkey '^n' history-search-forward
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^[w' kill-region
autoload -Uz edit-command-line; zle -N edit-command-line
bindkey '^X^E' edit-command-line

# aliases
alias which='type -a'
alias ll='eza -l --icons --no-user'
alias ls='eza -la --no-permissions --icons --no-user'
alias lss='eza -la -s modified --no-permissions --icons --no-user'
alias tree='eza --tree -l --no-permissions --icons --no-user'
alias cat='bat --paging=never'
alias cdh='cd $HOME'
alias ..='cd ..'
alias ...='cd ../..'
alias g='git'
alias gs='git status -sb'
alias lg='lazygit'
alias ld='lazydocker'
alias reload='exec zsh'
alias list-npm-globals='npm list -g --depth=0' # List out all globally installed npm packages
alias gcob='git branch | fzf | xargs git checkout' # checkout branch using fzf
mkcd() { mkdir -p "$1" && cd "$1"; }

# Load completions
autoload -Uz compinit && compinit

# Set the directory we want to store zinit and plugins
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"

# Download Zinit, if it's not there yet
if [ ! -d "$ZINIT_HOME" ]; then
   mkdir -p "$(dirname $ZINIT_HOME)"
   git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi

# Source/Load zinit
source "${ZINIT_HOME}/zinit.zsh"

# Add in zsh plugins
zinit light zsh-users/zsh-syntax-highlighting
zinit light zsh-users/zsh-completions
zinit light zsh-users/zsh-autosuggestions
zinit light Aloxaf/fzf-tab
zinit light hlissner/zsh-autopair

# Add in snippets
zinit snippet OMZP::git
zinit snippet OMZP::git-extras
zinit snippet OMZP::sudo
zinit snippet OMZP::command-not-found

zinit cdreplay -q

# History
HISTSIZE=50000
HISTFILE=~/.zsh_history
SAVEHIST=$HISTSIZE
HISTDUP=erase
setopt appendhistory
setopt sharehistory
setopt extended_history
setopt hist_ignore_space
setopt hist_ignore_all_dups
setopt hist_save_no_dups
setopt hist_ignore_dups
setopt hist_find_no_dups

# Completion styling
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza --tree --level=2 --color=always $realpath'
zstyle ':fzf-tab:complete:__zoxide_z:*' fzf-preview 'eza --tree --level=2 --color=always $realpath'

# FZF
export FZF_DEFAULT_COMMAND="rg --files --hidden --glob '!.git'"
export FZF_DEFAULT_OPTS="--height=40% --layout=reverse --border --margin=1 --padding=1 \
  --color=bg:-1,bg+:#282727,fg:#c5c9c5,fg+:#c5c9c5,hl:#8ba4b0,hl+:#8ba4b0 \
  --color=info:#c4b28a,prompt:#8992a7,pointer:#c4746e,marker:#87a987,spinner:#a292a3,header:#737c73,border:#737c73"
export FZF_CTRL_T_OPTS="--preview 'bat -n --color=always {}'"
export FZF_ALT_C_OPTS="--preview 'eza --tree --level=2 --color=always {}'"

# pnpm
export PNPM_HOME="$HOME/.local/share/pnpm"
case ":$PATH:" in
  *":$PNPM_HOME:"*) ;;
  *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

# Shell integrations
eval "$(fzf --zsh)"
eval "$(zoxide init --cmd cd zsh)"
eval "$(direnv hook zsh)"
eval "$(starship init zsh)"
export PATH="$HOME/.volta/bin:$PATH"

# Added by Antigravity IDE
export PATH="/Users/thomas64mafut/.antigravity-ide/antigravity-ide/bin:$PATH"

# Added by Antigravity CLI installer
export PATH="/Users/thomas64mafut/.local/bin:$PATH"
