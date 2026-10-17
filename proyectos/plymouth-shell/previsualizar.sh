#!/usr/bin/env bash
# previsualizar.sh — prueba el splash SIN reiniciar (necesita el tema instalado).
# Uso: sudo bash ./previsualizar.sh [segundos]
set -euo pipefail
SEGUNDOS="${1:-6}"
if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta como root:  sudo bash ./previsualizar.sh" >&2
  exit 1
fi

# sudo no deja pasar DISPLAY, y sin él el renderer x11 se cae a un display con
# auth (:0). Se deduce el de tu sesión: :1 si hay socket de Xwayland, si no :0.
# (Puedes forzarlo con:  DISPLAY=:1 sudo bash ./previsualizar.sh)
export DISPLAY="${DISPLAY:-$( [ -e /tmp/.X11-unix/X1 ] && echo :1 || echo :0 )}"

plymouthd --debug --debug-file=/tmp/plymouth-debug.log || true
plymouth --show-splash
sleep "$SEGUNDOS"
plymouth --quit || true
echo "Listo (log en /tmp/plymouth-debug.log si algo salió mal)."
