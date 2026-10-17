#!/usr/bin/env bash
# Previsualiza un tema Plymouth del repositorio clonado, SIN tocar el arranque
# real (no ejecuta mkinitcpio). Al acabar RESTAURA el tema que tuvieras puesto.
#
# Uso:   sudo bash ~/.config/proyectos/preview-plymouth.sh <NOMBRE|NUMERO> [segundos]
# Ej.:   sudo bash ~/.config/proyectos/preview-plymouth.sh 51 12
#        sudo bash ~/.config/proyectos/preview-plymouth.sh loader_2 12
#
# Índice de números: ~/.config/proyectos/plymouth-indice.txt
# Lánzalo en una TTY (p.ej. Ctrl+Alt+F4), NO dentro de niri: Plymouth necesita la VT.
set -uo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta con sudo:  sudo bash $0 <NOMBRE|NUMERO> [segundos]" >&2
  exit 1
fi

USUARIO="${SUDO_USER:-${USER:-sedres}}"
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
REPO="$CASA/.config/proyectos/plymouth-themes"
ARG="${1:-}"
SEGUNDOS="${2:-12}"

if [[ -z "$ARG" ]]; then
  echo "Uso: sudo bash $0 <NOMBRE|NUMERO> [segundos]" >&2
  exit 1
fi

# Orden de los previews (1-80): alfabético dentro de cada pack.
mapfile -t TEMAS < <(
  for p in pack_1 pack_2 pack_3 pack_4; do
    for d in "$REPO/$p"/*/; do
      nom="$(basename "${d%/}")"
      compgen -G "$d*.plymouth" >/dev/null && printf '%s\n' "$nom"
    done
  done
)

NOMBRE="$ARG"
if [[ "$ARG" =~ ^[0-9]+$ ]]; then
  idx=$((ARG - 1))
  if (( idx < 0 || idx >= ${#TEMAS[@]} )); then
    echo "✗ Número fuera de rango (1-${#TEMAS[@]})." >&2; exit 1
  fi
  NOMBRE="${TEMAS[$idx]}"
fi

ORIGEN=""
for p in pack_1 pack_2 pack_3 pack_4; do
  [[ -d "$REPO/$p/$NOMBRE" ]] && ORIGEN="$REPO/$p/$NOMBRE" && break
done
[[ -n "$ORIGEN" ]] || { echo "✗ No encuentro el tema '$NOMBRE' en $REPO." >&2; exit 1; }

DEST="/usr/share/plymouth/themes/$NOMBRE"

# Recordamos el tema actual para restaurarlo pase lo que pase.
TEMA_PREVIO="$(sed -n 's/^[[:space:]]*Theme[[:space:]]*=[[:space:]]*//p' /etc/plymouth/plymouthd.conf 2>/dev/null | head -1)"
TEMA_PREVIO="${TEMA_PREVIO:-shell}"
restaurar() { plymouth-set-default-theme "$TEMA_PREVIO" >/dev/null 2>&1 || true; }
trap restaurar EXIT INT TERM

echo "==> 1/3 copiar '$NOMBRE' a $DEST"
mkdir -p "$DEST"
cp -r "$ORIGEN/." "$DEST/"

echo "==> 2/3 ponerlo por defecto SOLO para el preview (sin -R: no toca el arranque)"
plymouth-set-default-theme "$NOMBRE"

echo "==> 3/3 mostrar el splash ${SEGUNDOS}s"
plymouthd --debug --debug-file=/tmp/plymouth-debug.log || true
plymouth --show-splash || true
sleep "$SEGUNDOS"
plymouth --quit || true

echo "✔ Preview de '$NOMBRE' hecho. Predeterminado restaurado a '$TEMA_PREVIO'."
echo "  Si el terminal queda raro, escribe: reset"
