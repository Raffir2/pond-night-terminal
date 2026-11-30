#!/bin/bash
# Pond Night Terminal for macOS - installer
#
# Sets up: ASCII animals in the background of Ghostty, the "Pond Night" colours, a Starship
# prompt with your Claude usage, comfort tools and the Claude Code status line.
# No admin rights, only for the current user. Details: README.md
#
#   install.command                 double click, everything with questions
#   ./install.sh --yes              without questions
#   ./install.sh --no-tools         install no programs (Ghostty, starship, zoxide ...)
#   ./install.sh --no-claude        leave out the Claude Code status line + notifications
#   ./install.sh --no-notify        leave out only the notifications
#   ./install.sh --no-look          do not touch Ghostty's colours / padding / cursor
#   ./install.sh --keep-shell       do not make Ghostty start zsh (only matters if your login shell is another one)
#   ./install.sh --dir ~/pond       another target folder (default: ~/terminal-animals)
set -u

DIR="$HOME/terminal-animals"
NO_TOOLS=0; NO_CLAUDE=0; NO_NOTIFY=0; NO_LOOK=0; KEEP_SHELL=0; YES=0; UPDATE=0
while [ $# -gt 0 ]; do
    case "$1" in
        --dir) DIR="${2:?--dir needs a folder}"; shift ;;
        --no-tools) NO_TOOLS=1 ;;
        --no-claude) NO_CLAUDE=1 ;;
        --no-notify) NO_NOTIFY=1 ;;
        --no-look) NO_LOOK=1 ;;
        --keep-shell) KEEP_SHELL=1 ;;
        --yes|-y) YES=1 ;;
        --update) UPDATE=1; YES=1; NO_TOOLS=1 ;;   # from `animals update`: only renew the files, with the choices of the first install
        -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unbekannte Option: $1 (siehe --help)"; exit 2 ;;
    esac
    shift
done
SRC="$(cd "$(dirname "$0")" && pwd)/files"

step() { printf '\n\033[36m== %s\033[0m\n' "$1"; }
info() { printf '   %s\n' "$1"; }
warn() { printf '   \033[33m! %s\033[0m\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
ask() {
    [ "$YES" = 1 ] && return 0
    printf '   %s [J/n] ' "$1"
    read -r answer
    case "$answer" in ""|j*|J*|y*|Y*) return 0 ;; *) return 1 ;; esac
}
# Homebrew builds no ready-made packages for Intel Macs any more: there it would compile each
# tool (and what it depends on) from source, which can take hours. So the tools come from
# Homebrew only on Apple Silicon; on Intel just starship is fetched, from its own installer.
INTEL=0; [ "$(uname -m)" = arm64 ] || INTEL=1

printf '\033[33mPond Night Terminal (macOS)\033[0m\n'
[ "$(uname -s)" = Darwin ] || { echo "Dieser Installer ist für macOS. Unter Windows: install.cmd einen Ordner höher."; exit 1; }
[ -f "$SRC/animals-core.glsl" ] || { echo "Ordner 'files' fehlt neben install.sh - bitte das ZIP zuerst komplett entpacken."; exit 1; }

# -- 1. build tools ----------------------------------------------------------------------
step "Swift-Compiler (baut das Programm 'animals' auf deinem Mac)"
if ! xcode-select -p >/dev/null 2>&1 || ! have swiftc; then
    warn "Apples Befehlszeilenwerkzeuge fehlen."
    info "Installieren mit:   xcode-select --install"
    info "(es öffnet sich ein Fenster; dauert ein paar Minuten). Danach diesen Installer erneut starten."
    exit 1
fi
info "$(swiftc --version 2>&1 | head -1)"

# -- 2. programs ---------------------------------------------------------------------------
if [ "$NO_TOOLS" = 0 ]; then
    step "Programme (über Homebrew, ohne Adminrechte)"
    for prefix in /opt/homebrew /usr/local; do [ -x "$prefix/bin/brew" ] && ! have brew && eval "$("$prefix/bin/brew" shellenv)"; done
    if ! have brew; then
        warn "Der Paketmanager Homebrew fehlt. Von https://brew.sh installieren und diesen Installer erneut starten,"
        warn "oder selbst installieren: Ghostty (https://ghostty.org), optional zoxide / fzf / eza / bat."
    else
        if [ ! -d /Applications/Ghostty.app ] && ! have ghostty; then
            if ask "Ghostty (das Terminal, in dem die Tiere leben) fehlt. Jetzt installieren?"; then
                brew install --cask ghostty 2>&1 | tail -1 | sed 's/^/   /'
            fi
        else info "Ghostty: schon da"
        fi
        tools="starship zoxide fzf eza bat"
        if [ "$INTEL" = 0 ]; then
            for tool in $tools; do
                have "$tool" && continue
                info "installiere $tool ..."
                brew install "$tool" >/dev/null 2>&1 || warn "$tool ließ sich nicht installieren (brew install $tool)"
            done
        fi
        # zsh add-ons (plain scripts, the same package for every Mac)
        for addon in zsh-autosuggestions zsh-syntax-highlighting; do
            [ -d "$(brew --prefix)/share/$addon" ] || brew install "$addon" >/dev/null 2>&1 || warn "$addon ließ sich nicht installieren"
        done
    fi
    # starship is the one tool the prompt needs: without Homebrew's package, its own installer
    if ! have starship && [ ! -x "$HOME/.local/bin/starship" ]; then
        if ask "starship (der Prompt) fehlt. Von starship.rs holen (nach ~/.local/bin)?"; then
            mkdir -p "$HOME/.local/bin"
            curl -fsSL https://starship.rs/install.sh | sh -s -- --yes --bin-dir "$HOME/.local/bin" >/dev/null 2>&1 \
                && info "starship liegt in ~/.local/bin" || warn "starship ließ sich nicht installieren: siehe https://starship.rs"
        fi
    fi
    missing=""
    for tool in zoxide fzf eza bat; do have "$tool" || missing="$missing $tool"; done
    if [ -z "$missing" ]; then info "starship, zoxide, fzf, eza, bat: vorhanden"
    elif [ "$INTEL" = 1 ]; then
        warn "Optionale Tools fehlen:$missing"
        info "Für Intel-Macs liefert Homebrew keine fertigen Pakete mehr; 'brew install$missing' baut sie"
        info "aus dem Quelltext (kann lange dauern). Das Setup läuft auch ohne sie."
    else warn "Optionale Tools fehlen:$missing  (brew install$missing)"
    fi
fi

# -- 3. files ------------------------------------------------------------------------------
step "Dateien nach $DIR"
mkdir -p "$DIR" || exit 1
cp -R "$SRC/" "$DIR/" || exit 1
xattr -dr com.apple.quarantine "$DIR" 2>/dev/null   # files from a downloaded ZIP count as "from the internet"
if [ "$UPDATE" = 0 ]; then
    bool() { [ "$1" = 1 ] && echo true || echo false; }
    printf '{ "noLook": %s, "noClaude": %s, "noNotify": %s, "keepShell": %s }\n' \
        "$(bool $NO_LOOK)" "$(bool $NO_CLAUDE)" "$(bool $NO_NOTIFY)" "$(bool $KEEP_SHELL)" > "$DIR/install.json"
else
    grep -q '"noClaude": true' "$DIR/install.json" 2>/dev/null && NO_CLAUDE=1
    grep -q '"noNotify": true' "$DIR/install.json" 2>/dev/null && NO_NOTIFY=1
fi
info "kopiert (Version $(cat "$DIR/VERSION"))"

# -- 4. build ------------------------------------------------------------------------------
step "Baue 'animals' (etwa eine halbe Minute)"
# built next to the old one and swapped in, so a running `animals update` is not cut off
if swiftc -O -swift-version 5 -o "$DIR/animals.new" "$DIR"/src/*.swift 2>"$DIR/build.log"; then
    mv -f "$DIR/animals.new" "$DIR/animals"
    info "gebaut"
else
    warn "Der Bau ist fehlgeschlagen. Die Meldungen des Compilers stehen in $DIR/build.log"
    exit 1
fi

# -- 5. animals, background task, shell line -------------------------------------------------
step "ASCII-Tiere + Prompt"
"$DIR/animals" install | sed 's/^/   /'
[ "${PIPESTATUS[0]}" = 0 ] || warn "animals install meldet einen Fehler (siehe $DIR/animals.log)."

# -- 6. Claude Code --------------------------------------------------------------------------
if [ "$NO_CLAUDE" = 0 ]; then
    step "Claude Code (Statuszeile mit Verbrauch, Benachrichtigungen)"
    if [ ! -d "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" ] && ! have claude; then
        info "Claude Code nicht gefunden - übersprungen. Später nachholen mit:  animals claude-settings install"
    else
        notify_flag=""; [ "$NO_NOTIFY" = 1 ] && notify_flag="--no-notify"
        "$DIR/animals" claude-settings install $notify_flag | sed 's/^/   /'
        [ "${PIPESTATUS[0]}" = 0 ] || warn "Claude-Einstellungen wurden nicht geändert (siehe Meldung oben)."
    fi
fi

# -- done ----------------------------------------------------------------------------------
step "Fertig"
if [ "$UPDATE" = 1 ]; then info "Aktualisiert. Neue Tabs benutzen die neue Version; Claude Code beim nächsten Start."; exit 0; fi
info "Ghostty öffnen (läuft es schon: mit Cmd+Q komplett beenden und neu öffnen)."
info "Befehle:  animals            Status + Hilfe"
info "          animals off / on   Tiere aus / an"
info "          animals config     alle Einstellungen (ändern: animals set <name> <wert>)"
info "          animals doctor     prüft, ob alles richtig eingerichtet ist"
info "Tipp:     animals set motion eco   - die Tiere bewegen sich dann nur, wenn das Terminal ohnehin"
info "          neu zeichnet; das kostet praktisch keine Grafikleistung mehr (Standard: smooth)."
info "          z <ordner>, Ctrl+R, Ctrl+T, ll   (siehe README)"
[ "$NO_CLAUDE" = 1 ] || info "Claude Code neu starten, damit Statuszeile und Benachrichtigungen aktiv werden."
info "Entfernen: uninstall.command"
