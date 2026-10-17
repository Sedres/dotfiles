#!/usr/bin/env bash
#
# instalar.sh — pone el tema en /usr/share/sddm/themes/shell y lo activa.
#
# Hace tres cosas, y las tres importan:
#
#   1. SINCRONIZA los colores y el fondo de la shell al conf del tema. Si te lo
#      saltas, el login sale con la paleta del día que instalaste.
#   2. Crea /usr/share/sddm/themes/shell como ENLACE a esta carpeta, no como
#      copia. Con copia, `sincronizar.sh` escribe en tu carpeta de trabajo —la
#      que nadie lee— y el login se queda con los colores viejos mientras el
#      script dice «✓ sincronizado».
#   3. Deja /etc/sddm.conf.d/60-shell.conf con `Current=shell`. Como se lee
#      después de `60-ink.conf`, gana éste.
#
# Uso:
#   ./instalar.sh            # sincroniza, enlaza y activa (pide sudo)
set -euo pipefail

TEMA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DESTINO="/usr/share/sddm/themes/shell"
CONF="/etc/sddm.conf.d/60-shell.conf"

# 1) La parte de usuario, antes de sudo: así el conf queda del dueño correcto.
if [ "${1:-}" != "--sin-sync" ]; then
  "$TEMA_DIR/sincronizar.sh" || true
fi

# 2) La parte de sistema, con root.
if [ "$(id -u)" -ne 0 ]; then
  echo "→ hacen falta permisos de root para /usr/share/sddm y /etc/sddm.conf.d"
  exec sudo "$0" --sin-sync
fi

ln -sfn "$TEMA_DIR" "$DESTINO"
mkdir -p /etc/sddm.conf.d
printf '[Theme]\nCurrent=shell\n' > "$CONF"

echo "✓ instalado: $DESTINO -> $TEMA_DIR"
echo "✓ activo:    $CONF (Current=shell)"
echo
echo "Para verlo sin cerrar sesión:  ./previsualizar.sh"
echo "Para la sincronización automática:  ./sincronizar.sh --instalar"
