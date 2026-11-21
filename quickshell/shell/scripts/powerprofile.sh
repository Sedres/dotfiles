#!/bin/sh
# powerprofile.sh [power-saver|balanced|performance]
# Perfil de energía (modo ahorro / normal / turbo) vía power-profiles-daemon.
#   - Sin argumentos: imprime el perfil activo (p. ej. "balanced").
#   - Con un perfil: lo activa y luego imprime el perfil resultante (para que
#     el llamador actualice su estado al momento, sin carreras).
# Se usa D-Bus directamente (busctl) porque el cliente "powerprofilesctl" está
# roto en este sistema (le falta el módulo Python gi.repository). El daemon
# gestiona governors de CPU y demás ajustes según el perfil.
DEST=net.hadess.PowerProfiles
OBJ=/net/hadess/PowerProfiles
IFACE=net.hadess.PowerProfiles

read_active() {
  busctl --system get-property "$DEST" "$OBJ" "$IFACE" ActiveProfile 2>/dev/null \
    | sed -n 's/^s "\([a-z-]*\)".*/\1/p'
}

case "${1:-}" in
  "")
    read_active
    ;;
  power-saver|balanced|performance)
    # Si el daemon rechaza el perfil (p. ej. no lo ofrece este equipo), se
    # sale con código de error y se imprime el perfil que sigue activo.
    if ! busctl --system set-property "$DEST" "$OBJ" "$IFACE" ActiveProfile s "$1" 2>/dev/null; then
      echo "no se pudo activar el perfil: $1" >&2
      read_active
      exit 2
    fi
    read_active
    ;;
  *)
    echo "uso: powerprofile.sh [power-saver|balanced|performance]" >&2
    exit 1
    ;;
esac