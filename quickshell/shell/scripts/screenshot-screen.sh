#!/bin/sh
# Captura del MONITOR ENFOCADO — tecla Ctrl+Print y modo "Pantalla" del menú
# de la shell (Mod+Shift+S). Reemplaza a `niri msg action screenshot-screen`
# para que la confirmación sea siempre el banner del island (con preview y
# texto en español), no el aviso en inglés de niri.
#
#   niri msg --json focused-output  -> {"name":"eDP-1", ...}
#   grim -o <output>                -> captura solo ese monitor
# Si no se puede resolver el monitor, cae a grim con todos los outputs.
#
# Uso: screenshot-screen.sh [carpeta] [copiar]
#   carpeta → destino del PNG; vacío = la de capturas del sistema (la manda la
#             shell, ya resuelta de Settings.screenshotDir; vacío para que la
#             llamada a mano de siempre siga funcionando).
#   copiar  → "1" copia al portapapeles (de serie), "0" solo deja el archivo.

dir="${1:-}"
copy="${2:-1}"

if [ -z "$dir" ]; then
  dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
fi
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

out=$(niri msg --json focused-output 2>/dev/null | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("name",""))
except Exception: print("")' 2>/dev/null)

if [ -n "$out" ]; then
  grim -o "$out" "$f" || grim "$f" || exit 1
else
  grim "$f" || exit 1
fi

# Portapapeles (imagen), solo si el guardado fue bien y se pidió copiarla.
if [ "$copy" = "1" ]; then
  wl-copy -t image/png < "$f" 2>/dev/null
fi

# Confirmación con preview, y el texto según se haya copiado o no.
if [ "$copy" = "1" ]; then
  msg="$(basename "$f") · copiada al portapapeles"
else
  msg="$(basename "$f") · solo archivo"
fi
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura de pantalla" \
  "$msg" 0 0 3500 >/dev/null 2>&1 || true