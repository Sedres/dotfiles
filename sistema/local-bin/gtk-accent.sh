#!/usr/bin/env bash
# ============================================================================
#  gtk-accent.sh <#rrggbb> [#rrggbb_texto] [#rrggbb_atenuado]
#
#  Escribe el bloque de PALETA que usan los temas GTK3 y GTK4 a partir de los
#  colores de matugen que la shell usa en todo el escritorio:
#
#     <#rrggbb>            acento  (primary)          -> foco, selección, marcas
#     [#rrggbb_texto]      texto   (on_surface)       -> @fg
#     [#rrggbb_atenuado]   atenuado (outline)         -> @fg-dim
#
#  El texto y el atenuado son opcionales: sin ellos se queda con los neutros de
#  siempre (#EEEEEE / #808080), que es lo que quiere quien lo llame a mano.
#
#  Cómo
#  ----
#  gtk.css (y su espejo gtk-4.0) llevan un bloque delimitado por las marcas
#  «>>> MATUGEN >>>» / «<<< MATUGEN <<<». Este script reescribe SOLO lo que hay
#  entre ellas. El tema usa @accent, @accent-tint, @accent-fg, @accent-ring,
#  @accent-dim, @fg y @fg-dim, así que cambiando el bloque cambia la paleta
#  entera sin tocar una línea del vestido. (No se usa @import a propósito: GTK
#  no lo resuelve de forma fiable.)
#
#  Derivados del acento (calculados aquí para que el CSS sea tonto):
#    tint  acento sobre la base #0A0A0A al 25% -> fondo de selección/realce
#    fg    acento aclarado hacia blanco (55%)  -> texto sobre el realce
#    dim   acento al 62%                       -> pie del degradado de progreso
#    ring  rgba(acento, 0.35)                  -> anillo de foco
#
#  Lo llama accent-system.sh, que a su vez lo llama niri-palette.sh cuando la
#  shell propaga el acento. A mano: gtk-accent.sh "#8ad0ee" "#dee3e6" "#8a9296".
# ============================================================================
set -euo pipefail

norm() { # valida #rrggbb y lo devuelve en minúsculas, o vacío si no vale
  local v="${1#\#}"
  [[ "$v" =~ ^[0-9a-fA-F]{6}$ ]] && printf '%s' "$v" | tr '[:upper:]' '[:lower:]' || printf ''
}

accent="$(norm "${1:-}")"
if [ -z "$accent" ]; then
  echo "uso: $(basename "$0") <#rrggbb> [#rrggbb_texto] [#rrggbb_atenuado]" >&2
  exit 2
fi
fg="$(norm "${2:-}")";    [ -n "$fg" ]    || fg="eeeeee"
muted="$(norm "${3:-}")"; [ -n "$muted" ] || muted="808080"

read -r tint acctxt dim < <(python3 - "$accent" <<'PY'
import sys
h = sys.argv[1]
r, g, b = (int(h[i:i+2], 16) for i in (0, 2, 4))
tr, tg, tb = (round(0.25 * c + 0.75 * 10) for c in (r, g, b))          # tint
f1, f2, f3 = (round(0.45 * c + 0.55 * 255) for c in (r, g, b))         # texto sobre realce
d1, d2, d3 = (round(0.62 * c) for c in (r, g, b))                      # dim
print(f"{tr:02x}{tg:02x}{tb:02x}", f"{f1:02x}{f2:02x}{f3:02x}", f"{d1:02x}{d2:02x}{d3:02x}")
PY
)
rr=$((16#${accent:0:2})); rg=$((16#${accent:2:2})); rb=$((16#${accent:4:2}))

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
{
  printf '%s\n' '/* >>> MATUGEN (bloque generado por gtk-accent.sh; NO editar a mano) >>> */'
  printf '@define-color accent       #%s;\n' "$accent"
  printf '@define-color accent-tint  #%s;\n' "$tint"
  printf '@define-color accent-fg    #%s;\n' "$acctxt"
  printf '@define-color accent-ring  rgba(%s, %s, %s, 0.35);\n' "$rr" "$rg" "$rb"
  printf '@define-color accent-dim   #%s;\n' "$dim"
  printf '@define-color fg           #%s;\n' "$fg"
  printf '@define-color fg-dim       #%s;\n' "$muted"
  printf '%s\n' '/* <<< MATUGEN <<< */'
} > "$tmp"

for f in "$HOME/.config/gtk-3.0/gtk.css" "$HOME/.config/gtk-4.0/gtk.css"; do
  [ -f "$f" ] || continue
  python3 - "$f" "$tmp" <<'PY'
import sys, re
f, tmp = sys.argv[1], sys.argv[2]
txt = open(f, encoding="utf-8").read()
blk = open(tmp, encoding="utf-8").read().rstrip("\n")
# Acepta las marcas nuevas («MATUGEN») y las antiguas («ACENTO DE MATUGEN») para
# poder actualizar ficheros que aún no se hayan migrado.
pat = re.compile(r"/\* >>> (?:ACENTO DE MATUGEN|MATUGEN).*?<<< (?:ACENTO DE MATUGEN|MATUGEN) <<< \*/", re.S)
if not pat.search(txt):
    print(f"aviso: no encuentro el bloque de paleta en {f}", file=sys.stderr)
    sys.exit(0)
open(f, "w", encoding="utf-8").write(pat.sub(lambda _m: blk, txt, count=1))
PY
done

echo "paleta GTK -> acento #$accent, texto #$fg, atenuado #$muted (realce #$tint)"
