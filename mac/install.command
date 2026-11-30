#!/bin/bash
# Double click in Finder: runs the installer in a Terminal window.
cd "$(dirname "$0")" && ./install.sh "$@"
echo; read -n 1 -s -r -p "Fertig - Taste drücken zum Schließen."
