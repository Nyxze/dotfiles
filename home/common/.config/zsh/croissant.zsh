# Croissant shell: history, completion and the guarded integrations.
#
# Sourced at the end of ~/.zshrc, after oh-my-zsh and the prompt, so what is
# set here wins. Every tool is behind a `command -v` check: a machine without
# eza or zoxide gets the plain shell, not an error on each new terminal.
# The palette is the one in .config/theme/DESIGN.md.

# --- history ----------------------------------------------------------------
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
HISTSIZE=100000
SAVEHIST=100000
setopt extended_history hist_ignore_dups hist_ignore_space hist_expire_dups_first \
    hist_verify share_history hist_reduce_blanks

# --- navigation and options -------------------------------------------------
setopt auto_cd auto_pushd pushd_ignore_dups pushd_silent interactive_comments \
    complete_in_word no_beep

# --- completion -------------------------------------------------------------
# compinit is oh-my-zsh's job; these only shape what it offers.
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{#8A99A6}▎ %d%f'
zstyle ':completion:*:warnings' format '%F{#FF6B45}no match%f'
zstyle ':completion:*' use-cache yes
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/zcompcache"

# --- colours ----------------------------------------------------------------
# Directories take the accent (the folder icon is yellow everywhere else),
# executables the success green, symlinks the informational blue.
export LS_COLORS='di=1;38;2;255;212;0:ln=38;2;75;155;255:ex=38;2;139;211;46:or=38;2;255;107;69:mi=38;2;255;107;69:so=38;2;192;131;237:pi=38;2;192;131;237:bd=38;2;255;225;77:cd=38;2;255;225;77:su=38;2;11;17;24;48;2;255;107;69:sg=38;2;11;17;24;48;2;255;107;69:tw=1;38;2;255;212;0:ow=1;38;2;255;212;0'
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

export EZA_COLORS='di=1;38;2;255;212;0:ex=38;2;139;211;46:ln=38;2;75;155;255:or=38;2;255;107;69:so=38;2;192;131;237:pi=38;2;192;131;237:ur=38;2;255;225;77:uw=38;2;255;107;69:ux=38;2;139;211;46:ue=38;2;139;211;46:gr=38;2;170;183;194:gw=38;2;255;107;69:gx=38;2;139;211;46:tr=38;2;170;183;194:tw=38;2;255;107;69:tx=38;2;139;211;46:sn=38;2;232;237;241:sb=38;2;138;153;166:uu=38;2;170;183;194:gu=38;2;170;183;194:un=38;2;138;153;166:gn=38;2;138;153;166:da=38;2;138;153;166:hd=4;38;2;138;153;166:xx=38;2;58;74;89:lc=38;2;58;74;89:ga=38;2;139;211;46:gm=38;2;255;212;0:gd=38;2;255;107;69:gv=38;2;75;155;255:gt=38;2;75;155;255:gi=38;2;138;153;166:gc=38;2;255;107;69'

# --- eza --------------------------------------------------------------------
if (( $+commands[eza] )); then
    alias ls='eza --icons=auto --group-directories-first'
    alias ll='eza -l --icons=auto --git --group-directories-first --time-style=relative'
    alias la='eza -la --icons=auto --git --group-directories-first --time-style=relative'
    alias lt='eza --tree --level=2 --icons=auto --group-directories-first'
else
    alias ls='ls --color=auto --group-directories-first'
    alias ll='ls -lh'
    alias la='ls -lAh'
fi

# --- bat --------------------------------------------------------------------
# Debian and Ubuntu install the binaries as batcat and fdfind.
(( $+commands[bat] )) || { (( $+commands[batcat] )) && alias bat=batcat }
(( $+commands[fd] )) || { (( $+commands[fdfind] )) && alias fd=fdfind }
if (( $+commands[bat] || $+commands[batcat] )); then
    # base16 maps onto the terminal's own ANSI slots, which are the palette.
    export BAT_THEME=base16
    export BAT_STYLE=numbers,changes
    export MANPAGER="sh -c 'col -bx | ${commands[bat]:-batcat} -l man -p'"
fi

# --- fzf --------------------------------------------------------------------
if (( $+commands[fzf] )); then
    # Colours only in the default options: tmux's pickers and the menus run
    # their own layouts and must keep them. Height and layout belong to the
    # shell widgets below.
    export FZF_DEFAULT_OPTS="--color=bg:#0B1118,bg+:#1B2733,fg:#AAB7C2,fg+:#E8EDF1,hl:#FFD400,hl+:#FFD400,info:#8A99A6,prompt:#FFD400,pointer:#FFD400,marker:#8BD32E,spinner:#FFD400,header:#8A99A6,border:#3A4A59,gutter:#0B1118,query:#E8EDF1 --prompt='❯ ' --pointer='▎' --marker='▎'"
    local _fzf_shell="--height=40% --layout=reverse --border=top"
    export FZF_CTRL_R_OPTS="$_fzf_shell"
    export FZF_ALT_C_OPTS="$_fzf_shell"
    export FZF_CTRL_T_OPTS="$_fzf_shell"
    local _fd=${commands[fd]:-${commands[fdfind]:-}}
    if [[ -n $_fd ]]; then
        export FZF_DEFAULT_COMMAND="$_fd --type f --hidden --follow --exclude .git"
        export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
        export FZF_ALT_C_COMMAND="$_fd --type d --hidden --follow --exclude .git"
    fi
    if (( $+commands[bat] || $+commands[batcat] )); then
        FZF_CTRL_T_OPTS+=" --preview '${commands[bat]:-batcat} --color=always --style=numbers --line-range=:200 {}'"
    fi

    # Ctrl-R, Ctrl-T and Alt-C come from the key bindings. ~/.zsh_profile loads
    # them with `fzf --zsh` (fzf 0.48+); older packages, such as Mint's, ship
    # the same file under /usr/share/doc instead.
    if (( ! $+widgets[fzf-history-widget] )); then
        source <(fzf --zsh 2>/dev/null) 2>/dev/null
        if (( ! $+widgets[fzf-history-widget] )); then
            for _f in /usr/share/doc/fzf/examples/key-bindings.zsh /usr/share/fzf/key-bindings.zsh; do
                [[ -r $_f ]] && { source $_f; break }
            done
            unset _f
        fi
    fi
fi

# --- zoxide -----------------------------------------------------------------
# `z dir` jumps to the best match, `zi` picks one interactively.
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"

# --- once per terminal ------------------------------------------------------
# Never on every shell: only when CROISSANT_FASTFETCH is set (for example in
# the terminal's environment) and only for the first shell of that terminal.
if [[ -o interactive && -t 1 && -n ${CROISSANT_FASTFETCH:-} && -z ${CROISSANT_ABOUT_SHOWN:-} ]]; then
    export CROISSANT_ABOUT_SHOWN=1
    (( $+commands[croissant-about] )) && croissant-about
fi
