#!/bin/bash
# Pond Night Terminal for macOS - removes the background task, the line in Ghostty's config,
# the line in ~/.zshrc and the Claude Code entries. The folder itself and the programs stay.
#
#   ./uninstall.sh [--dir ~/pond]
DIR="$HOME/terminal-animals"
[ "${1:-}" = "--dir" ] && DIR="${2:?--dir needs a folder}"
if [ ! -x "$DIR/animals" ]; then echo "Nothing installed in $DIR."; exit 1; fi
"$DIR/animals" claude-settings remove
"$DIR/animals" uninstall
echo "You can now delete $DIR. The programs stay; remove them with:"
echo "  brew uninstall starship zoxide fzf eza bat zsh-autosuggestions zsh-syntax-highlighting; brew uninstall --cask ghostty"
