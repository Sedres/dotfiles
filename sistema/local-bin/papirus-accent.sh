#!/usr/bin/env bash
# ============================================================================
#  papirus-accent.sh <#rrggbb> [--refresh]
#
#  Pinta las carpetas de Papirus-Dark con el color exacto que le pases (el
#  acento que la shell obtiene de matugen), SIN sudo.
#
#  Cómo funciona
#  ------------
#  El tema del sistema vive en /usr/share/icons/Papirus-Dark, pero sus carpetas
#  grandes (48x48, 32x32...) no son archivos suyos: son symlinks a ../Papirus
#  (el tema claro). Por eso no vale copiar solo Papirus-Dark.
#
#  Este script mantiene una copia de usuario AUTOCONTENIDA en
#  ~/.local/share/icons/Papirus-Dark (esa ruta tiene prioridad sobre
#  /usr/share, así que tus apps la usan en lugar de la del sistema). La primera
#  vez la crea con `cp -aL`, que convierte esos symlinks cruzados en archivos
#  reales dentro de tu copia.
#
#  Después:
#    1. restaura las variantes `folder-blue*.svg` desde el tema del sistema
#       (para poder cambiar de color sin arrastrar el anterior),
#    2. sustituye en ellas la cara (#6fc2ff / #5294e2) por <color> y las
#       sombras (#4877b1, #1d344f) por tonos derivados,
#    3. repunta los symlinks `folder*` a esas variantes con papirus-folders
#       (la herramienta oficial hace el trabajo fino de los alias),
#    4. recolorea las carpetas especiales que no tienen variante `-blue`
#       (p. ej. folder-publicshare), los alias de `places` y los tamaños
#       128x128, que `cp -aL` deja como ficheros reales en vez de symlinks,
#    5. recolorea los iconos del panel lateral de Thunar (casa, reloj,
#       papelera, monitor, disco y red) para que todos compartan el acento,
#       y cambia casa/recientes por las versiones rellenas de Papirus,
#    6. refresca la caché de iconos.
#
#  Con --refresh vuelve a copiar el tema del sistema (para recoger
#  actualizaciones de Papirus) antes de recolorear.
#
#  Uso:  papirus-accent.sh "#ffffff"
#        papirus-accent.sh "#8e8e8e" --refresh
# ============================================================================
set -euo pipefail

color=""
refresh=0
for arg in "$@"; do
  case "$arg" in
    --refresh) refresh=1 ;;
    *) [ -z "$color" ] && color="$arg" ;;
  esac
done
if [ -z "$color" ]; then
  echo "uso: $(basename "$0") <#rrggbb> [--refresh]" >&2
  exit 2
fi

hex="${color#\#}"
if ! [[ "$hex" =~ ^[0-9a-fA-F]{6}$ ]]; then
  echo "color inválido: $color (se espera #rrggbb)" >&2
  exit 2
fi
hex="$(printf '%s' "$hex" | tr '[:upper:]' '[:lower:]')"

SRC="/usr/share/icons/Papirus-Dark"
DST="${XDG_DATA_HOME:-$HOME/.local/share}/icons/Papirus-Dark"

if [ ! -d "$SRC" ]; then
  echo "no encuentro el tema del sistema $SRC" >&2
  exit 2
fi

# La paleta «accent» de Papirus tiene TRES tonos que hay que recolorear a la vez
# (el color de cara y dos sombras). Sus factores salen de los valores propios
# de Papirus: #6fc2ff (cara) -> #4877b1 (x0.65) -> #1d344f (x0.26).
read -r shade dark < <(python3 - "$hex" <<'PY'
import sys
h = sys.argv[1]
r, g, b = (int(h[i:i+2], 16) for i in (0, 2, 4))
def mix(f):
    return "".join(f"{min(255, round(c * f)):02x}" for c in (r, g, b))
print(mix(0.65), mix(0.26))
PY
)

# 1) Copia de usuario autocontenida (una sola vez, o con --refresh).
if [ ! -f "$DST/index.theme" ] || [ "$refresh" -eq 1 ]; then
  echo "creando copia de usuario del tema en $DST (cp -aL, ~230 MB)..."
  rm -rf "$DST"
  mkdir -p "$(dirname "$DST")"
  cp -aL "$SRC" "$DST"
fi

# 2) Restaura las variantes `blue` desde el sistema (idempotencia). Van las
#    de carpeta (folder-blue*) y las de usuario (user-blue*: Casa, Escritorio).
#    `bluegrey` también entra por el nombre, pero usa otra paleta y el sed no
#    la toca; da igual restaurarla.
while IFS= read -r -d '' f; do
  rel="${f#"$DST"/}"
  [ -f "$SRC/$rel" ] && cp -f "$SRC/$rel" "$f"
done < <(find "$DST" -type f -name '*blue*.svg' -print0)

# 3) Recolorea los tres tonos de la paleta accent.
find "$DST" -type f -name '*blue*.svg' -exec \
  sed -i "s/#6fc2ff/#$hex/Ig; s/#5294e2/#$hex/Ig; s/#4877b1/#$shade/Ig; s/#1d344f/#$dark/Ig" {} +

# 4) Repunta los symlinks `folder*` a las variantes `accent` (herramienta oficial).
if command -v papirus-folders >/dev/null; then
  papirus-folders -C blue -t Papirus-Dark >/dev/null
fi

# 5) Carpetas especiales y alias. `cp -aL` convierte en ficheros reales los
#    alias de `places` (inode-directory -> folder, stock_folder -> folder,
#    folder-publicshare -> folder-image-people...) y los tamaños 128x128, así
#    que papirus-folders ya no los repunta. Se restauran desde el sistema —que
#    conserva el azul original— y se recolorean con la misma paleta. Se
#    excluyen las variantes `-blue` (ya hechas arriba) y los 16x16/16x16@2x,
#    que son monocromos por diseño.
while IFS= read -r -d '' f; do
  rel="${f#"$DST"/}"
  [ -L "$f" ] && continue
  [ -f "$SRC/$rel" ] || continue
  grep -qE '#5294e2|#4877b1|#6fc2ff|#1d344f' "$SRC/$rel" || continue
  cp -f "$SRC/$rel" "$f"
done < <(find "$DST" -type f -path '*/places/*.svg' ! -name '*blue*' \
           -not -path '*/16x16/*' -not -path '*/16x16@2x/*' -print0)
find "$DST" -type f -path '*/places/*.svg' ! -name '*blue*' \
     -not -path '*/16x16/*' -not -path '*/16x16@2x/*' -exec \
  sed -i "s/#6fc2ff/#$hex/Ig; s/#5294e2/#$hex/Ig; s/#4877b1/#$shade/Ig; s/#1d344f/#$dark/Ig" {} +

# 6) Iconos del panel lateral de Thunar. El árbol de lugares usa los 24x24
#    (y @2x), y cada uno venía de una paleta distinta: gris ColorScheme
#    (#dfdfdf), grises propios de la papelera (#8e8e8e/#9f9f9f) y del monitor
#    (#333333/#595959), y el morado de red (#a041cf). Se restauran desde el
#    sistema y se recolorean para que todos compartan el acento.
recolor_sidebar() {
  local rel="$1" f="$DST/$1"
  [ -f "$f" ] || return 0
  [ -f "$SRC/$rel" ] && cp -f "$SRC/$rel" "$f"
  case "${rel#*/}" in
    actions/go-home.svg|actions/document-open-recent.svg|panel/drive-harddisk.svg)
      sed -i "s/#dfdfdf/#$hex/Ig" "$f" ;;
    places/user-trash.svg)
      sed -i "s/#8e8e8e/#$hex/Ig; s/#9f9f9f/#$shade/Ig" "$f" ;;
    devices/computer.svg)
      sed -i "s/#333333/#$hex/Ig; s/#595959/#$shade/Ig; s/#8e8e8e/#$dark/Ig" "$f" ;;
    places/network-workgroup.svg)
      sed -i "s/#a041cf/#$hex/Ig" "$f" ;;
  esac
}
for size in 24x24 24x24@2x; do
  for rel in actions/go-home.svg actions/document-open-recent.svg \
             places/user-trash.svg devices/computer.svg \
             panel/drive-harddisk.svg places/network-workgroup.svg; do
    recolor_sidebar "$size/$rel"
  done
done

# El lateral pide `go-home` y `document-open-recent`, que en Papirus son iconos
# de línea (formato «símbolo») y desentonan con el resto de filas rellenas. Se
# sustituyen por las versiones rellenas de `places`, que ya llevan el acento.
for size in 24x24 24x24@2x; do
  if [ -f "$DST/$size/places/user-home.svg" ]; then
    cp -f "$DST/$size/places/user-home.svg" "$DST/$size/actions/go-home.svg"
  fi
  if [ -f "$DST/$size/places/folder-recent.svg" ]; then
    cp -f "$DST/$size/places/folder-recent.svg" "$DST/$size/actions/document-open-recent.svg"
  fi
done

# 7) Caché de iconos al día para que las apps lo vean.
if command -v gtk-update-icon-cache >/dev/null; then
  gtk-update-icon-cache -f -q "$DST" 2>/dev/null || true
fi

echo "Papirus-Dark -> #$hex (sombras #$shade / #$dark)"