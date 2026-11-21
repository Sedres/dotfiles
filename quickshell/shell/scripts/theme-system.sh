#!/usr/bin/env bash
# ============================================================================
#  theme-system.sh <id-del-tema>
#
#  Aplica el tema al ESCRITORIO entero, no solo a la shell:
#    · kitty            -> theme-kitty.py (paleta del tema)
#    · GTK3 / GTK4      -> gtk-accent.sh (acento, texto y atenuado del tema)
#    · bordes de niri   -> niri-palette.sh (acento del tema)
#
#  Antes de tocar nada guarda una COPIA de kitty, GTK y los colores de niri (una
#  sola vez, la primera vez que se aplica un tema no «default»). Con «default»
#  (Clásico) restaura esa copia y borra el respaldo, así que volver atrás deja
#  el escritorio como estaba.
#
#  Lo llama Themes.qml después de escribir el tema en settings.json.
# ============================================================================
set -uo pipefail

id="${1:-default}"
here="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
repo="$(cd "$here/../.." && pwd)"
setter="$repo/settings-panel/scripts/niri-set.py"
sett="$repo/shell/config/settings.json"
state="$HOME/.local/state/quickshell-theme"
snap="$state/original"
kitty="$HOME/.config/kitty/theme.conf"
gtk3="$HOME/.config/gtk-3.0/gtk.css"
gtk4="$HOME/.config/gtk-4.0/gtk.css"
niri="$HOME/.config/niri/conf.d/layout.kdl"
starship="$HOME/.config/starship.toml"
gtkaccent="$HOME/.config/sistema/local-bin/gtk-accent.sh"
nopalette="$here/niri-palette.sh"

leer() { python3 -c "import json,sys;print(json.load(open(sys.argv[1],encoding='utf-8')).get(sys.argv[2],''))" "$sett" "$1" 2>/dev/null; }

# Valores de color de niri, para guardarlos y devolverlos tal cual.
niri_get() {
  python3 - "$niri" <<'PY'
import re,sys
t=open(sys.argv[1],encoding="utf-8").read()
def bloque(nombre):
    m=re.search(r'\n\s*'+re.escape(nombre)+r'\s*\{(.*?)\n\s*\}', t, re.S)
    return m.group(1) if m else ""
for bloque_n,clave in [("focus-ring","active-color"),("focus-ring","inactive-color"),
                       ("border","active-color"),("border","inactive-color")]:
    m=re.search(r'\b'+clave+r'\s+"([^"]+)"', bloque(bloque_n))
    print(f"{bloque_n}/{clave}\t{m.group(1) if m else ''}")
PY
}

niri_set_saved() {
  [ -f "$snap/niri.tsv" ] || return 0
  while IFS=$'\t' read -r ruta valor; do
    [ -n "$valor" ] || continue
    bloque="${ruta%/*}"; clave="${ruta#*/}"
    python3 "$setter" "$HOME/.config/niri" layout.kdl "layout/$bloque" "$clave" "\"$valor\"" >/dev/null 2>&1 || true
  done < "$snap/niri.tsv"
}

recargar() {
  pkill -USR1 -x kitty 2>/dev/null || true
  niri msg action load-config-file >/dev/null 2>&1 || true
}

restaurar_todo() {
  [ -f "$snap/kitty.conf" ] && cp -f "$snap/kitty.conf" "$kitty"
  [ -f "$snap/gtk3.css" ] && cp -f "$snap/gtk3.css" "$gtk3"
  [ -f "$snap/gtk4.css" ] && cp -f "$snap/gtk4.css" "$gtk4"
  [ -f "$snap/starship.toml" ] && cp -f "$snap/starship.toml" "$starship"
  niri_set_saved
}

if [ "$id" = "default" ]; then
  if [ -d "$snap" ]; then
    restaurar_todo
    recargar
    # Al cambiar el acento, la shell lanza niri-palette.sh y accent-system.sh de
    # forma asíncrona, y pueden acabar DESPUÉS de esta restauración y pisarla.
    # Por eso se restaura otra vez cuando esas llamadas ya han terminado.
    sleep 6
    restaurar_todo
    rm -rf "$snap"
    recargar
  fi
  exit 0
fi

if [ ! -d "$snap" ]; then
  mkdir -p "$snap"
  [ -f "$kitty" ] && cp -f "$kitty" "$snap/kitty.conf"
  [ -f "$gtk3" ] && cp -f "$gtk3" "$snap/gtk3.css"
  [ -f "$gtk4" ] && cp -f "$gtk4" "$snap/gtk4.css"
  [ -f "$starship" ] && cp -f "$starship" "$snap/starship.toml"
  niri_get > "$snap/niri.tsv"
fi

fg="$(leer foreground)"
mu="$(leer muted)"
acento="$(leer accent)"

python3 "$here/theme-kitty.py" || echo "theme-kitty.py falló" >&2
[ -x "$gtkaccent" ] && "$gtkaccent" "$acento" ${fg:+"$fg"} ${mu:+"$mu"} || echo "gtk-accent.sh no disponible" >&2
[ -f "$nopalette" ] && bash "$nopalette" "$acento" >/dev/null 2>&1 || echo "niri-palette.sh falló" >&2
recargar
exit 0
