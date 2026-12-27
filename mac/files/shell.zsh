# Pond Night terminal setup for zsh: `animals` command, prompt, colours, tools.
# Your ~/.zshrc sources this file (the installer adds that one line).
#
#   z <part>   jump to a folder you use (zoxide)      zi   pick one with fzf
#   Ctrl+R     fuzzy search your command history       Ctrl+T  insert file path(s)
#   Esc, c     fuzzy cd into a subfolder (Alt+C on keyboards where Option is free)
#   ll / la / lt   file lists with icons + git status (eza); bat <file> = cat with colours

typeset -g POND_ROOT="${${(%):-%x}:A:h}"
animals() { "$POND_ROOT/animals" "$@" }

# Prompt and tools only in interactive Ghostty windows (its font has the prompt symbols built
# in); skipped inside Claude Code's tool shells. POND_EVERYWHERE=1 switches them on elsewhere.
[[ -o interactive && -z "$CLAUDECODE" ]] || return 0
[[ "$TERM_PROGRAM" == ghostty || -n "$POND_EVERYWHERE" ]] || return 0

zmodload zsh/datetime

# -- prompt ------------------------------------------------------------------------------
# Before every prompt this sets a few environment variables that starship.toml shows:
#   CLAUDE_*      Claude usage: 5h / weekly percent and when they reset
#   P_<ANIMAL>    the prompt arrow, in the colour of the animal swimming in the background
# Data comes from ~/.claude/usage-live.env, which the Claude Code status line (`animals
# statusline`) writes while Claude Code runs, and from shell-state, written by `animals`.
# Both are tiny key=value files read by the shell itself: no program is started, nothing
# here touches the network or your login.

typeset -ga _pond_arrows=(P_BUTTERFLY P_KOI P_JELLY P_DRAGONFLY P_FROG P_CRANE P_CRAB)
typeset -gA _pond_state _pond_live

# key=value lines of a file into the named associative array (missing file: empty array)
_pond_read() {
    local key value
    set -A "$2"
    [[ -r "$1" ]] || return 1
    while IFS='=' read -r key value; do
        [[ -n "$key" ]] && typeset -g "${2}[$key]=$value"
    done < "$1"
}

# when a limit resets, as text in REPLY: "12m", "21:30" or (weekly, more than 20 h away) "Di 08:00"
_pond_reset() {
    REPLY=
    local at=${1:-0} left
    (( left = at - EPOCHSECONDS ))
    (( at > 0 && left > 0 )) || return 0
    if (( $2 && left > 72000 )); then strftime -s REPLY '%a %H:%M' $at; REPLY=${REPLY/./}
    elif (( left < 3600 )); then REPLY="$(( (left + 59) / 60 ))m"
    else strftime -s REPLY '%H:%M' $at
    fi
}

_pond_level() {
    if (( $1 >= ${_pond_state[hot]:-85} )); then REPLY=HOT
    elif (( $1 >= ${_pond_state[warn]:-60} )); then REPLY=WARN
    else REPLY=OK
    fi
}

_pond_usage() {
    unset CLAUDE_ICON CLAUDE_STALE CLAUDE_5H_OK CLAUDE_5H_WARN CLAUDE_5H_HOT CLAUDE_5H_RESET CLAUDE_WK_OK CLAUDE_WK_WARN CLAUDE_WK_HOT CLAUDE_WK_RESET
    (( ${_pond_state[usagePrompt]:-1} )) || return 0          # animals set usage-prompt off
    # the numbers Claude Code last reported (nothing to show before its first run)
    _pond_read "$HOME/.claude/usage-live.env" _pond_live
    # your own extension (local.zsh, see the end of this file) may know fresher numbers
    (( $+functions[pond_local_usage] )) && pond_local_usage
    local five=${_pond_live[five]} week=${_pond_live[week]} five_reset week_reset
    [[ -n "$five$week" ]] || return 0
    # a window whose reset time has passed is empty again
    if [[ -n "$five" ]]; then
        _pond_reset "${_pond_live[fiveReset]}" 0; five_reset=$REPLY
        [[ -z "$five_reset" ]] && (( ${_pond_live[fiveReset]:-0} > 0 )) && five=0
    fi
    if [[ -n "$week" ]]; then
        _pond_reset "${_pond_live[weekReset]}" 1; week_reset=$REPLY
        [[ -z "$week_reset" ]] && (( ${_pond_live[weekReset]:-0} > 0 )) && week=0
    fi
    local icon=$'\U000F06C4' turn=$'\U000F0450' age
    (( age = (EPOCHSECONDS - ${_pond_live[at]:-0}) / 60 ))
    if (( age > 60 )); then
        # too old to trust the colours: show it dimmed, with its age
        local old="$(( age / 60 ))h"
        (( age >= 1440 )) && old="$(( age / 1440 ))d"
        if (( ${_pond_state[german]:-0} )); then old="vor $old"; else old="$old ago"; fi
        export CLAUDE_STALE="$icon 5h ${five}% · wk ${week}% ($old)"
        return 0
    fi
    export CLAUDE_ICON=$icon
    if [[ -n "$five" ]]; then
        _pond_level $five; export "CLAUDE_5H_$REPLY=5h ${five}%"
        [[ -n "$five_reset" ]] && export CLAUDE_5H_RESET="$turn $five_reset"
    fi
    if [[ -n "$week" ]]; then
        _pond_level $week; export "CLAUDE_WK_$REPLY=wk ${week}%"
        [[ -n "$week_reset" ]] && export CLAUDE_WK_RESET="$turn $week_reset"
    fi
}

_pond_precmd() {
    local failed=${STARSHIP_CMD_STATUS:-0}   # set by starship's own hook, which runs first
    _pond_read "$POND_ROOT/shell-state" _pond_state
    _pond_usage
    # prompt layout: the shipped starship.toml, or your variant of it (animals set prompt-git ...)
    if [[ -e "$POND_ROOT/starship.user.toml" ]]; then export STARSHIP_CONFIG="$POND_ROOT/starship.user.toml"
    else export STARSHIP_CONFIG="$POND_ROOT/starship.toml"
    fi
    # prompt arrow in the current animal's colour; red after a failed command
    unset $_pond_arrows P_ERROR
    local arrow=$'\u276F'
    if (( failed )); then export P_ERROR=$arrow; return 0; fi
    export "${_pond_arrows[$(( ${_pond_state[animal]:-1} + 1 ))]:-P_KOI}=$arrow"
}

# starship from its own installer lives in ~/.local/bin (the installer's fallback when Homebrew has no package)
(( $+commands[starship] )) || [[ ! -x "$HOME/.local/bin/starship" ]] || path+=("$HOME/.local/bin")
if (( $+commands[starship] )); then
    export STARSHIP_LOG=error   # no "scan timed out" warnings in the terminal
    # your prompt variant is rebuilt when the shipped starship.toml is newer (after an update or an edit)
    [[ -e "$POND_ROOT/starship.user.toml" && "$POND_ROOT/starship.toml" -nt "$POND_ROOT/starship.user.toml" ]] && animals prompt-refresh
    export STARSHIP_CONFIG="$POND_ROOT/starship.toml"
    eval "$(starship init zsh --print-full-init)"   # the short form would only start starship a second time
    autoload -Uz add-zsh-hook
    add-zsh-hook precmd _pond_precmd   # after starship's hook: it has read the exit status by then
fi

# -- tools -------------------------------------------------------------------------------
# Colours follow the Pond Night scheme.
export FZF_DEFAULT_OPTS="--height=45% --layout=reverse --border=rounded --info=inline-right \
--prompt='❯ ' --pointer='▌' --marker='+' \
--color=bg+:#161A28,fg:#D6D9E6,fg+:#F4F0E6,hl:#EEB640,hl+:#FFD27A,border:#3A3F58 \
--color=prompt:#F4C42C,pointer:#E838B6,marker:#5CC77A,info:#5A607A,spinner:#7DB0FF,header:#7DB0FF,query:#F4F0E6"
typeset -g _pond_skip=".git,node_modules,Library,.cache,__pycache__,.gradle,.m2,target,build,dist,.Trash"
export FZF_CTRL_T_OPTS="--walker=file,dir,follow,hidden --walker-skip=$_pond_skip"
export FZF_ALT_C_OPTS="--walker=dir,follow,hidden --walker-skip=$_pond_skip"
export BAT_THEME=ansi   # uses the terminal palette = Pond Night
export BAT_STYLE=numbers,changes,header-filename,grid

# eza: file lists (plain `ls` stays as it is)
if (( $+commands[eza] )); then
    typeset -ga _pond_eza=(--icons=auto --git --group-directories-first --time-style=relative --no-permissions --no-user --color-scale=size)
    ll() { eza -l $_pond_eza "$@" }
    la() { eza -la $_pond_eza "$@" }
    lt() { eza --tree --level=2 --icons=auto --git-ignore --group-directories-first "$@" }
fi
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
(( $+commands[fzf] )) && source <(fzf --zsh 2>/dev/null)

# grey suggestions from your history as you type (→ accepts) and coloured command lines, if the
# two zsh add-ons are installed (the installer gets them from Homebrew)
for _pond_dir in /opt/homebrew/share /usr/local/share; do
    if [[ -r "$_pond_dir/zsh-autosuggestions/zsh-autosuggestions.zsh" && -z "$ZSH_AUTOSUGGEST_STRATEGY" ]]; then
        typeset -g ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=#5A607A'
        source "$_pond_dir/zsh-autosuggestions/zsh-autosuggestions.zsh"
    fi
    if [[ -r "$_pond_dir/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" && -z "$ZSH_HIGHLIGHT_VERSION" ]]; then
        source "$_pond_dir/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
        ZSH_HIGHLIGHT_STYLES[command]='fg=#7DB0FF'            # morpho blue
        ZSH_HIGHLIGHT_STYLES[builtin]='fg=#7DB0FF'
        ZSH_HIGHLIGHT_STYLES[alias]='fg=#7DB0FF'
        ZSH_HIGHLIGHT_STYLES[function]='fg=#7DB0FF'
        ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=#FF8AD8'   # jellyfish pink
        ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=#FF8AD8'
        ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=#EEB640' # koi gold
        ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=#EEB640'
        ZSH_HIGHLIGHT_STYLES[dollar-double-quoted-argument]='fg=#8FE3EE'   # water
        ZSH_HIGHLIGHT_STYLES[reserved-word]='fg=#E838B6'
        ZSH_HIGHLIGHT_STYLES[comment]='fg=#5A607A'
        ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=#FF6E52'      # koi red
        ZSH_HIGHLIGHT_STYLES[path]='fg=#D6D9E6,underline'
    fi
done
unset _pond_dir

# -- Tab completes `animals <command>` and `animals set <name> <value>` ---------------------
_animals() {
    local -a names=(butterfly koi jellyfish dragonfly frog crane crab)
    local -a settings=(intensity density speed text-halo motion scale rotation rotation-order rotate-minutes gamemode pause-hidden
        pause-battery still-below pause-idle prompt-git prompt-time usage-prompt warn hot statusline notify notify-sound notify-usage language)
    if (( CURRENT == 2 )); then
        compadd on off rotate next config set reset preset snooze doctor update version help $names
    elif (( CURRENT == 3 )); then
        case $words[2] in
            set|reset) compadd $settings ;;
            preset) compadd calm lively faint saver ;;
            snooze) compadd 15 30 60 off ;;
        esac
    elif [[ $words[2] == set ]]; then
        case $words[3] in
            motion) compadd smooth eco still ;;
            scale) compadd auto 1 2 ;;
            rotation-order) compadd sequence random ;;
            prompt-git) compadd full branch off ;;
            notify) compadd all ask off ;;
            language) compadd auto de en ;;
            rotation) compadd all $names ;;
            statusline) compadd account model context 5h week folder ;;
            intensity) compadd 0.3 0.45 0.62 0.8 ;;
            density) compadd 0.4 0.7 1 1.5 ;;
            speed) compadd 0.5 1 1.5 ;;
            text-halo) compadd 0 0.5 0.9 1 ;;
            rotate-minutes) compadd 5 15 30 60 ;;
            pause-idle) compadd 0 5 10 30 ;;
            still-below) compadd 0 10 20 30 50 ;;
            warn) compadd 50 60 70 ;;
            hot) compadd 80 85 90 ;;
            *) compadd on off ;;
        esac
    fi
}
if ! (( $+functions[compdef] )); then
    # the full check of all completion files takes a while: once a day is enough, otherwise use its result
    autoload -Uz compinit
    _pond_dump=(${ZDOTDIR:-$HOME}/.zcompdump(Nmh-24))
    if (( $#_pond_dump )); then compinit -C; else compinit -i && touch "${ZDOTDIR:-$HOME}/.zcompdump"; fi
    unset _pond_dump
fi
compdef _animals animals

# -- your own additions --------------------------------------------------------------------
# A file local.zsh next to this one is loaded here and is never touched by the installer or
# `animals update`: your aliases, functions, colours. If it defines a function
# pond_local_usage, the prompt calls it before showing Claude usage; it may replace the entries
# of the associative array _pond_live (at = Unix seconds, five / week = percent, fiveReset /
# weekReset = Unix seconds) with numbers from another source, e.g. when its own are newer.
[[ -r "$POND_ROOT/local.zsh" ]] && source "$POND_ROOT/local.zsh"
