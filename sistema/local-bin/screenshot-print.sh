#!/bin/sh
# Captura de PANTALLA COMPLETA (todos los monitores) — tecla Print.
# Guarda el PNG en ~/Pictures/Screenshots y lo copia al portapapeles, con el
# MISMO patrón que screenshot-region.sh. El confirmación es el banner del
# island (la shell ES org.freedesktop.Notifications) con preview del PNG.

dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

if ! grim "$f"; then
  exit 1
fi

# Portapapeles (imagen), solo si el guardado fue bien.
wl-copy -t image/png < "$f" 2>/dev/null

# Cambiamos la confirmación por el banner de la shell (mismo idioma y preview).
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura de pantalla" \
  "$(basename "$f") · copiada al portapapeles" 0 0 3500 >/dev/null 2>&1 || true