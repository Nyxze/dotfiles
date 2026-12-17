# Croissant prompt.
#
# Two lines, because the command should always start at the same column: a
# path pushed into the prompt moves where you type, and the eye has to find it
# again on every command.
#
#   ▎ ~/work/repo  main *  ⇡2
#   ❯                                                        12s  1
#
# The palette by hand rather than through the ANSI slots: a prompt is interface
# and the ANSI colours are for whatever a program prints. Colours here are the
# roles from .config/theme/croissant.conf.
#
# Self-contained: nothing here calls oh-my-zsh, so the prompt survives a
# machine that has none. Git state is one `git status` per prompt, tracked
# files only, so a large work tree does not make every Return wait on
# untracked-file scanning.

zmodload zsh/datetime 2>/dev/null
autoload -Uz add-zsh-hook
setopt prompt_subst transient_rprompt

typeset -g _cr_accent="%F{#FFD400}"
typeset -g _cr_danger="%F{#FF6B45}"
typeset -g _cr_info="%F{#4B9BFF}"
typeset -g _cr_secondary="%F{#AAB7C2}"
typeset -g _cr_muted="%F{#8A99A6}"
typeset -g _cr_off="%f"

# Commands slower than this leave their duration at the right edge.
typeset -g CROISSANT_SLOW_SECONDS=${CROISSANT_SLOW_SECONDS:-5}
typeset -g _croissant_git="" _croissant_slow="" _croissant_t0=""

# The accent tick that marks a heading everywhere else on this desktop.
# Local shells stay minimal; SSH shells include user@host, in the informational
# blue, so the remote context is never in doubt without making the normal
# prompt noisier.
typeset -g _cr_remote=""
if [[ -n "${SSH_CONNECTION:-}" ]]; then
    _cr_remote="${_cr_info}%n@%m${_cr_off} "
fi

_croissant_preexec() {
    _croissant_t0=$EPOCHREALTIME
}

_croissant_duration() {
    local s=$1
    if (( s >= 3600 )); then
        printf '%dh %02dm' $(( s / 3600 )) $(( s % 3600 / 60 ))
    elif (( s >= 60 )); then
        printf '%dm %02ds' $(( s / 60 )) $(( s % 60 ))
    else
        printf '%ds' $s
    fi
}

_croissant_gitinfo() {
    _croissant_git=""
    (( $+commands[git] )) || return
    local out branch ab dirty="" line
    out=$(GIT_OPTIONAL_LOCKS=0 git status --porcelain=v2 --branch --untracked-files=no 2>/dev/null) || return
    local ahead=0 behind=0
    for line in ${(f)out}; do
        case $line in
            "# branch.head "*) branch=${line#\# branch.head } ;;
            "# branch.oid "*) [[ -z $branch ]] && branch=${line#\# branch.oid } ;;
            "# branch.ab "*) ab=${line#\# branch.ab }
                ahead=${${ab%% *}#+}; behind=${${ab##* }#-} ;;
            [12u]" "*) dirty=1 ;;
        esac
    done
    [[ -z $branch ]] && return
    # A detached HEAD reports "(detached)"; the short hash says more.
    if [[ $branch == "(detached)" ]]; then
        branch=$(GIT_OPTIONAL_LOCKS=0 git rev-parse --short HEAD 2>/dev/null)
    fi
    _croissant_git=" ${_cr_muted}󰘬 ${branch//\%/%%}${_cr_off}"
    # Dirty is worth the accent; clean has nothing to say.
    [[ -n $dirty ]] && _croissant_git+=" ${_cr_accent}*${_cr_off}"
    (( ahead > 0 )) && _croissant_git+=" ${_cr_info}⇡${ahead}${_cr_off}"
    (( behind > 0 )) && _croissant_git+=" ${_cr_danger}⇣${behind}${_cr_off}"
}

_croissant_precmd() {
    _croissant_gitinfo
    _croissant_slow=""
    if [[ -n $_croissant_t0 ]]; then
        local elapsed=$(( EPOCHREALTIME - _croissant_t0 ))
        (( elapsed >= CROISSANT_SLOW_SECONDS )) &&
            _croissant_slow="${_cr_muted}$(_croissant_duration ${elapsed%.*})${_cr_off} "
        _croissant_t0=""
    fi
}

add-zsh-hook preexec _croissant_preexec
add-zsh-hook precmd _croissant_precmd

PROMPT="${_cr_accent}▎${_cr_off} ${_cr_remote}${_cr_secondary}%2~${_cr_off}"'${_croissant_git}'"
%(?.${_cr_accent}.${_cr_danger})%(!.#.❯)${_cr_off} "

# Duration, then a failing command's code, at the right edge where every other
# surface here puts a reading.
RPROMPT='${_croissant_slow}'"%(?..${_cr_danger}%?${_cr_off})"
