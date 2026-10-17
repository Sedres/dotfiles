#!/bin/sh
# Captura de región para el modo Rectángulo de la shell (Mod+Shift+S).
# Guarda el PNG en ~/Pictures/Screenshots y lo copia al portapapeles.
# Uso: screenshot-region.sh "X,Y WxH"   (coordenadas lógicas globales, formato grim)

reg="$1"
dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

if ! grim -g "$reg" "$f"; then
  exit 1
fi

# Portapapeles (imagen), solo si el guardado fue bien.
wl-copy -t image/png < "$f" 2>/dev/null

# Confirmación: banner del island — la shell ES el servidor
# org.freedesktop.Notifications de la sesión, así que auto-notificamos.
# El icono es la RUTA del PNG guardado: el banner muestra así una
# previsualización de la captura (como hacía la burbuja nativa de niri).
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura guardada" \
  "$(basename "$f") · copiada al portapapeles" 0 0 3500 >/dev/null 2>&1 || true