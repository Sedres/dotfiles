#!/usr/bin/env bash
# Recolorea los iconos de la barra lateral de Thunar (Papirus) para que todos
# usen ColorScheme-Text (un solo tono, el del texto del tema GTK).
# Uso: ~/.config/sistema/recolor-thunar-icons.sh
set -euo pipefail
python3 "$(dirname "$0")/recolor-thunar-icons.py"
