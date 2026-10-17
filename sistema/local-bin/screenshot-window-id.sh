#!/bin/sh
# Captura de la VENTANA ELEGIDA CON CLIC — modo "Ventana" del menú (Mod+Shift+S).
# La shell ya determina qué ventana está bajo el cursor (geometría de niri +
# mousemove del overlay, con destaque en vivo) y pasa su id + título.
#   1. `focus-window --id`  -> anillo de foco en la ventana elegida.
#   2. `screenshot-window --id --path` -> captura ESA ventana a
#      ~/Pictures/Screenshots (nombre propio).
#   3. wl-copy + banner del island con preview (sin duplicados: la shell filtra
#      la confirmación propia de niri).
# Uso: screenshot-window-id.sh <id> [título]

id="$1"
title="$2"
[ -n "$id" ] || exit 1

dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

# Indicador: el anillo de foco de niri rodea la ventana elegida.
niri msg action focus-window --id "$id" >/dev/null 2>&1

# Pausa para que se aprecie el anillo antes de capturar.
sleep 0.6

niri msg action screenshot-window --id "$id" --path "$f" >/dev/null 2>&1 || exit 1

# niri escribe el PNG de forma asíncrona: esperamos a que exista (máx. 2 s).
i=0
while [ ! -s "$f" ] && [ "$i" -lt 20 ]; do
  sleep 0.1
  i=$((i + 1))
done
[ -s "$f" ] || exit 1

# Portapapeles (imagen) + banner con preview del PNG capturado.
wl-copy -t image/png < "$f" 2>/dev/null

if [ -n "$title" ]; then
  msg="$(basename "$f") · «$title» · copiada al portapapeles"
else
  msg="$(basename "$f") · copiada al portapapeles"
fi
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura de ventana" \
  "$msg" 0 0 3500 >/dev/null 2>&1 || true