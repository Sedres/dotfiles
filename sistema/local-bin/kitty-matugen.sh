#!/usr/bin/env bash
# ============================================================================
#  kitty-matugen.sh
#
#  Genera ~/.config/kitty/theme.conf desde matugen para que la terminal siga al
#  fondo como el resto del escritorio, en vez de quedarse con la paleta fija de
#  iNiR. Toda la lógica de color está en paleta-matugen.py (que comparte con
#  foot y con la paleta del prompt); aquí solo se le pide el formato kitty y se
#  recarga la ventana.
#
#  kitty SÍ relee su configuración al recibir SIGUSR1, así que el cambio se ve
#  al instante en las ventanas abiertas.
#
#  Para probar sin tocar lo real: KITTY_MATUGEN_OUT=/ruta/theme.conf
#  (y PALETA_SETTINGS=/ruta/settings.json para forzar otro fondo).
# ============================================================================
set -euo pipefail

dir="$(dirname "$(readlink -f "$0")")"
python3 "$dir/paleta-matugen.py" kitty

# kitty recarga su config al recibir SIGUSR1; si no hay ninguna abierta, da igual.
pkill -USR1 -x kitty 2>/dev/null || true
