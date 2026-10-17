#!/usr/bin/env bash
# ============================================================================
#  niri-palette.sh <acento> [<cfg_dir>]
#
#  Lleva el acento de la shell a los colores de ventana de niri (borde y anillo
#  de foco) y recarga el compositor.
#
#  Lo llama WallpaperColors cuando el ajuste `niriColorsFromWallpaper` está
#  puesto, cada vez que cambia el acento. Aquí y no en el panel porque el panel
#  de ajustes no está siempre en marcha y la shell sí.
#
#  <acento>   #rrggbb o #aarrggbb (se normaliza a rrggbb). El alfa de cada color
#             lo pone este script, no quien llama: el borde y el anillo llevan
#             menos opacidad que el acento puro, y eso es un detalle de niri, no
#             del color que sale de la imagen.
#  cfg_dir    por defecto ~/.config/niri (override con NIRI_CONFIG_DIR).
#
#  Edita layout.kdl con el MISMO editor que usa el panel (niri-set.py), para no
#  tener dos formas de tocar el .kdl. Al terminar, recarga niri.
# ============================================================================
set -euo pipefail

acento="${1:-}"
if [ -z "$acento" ]; then
  echo "uso: niri-palette.sh <acento> [<cfg_dir>]" >&2
  exit 2
fi

# El editor de .kdl vive en el panel; se localiza por la ruta del propio script
# (~/.config/quickshell/shell/scripts) para no clavar el HOME.
aqui="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$aqui/../.." && pwd)"
setter="$repo/settings-panel/scripts/niri-set.py"
cfg="${2:-${NIRI_CONFIG_DIR:-$HOME/.config/niri}}"

if [ ! -f "$setter" ]; then
  echo "no encuentro niri-set.py en $setter" >&2
  exit 2
fi

# #rgb / #rrggbb / #aarrggbb -> rrggbb en minúsculas
hex="${acento#\#}"
if [ ${#hex} -gt 6 ]; then hex="${hex: -6}"; fi
if ! [[ "$hex" =~ ^[0-9a-fA-F]{6}$ ]]; then
  echo "acento inválido: $acento" >&2
  exit 2
fi
hex="$(printf '%s' "$hex" | tr '[:upper:]' '[:lower:]')"

# El anillo de foco es el indicador fuerte y el borde el canto fino: los dos
# activos toman el acento; los inactivos, el mismo tono casi transparente, para
# que la ventana activa se distinga sin llenar el escritorio de color. El borde
# urgente (rojo) y la sombra (negra) NO se tocan: no son el acento.
pon() {
  python3 "$setter" "$cfg" layout.kdl "$1" "$2" "\"$3\""
}

pon "layout/focus-ring" "active-color"   "#${hex}d9"
pon "layout/focus-ring" "inactive-color" "#${hex}14"
pon "layout/border"     "active-color"   "#${hex}40"
pon "layout/border"     "inactive-color" "#${hex}1a"

# Si no hay sesión niri (u otra razón), no es un fallo del color: ya quedó
# escrito para la próxima recarga.
niri msg action load-config-file >/dev/null 2>&1 || true

# ─────────────────────────────────────────────────────────────────────────────
# El MISMO acento viste también el resto del escritorio (bloque añadido para
# que todo quede sincronizado con el color del fondo, no solo niri):
#   · GTK3/GTK4: foco, selección y marcas (bloque de acento de gtk.css)
#   · Papirus:  el color de las carpetas del tema de iconos
# accent-system.sh los orquesta; si no está, no pasa nada: el color de niri ya
# quedó aplicado.
# ─────────────────────────────────────────────────────────────────────────────
accent="$HOME/.local/bin/accent-system.sh"
if [ -x "$accent" ]; then
  "$accent" "#$hex" >/dev/null 2>&1 || true
fi
