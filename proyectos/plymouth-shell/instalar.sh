#!/usr/bin/env bash
# instalar.sh — instala el tema de arranque `shell` (fondo + acento de tu shell).
#
# El entorno ya está preparado (hook plymouth, quiet splash, sin splash de Arch,
# ShowDelay=0, menú oculto — lo dejó el tema msi-ring). Aquí solo:
#   1. Copia el tema a /usr/share/plymouth/themes/shell.
#   2. Lo fija por defecto y regenera el UKI (mkinitcpio -P).
#   3. Guarda qué fondo+acento quedó horneado (lo usa el modo --auto).
#
# Uso:
#   ./boot-sync.sh --mostrar   # comprueba qué fondo y acento usará
#   sudo bash ./instalar.sh    # instala + reconstruye
#   ./boot-sync.sh --instalar  # lo mantiene solo (sin sudo)
#   sudo reboot                # a verlo
set -euo pipefail

PROYECTO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="/usr/share/plymouth/themes/shell"

if [[ $EUID -ne 0 ]]; then
  echo "Ejecuta como root:  sudo bash $PROYECTO/instalar.sh" >&2
  exit 1
fi

# Casa del usuario real (con sudo, $HOME es /root y settings.json no está ahí).
USUARIO="${SUDO_USER:-}"
if [[ -n "$USUARIO" ]]; then HOGAR="$(getent passwd "$USUARIO" | cut -d: -f6)"
else HOGAR="$HOME"; fi

echo "==> 1/3 regenerar imágenes con el fondo y acento actuales"
sudo -u "${USUARIO:-root}" bash "$PROYECTO/boot-sync.sh"
test -s "$PROYECTO/wallpaper.jpg" || { echo "    ✗ sin wallpaper.jpg; revisa tu fondo" >&2; exit 1; }
test -s "$PROYECTO/spinner.png" || { echo "    ✗ sin spinner.png" >&2; exit 1; }

echo "==> 2/3 copiar tema a $DEST"
mkdir -p "$DEST"
cp -v "$PROYECTO/shell.plymouth" "$PROYECTO/shell.script" \
      "$PROYECTO/wallpaper.jpg" "$PROYECTO/spinner.png" "$DEST/"
chmod 644 "$DEST"/*

echo "==> 3/3 tema por defecto + regenerar UKI"
plymouth-set-default-theme shell
mkinitcpio -P

echo
echo "Hecho. Reinicia para verlo: fondo oscurecido + arco de acento."
echo "Si cambias de fondo o de acento, el .path lo regenera solo;"
echo "si te pide clave, aplica con: sudo mkinitcpio -P"
echo "(vuelta atrás: sudo plymouth-set-default-theme -R msi-ring)"
