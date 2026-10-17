#!/usr/bin/env bash
# ============================================================================
#  foot-matugen.sh
#
#  Genera la paleta de foot (el bloque [colors-dark] de ~/.config/foot/foot.ini)
#  desde matugen, con la MISMA lógica que kitty (paleta-matugen.py): misma
#  equivalencia de colores, misma detección de fondos sin color.
#
#  OJO: foot NO relee la configuración en caliente. SIGUSR1/SIGUSR2 solo cambian
#  entre [colors-dark] y [colors-light], no recargan el fichero. Los cambios se
#  ven al abrir una terminal foot nueva (o al reiniciar el servidor foot).
#  Se deja igualmente preparado para que, al instalarlo, ya siga al fondo.
#
#  Para probar sin tocar lo real: FOOT_MATUGEN_OUT=/ruta/foot.ini
#  (y PALETA_SETTINGS=/ruta/settings.json para forzar otro fondo).
# ============================================================================
set -euo pipefail

dir="$(dirname "$(readlink -f "$0")")"
python3 "$dir/paleta-matugen.py" foot
