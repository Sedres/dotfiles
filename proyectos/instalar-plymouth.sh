#!/usr/bin/env bash
# Instala un tema de arranque (Plymouth) del repositorio clonado y lo deja como
# predeterminado, rehorneando el initramfs para que salga en el próximo arranque.
#
# Uso:   sudo bash ~/.config/proyectos/instalar-plymouth.sh <NOMBRE|NUMERO>
# Ej.:   sudo bash ~/.config/proyectos/instalar-plymouth.sh loader_2
#        sudo bash ~/.config/proyectos/instalar-plymouth.sh 51
#
# Índice de números en: ~/.config/proyectos/plymouth-indice.txt
# Volver a tu tema propio:  sudo bash ~/.config/proyectos/instalar-plymouth.sh shell
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta con sudo:  sudo bash $0 <NOMBRE|NUMERO>" >&2
  exit 1
fi

USUARIO="${SUDO_USER:-${USER:-sedres}}"
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
REPO="$CASA/.config/proyectos/plymouth-themes"
[[ -d "$REPO" ]] || { echo "✗ No existe $REPO (clona el repo primero)." >&2; exit 1; }

ARG="${1:-}"
[[ -n "$ARG" ]] || {
  echo "Uso: sudo bash $0 <NOMBRE|NUMERO>" >&2
  echo "Ver índice: $CASA/.config/proyectos/plymouth-indice.txt" >&2
  exit 1
}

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
# Si es un número, lo traducimos al nombre correspondiente.
if [[ "$ARG" =~ ^[0-9]+$ ]]; then
  idx=$((ARG - 1))
  if (( idx < 0 || idx >= ${#TEMAS[@]} )); then
    echo "✗ Número fuera de rango (1-${#TEMAS[@]})." >&2; exit 1
  fi
  NOMBRE="${TEMAS[$idx]}"
fi

# Localizamos la carpeta del tema (en el repo) o aceptamos uno ya instalado (p.ej. 'shell').
ORIGEN=""
for p in pack_1 pack_2 pack_3 pack_4; do
  [[ -d "$REPO/$p/$NOMBRE" ]] && ORIGEN="$REPO/$p/$NOMBRE" && break
done

DEST="/usr/share/plymouth/themes/$NOMBRE"

if [[ -n "$ORIGEN" ]]; then
  echo "==> Copiando '$NOMBRE' desde $ORIGEN"
  mkdir -p "$DEST"
  cp -r "$ORIGEN/." "$DEST/"
elif [[ -d "$DEST" ]]; then
  echo "==> '$NOMBRE' ya está en $DEST; solo lo activo."
else
  echo "✗ No encuentro el tema '$NOMBRE' ni en el repo ni en $DEST." >&2
  echo "  Temas instalados:" >&2
  ls -1 /usr/share/plymouth/themes/ 2>/dev/null >&2
  exit 1
fi

echo "==> Activando '$NOMBRE' y rehorneando el initramfs (mkinitcpio -P)"
plymouth-set-default-theme -R "$NOMBRE"

echo
echo "✔ Hecho. Saldrá en el próximo arranque."
echo "  Volver a tu tema propio:  sudo bash $0 shell"
