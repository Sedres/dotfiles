#!/bin/sh
# Captura de región para el modo Rectángulo de la shell (Mod+Shift+S).
# Guarda el PNG en ~/Pictures/Screenshots (o en la carpeta que pase la shell)
# y lo copia al portapapeles salvo que se pida lo contrario.
# Uso: screenshot-region.sh "X,Y WxH" [carpeta] [copiar]
#   carpeta → destino del PNG; vacío = la de capturas del sistema. La manda la
#             shell (Settings.screenshotDir, ya resuelta); se añade por detrás
#             para que la llamada a mano de siempre siga funcionando.
#   copiar  → "1" copia al portapapeles (de serie), "0" solo deja el archivo.

reg="$1"
dir="${2:-}"
copy="${3:-1}"

if [ -z "$dir" ]; then
  dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
fi
mkdir -p "$dir"
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"

if ! grim -g "$reg" "$f"; then
  exit 1
fi

# Portapapeles (imagen), solo si el guardado fue bien y se pidió copiarla.
if [ "$copy" = "1" ]; then
  wl-copy -t image/png < "$f" 2>/dev/null
fi

# Confirmación: banner del island — la shell ES el servidor
# org.freedesktop.Notifications de la sesión, así que auto-notificamos.
# El icono es la RUTA del PNG guardado: el banner muestra así una
# previsualización de la captura (como hacía la burbuja nativa de niri).
# El texto también depende de la copia: no prometer pegada lo que no se pegó.
if [ "$copy" = "1" ]; then
  msg="$(basename "$f") · copiada al portapapeles"
else
  msg="$(basename "$f") · solo archivo"
fi
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura guardada" \
  "$msg" 0 0 3500 >/dev/null 2>&1 || true