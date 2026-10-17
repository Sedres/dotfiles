#!/usr/bin/env bash
#
# previsualizar.sh — abre el tema en una ventana, sin cerrar sesión.
#
# SDDM trae un modo de prueba del greeter que lo pinta como una ventana normal:
# mismo QML, mismos modelos de usuarios y sesiones, misma autenticación. Es la
# forma de iterar el diseño sin apagar nada.
#
# OJO: en modo prueba `sddm.canPowerOff` y compañía vienen a `false`, y la
# autenticación no llega a entrar de verdad. Para eso, el login real.
#
# Uso:
#   ./previsualizar.sh
set -euo pipefail

TEMA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GREETER="$(command -v sddm-greeter-qt6 || command -v sddm-greeter || true)"

if [ -z "$GREETER" ]; then
  echo "✗ no encuentro sddm-greeter-qt6 ni sddm-greeter" >&2
  exit 1
fi

exec "$GREETER" --test-mode --theme "$TEMA_DIR" "$@"
