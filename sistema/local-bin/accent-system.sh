#!/usr/bin/env bash
# ============================================================================
#  accent-system.sh <#rrggbb>
#
#  Un solo punto de entrada para vestir el ESCRITORIO con el acento de matugen,
#  más allá de niri (cuyo borde y anillo de foco pone niri-palette.sh):
#
#    1. kitty   -> ~/.config/kitty/theme.conf (fondo, texto, selección, 16 ANSI)
#       foot    -> el bloque [colors-dark] de ~/.config/foot/foot.ini
#       prompt  -> el bloque [palettes.ii] de ~/.config/starship.toml (los
#                  papeles de Material con los que el prompt se pinta)
#    2. Papirus-Dark -> el color de sus carpetas (el tema de iconos activo)
#    3. GTK3/4  -> el bloque de paleta de gtk.css (acento, texto, atenuado)
#    4. refresca el tema de iconos en las apps GTK abiertas (Thunar cachea
#       los iconos en memoria y, sin esto, sigue mostrando los antiguos)
#
#  Existe para que niri-palette.sh tenga UNA llamada y no sepa de detalles.
#
#  El acento llega como argumento (es lo que la shell propaga). El texto y el
#  atenuado NO llegan: se leen de settings.json, que es donde la shell los deja.
#  Se leen DESPUÉS del paso de Papirus (que tarda unos segundos) a propósito:
#  la shell escribe `foreground`, luego `accent` —que es lo que dispara esta
#  llamada— y por último `muted`, así que leer antes podría pillar el `muted`
#  viejo. Con ese margen el fichero ya está entero.
#
#  Lo llama niri-palette.sh con el acento ya normalizado.
# ============================================================================
set -euo pipefail

color="${1:-}"
if [ -z "$color" ]; then
  echo "uso: $(basename "$0") <#rrggbb>" >&2
  exit 2
fi

bin="$(dirname "$(readlink -f "$0")")"
sett="$HOME/.config/quickshell/shell/config/settings.json"

# 1) Terminal. Una sola pasada de matugen escribe kitty, foot y la paleta del prompt.
python3 "$bin/paleta-matugen.py" all || echo "paleta-matugen.py falló" >&2
# kitty relee la config en caliente; foot no puede y el prompt no lo necesita
# (starship lee su configuración en cada prompt, así que sale ya cambiado).
pkill -USR1 -x kitty 2>/dev/null || true

# 2) Carpetas de Papirus-Dark (la parte lenta).
"$bin/papirus-accent.sh" "$color" || echo "papirus-accent.sh falló" >&2

# 3) GTK. Aquí ya se pueden leer texto y atenuado con seguridad.
fg="$(python3 -c "import json,sys;print(json.load(open('$sett',encoding='utf-8')).get('foreground',''))" 2>/dev/null || true)"
mu="$(python3 -c "import json,sys;print(json.load(open('$sett',encoding='utf-8')).get('muted',''))" 2>/dev/null || true)"
"$bin/gtk-accent.sh" "$color" ${fg:+"$fg"} ${mu:+"$mu"} || echo "gtk-accent.sh falló" >&2

# 4) GTK guarda en memoria el tema de iconos y el CSS. Cambiar el nombre del
#    tema y volver al original dispara `icon-theme-changed`, así que las
#    ventanas ya abiertas (Thunar) repintan las carpetas con el acento nuevo
#    sin necesidad de cerrarlas. Se hace para GTK3 y GTK4.
refresh_gtk_theme() {
  local ini="$1" cur alt
  [ -f "$ini" ] || return 0
  cur="$(sed -n 's/^gtk-icon-theme-name=//p' "$ini" | head -n1)"
  [ -n "$cur" ] || return 0
  if [ "$cur" = "Adwaita" ]; then alt="Papirus-Dark"; else alt="Adwaita"; fi
  sed -i "s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$alt/" "$ini"
  sleep 0.4
  sed -i "s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$cur/" "$ini"
}
refresh_gtk_theme "$HOME/.config/gtk-3.0/settings.ini"
refresh_gtk_theme "$HOME/.config/gtk-4.0/settings.ini"
