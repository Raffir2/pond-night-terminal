#!/bin/bash
# Double click in Finder: runs the uninstaller in a Terminal window.
cd "$(dirname "$0")" && ./uninstall.sh "$@"
echo; read -n 1 -s -r -p "Fertig - Taste drücken zum Schließen."
