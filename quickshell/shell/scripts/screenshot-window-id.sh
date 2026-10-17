#!/bin/sh
# Captura de la VENTANA ELEGIDA CON CLIC — modo "Ventana" del menú (Mod+Shift+S).
# La shell ya determina qué ventana está bajo el cursor (geometría de niri +
# mousemove del overlay, con destaque en vivo) y pasa su id + título.
#   1. `focus-window --id`  -> anillo de foco en la ventana elegida.
#   2. `screenshot-window --id --path` -> captura ESA ventana a la carpeta de
#      capturas (nombre propio).
#   3. wl-copy (si se pide) + banner del island con preview (sin duplicados: la
#      shell filtra la confirmación propia de niri).
# Uso: screenshot-window-id.sh <id> [título] [carpeta] [copiar]
#   carpeta → destino del PNG; vacío = la de capturas del sistema (la manda la
#             shell, ya resuelta de Settings.screenshotDir; vacío para que la
#             llamada a mano de siempre siga funcionando).
#   copiar  → "1" copia al portapapeles (de serie), "0" solo deja el archivo.

id="$1"
title="$2"
dir="${3:-}"
copy="${4:-1}"
[ -n "$id" ] || exit 1

if [ -z "$dir" ]; then
  dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
fi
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
if [ "$copy" = "1" ]; then
  wl-copy -t image/png < "$f" 2>/dev/null
fi

if [ "$copy" = "1" ]; then
  if [ -n "$title" ]; then
    msg="$(basename "$f") · «$title» · copiada al portapapeles"
  else
    msg="$(basename "$f") · copiada al portapapeles"
  fi
else
  if [ -n "$title" ]; then
    msg="$(basename "$f") · «$title» · solo archivo"
  else
    msg="$(basename "$f") · solo archivo"
  fi
fi
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura de ventana" \
  "$msg" 0 0 3500 >/dev/null 2>&1 || true