#!/bin/sh
# Captura de la VENTANA ENFOCADA — tecla Alt+Print (sin pick interactivo).
#   1. `niri msg focused-window`   -> id y título de la ventana con foco.
#   2. `screenshot-window --id --path` -> la captura de ESA ventana, con el
#      nombre propio de ~/Pictures/Screenshots (patrón de la región).
#   3. wl-copy + banner del island con preview (igual que el modo ventana).
# niri manda también su propia confirmación; la shell la filtra para que este
# banner sea la única notificación.

dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

# id y título de la ventana enfocada (aquí puede faltar el foco global, p. ej.
# justo al desbloquear, así que si no hay ventana no hacemos nada).
parsed=$(niri msg --json focused-window 2>/dev/null | python3 -c 'import json,sys
try: d = json.load(sys.stdin)
except Exception: d = {}
print(d.get("id","") or "")
print(d.get("title","") or "")')
id=$(printf '%s\n' "$parsed" | sed -n '1p')
title=$(printf '%s\n' "$parsed" | sed -n '2p')
[ -n "$id" ] || exit 1

niri msg action screenshot-window --id "$id" --path "$f" >/dev/null 2>&1 || exit 1

# niri escribe el PNG de forma asíncrona: esperamos a que exista (máx. 2 s).
i=0
while [ ! -s "$f" ] && [ "$i" -lt 20 ]; do
  sleep 0.1
  i=$((i + 1))
done
[ -s "$f" ] || exit 1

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