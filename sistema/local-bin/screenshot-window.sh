#!/bin/sh
# Captura de VENTANA para el modo "Ventana" de la shell (Mod+Shift+S).
# A diferencia de `screenshot-window` (que captura la ventana ENFOCADA), el
# usuario elige con un clic la ventana que quiere, aunque no tenga el foco:
#   1. `niri msg pick-window`   -> grab con crosshair; el clic devuelve la
#                                  ventana bajo el cursor (su id), sin llegar
#                                  a la propia ventana.
#   2. `focus-window --id`      -> niri dibuja su anillo de foco alrededor de
#                                  la ventana elegida (indicador visual de la
#                                  seleccionada) antes de capturar.
#   3. `screenshot-window --id --path` -> captura ESA ventana concreta y la
#                                  guarda en ~/Pictures/Screenshots (nombre
#                                  propio, patrón de screenshot-region.sh).
#   4. wl-copy: la copia también al portapapeles (antes solo se guardaba).
#   5. Banner del island con preview del PNG (mismo patrón que la región).
# niri manda además su propia confirmación ("Screenshot captured"); la shell la
# filtra para que este banner sea el único aviso (sin duplicados).
# Si el clic cae sobre el escritorio (sin ventana), no ocurre nada.
#
# Cancelación (Esc en la shell): la shell lee este pidfile y manda TERM; el
# trap mata también al `niri msg pick-window` hijo. Nota: el grab de niri
# queda activo hasta el siguiente clic en cualquier sitio (comportamiento
# nativo de pick-window al cancelarse), que solo lo desarma sin capturar.

PICKPID_FILE="${TMPDIR:-/tmp}/screenshot-window.pid"
JSON_FILE="${TMPDIR:-/tmp}/screenshot-window-pick.json"
LOG_FILE="${TMPDIR:-/tmp}/screenshot-window.log"
: > "$LOG_FILE"
log() { printf '%s %s\n' "$(date '+%H:%M:%S.%3N')" "$*" >> "$LOG_FILE"; }
log "=== lanzado pid $$"

echo $$ > "$PICKPID_FILE"

cleanup() {
  [ -n "$np" ] && kill "$np" 2>/dev/null
  log "cleanup: np='$np'"
  rm -f "$PICKPID_FILE" "$JSON_FILE"
  exit 1
}
trap cleanup TERM INT HUP
np=""

dir="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
mkdir -p "$dir"

# 1) Elegir la ventana con un clic (crosshair). Bloquea hasta el clic.
log "pick-window: lanzando grab"
niri msg --json pick-window 2>/dev/null > "$JSON_FILE" &
np=$!
log "pick-window: pid $np, esperando clic"
wait "$np"
rc=$?
log "pick-window: termino rc=$rc"
json=$(cat "$JSON_FILE" 2>/dev/null)
log "pick-window: json=[$json]"
[ -n "$json" ] || cleanup

# id y título de la ventana elegida (robusto ante comillas en el título).
parsed=$(printf '%s' "$json" | python3 -c 'import json,sys
try: d = json.load(sys.stdin)
except Exception: d = {}
print(d.get("id","") or "")
print(d.get("title","") or "")')
id=$(printf '%s\n' "$parsed" | sed -n '1p')
title=$(printf '%s\n' "$parsed" | sed -n '2p')
log "pick-window: id='$id' title='$title'"
[ -n "$id" ] || cleanup

# 2) Indicador: el anillo de foco de niri rodea la ventana elegida.
log "focus-window --id $id"
niri msg action focus-window --id "$id" >/dev/null 2>&1
log "focus-window: hecho rc=$?"

# Pequeña pausa para que se aprecie el anillo antes de capturar.
sleep 1.0

# 3) Capturar ESA ventana concreta, con nombre propio (patrón región).
f="$dir/Screenshot from $(date '+%Y-%m-%d %H-%M-%S').png"
log "screenshot-window --id $id -> [$f]"
niri msg action screenshot-window --id "$id" --path "$f" >/dev/null 2>&1
rc=$?
log "screenshot-window: rc=$rc"
[ $rc -eq 0 ] || cleanup
# niri escribe el PNG de forma asíncrona: esperamos a que exista (máx. 2 s).
i=0
while [ ! -s "$f" ] && [ "$i" -lt 20 ]; do
  sleep 0.1
  i=$((i + 1))
done
if [ -s "$f" ]; then log "archivo ok: $(stat -c %s "$f") bytes"
else log "archivo NO creado tras $(($i * 100)) ms"; cleanup
fi

# 4) Portapapeles: copiar la imagen capturada (el texto del banner lo dice).
wl-copy -t image/png < "$f" 2>/dev/null
log "wl-copy: rc=$?"

# 5) Confirmación: banner con preview del PNG capturado.
if [ -n "$title" ]; then
  msg="$(basename "$f") · «$title» · copiada al portapapeles"
else
  msg="$(basename "$f") · copiada al portapapeles"
fi
busctl --user call \
  org.freedesktop.Notifications /org/freedesktop/Notifications \
  org.freedesktop.Notifications Notify \
  susssasa{sv}i "captura" 0 "$f" "Captura de ventana" \
  "$msg" 0 0 3500 >/dev/null 2>&1
log "banner: rc=$?"

rm -f "$PICKPID_FILE" "$JSON_FILE"
log "=== fin ok"