#!/usr/bin/env bash
#
# arranque.sh — Copia la configuración del cargador de arranque a sistema/arranque/.
#
# /boot solo lo puede leer root, así que usa pkexec (te pedirá la contraseña en
# el diálogo de Polkit). Copia solo loader.conf y las entradas de systemd-boot.
# No copia los UKI ni los initramfs: se regeneran con `mkinitcpio -P`.
#
# Las entradas contienen el UUID del disco (root=UUID=…). Por eso instalar.sh no
# las aplica solas: son referencia para revisar en un disco nuevo.
set -euo pipefail

SISTEMA="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DESTINO="$SISTEMA/arranque"

rm -rf "$DESTINO"
mkdir -p "$DESTINO/entries"
pkexec cat /boot/loader/loader.conf > "$DESTINO/loader.conf"
for e in $(pkexec ls /boot/loader/entries/); do
  pkexec cat "/boot/loader/entries/$e" > "$DESTINO/entries/$e"
done
echo "✔ Arranque copiado en $DESTINO"
ls -la "$DESTINO" "$DESTINO/entries"

# Configuración de privilegios solo legible por root. Referencia, no se aplica
# sola: un sudoers mal copiado puede dejarte sin sudo.
RAIZ="$SISTEMA/etc-raiz"
rm -rf "$RAIZ"
mkdir -p "$RAIZ/sudoers.d" "$RAIZ/default"
pkexec cat /etc/sudoers > "$RAIZ/sudoers"
pkexec cat /etc/sudoers.d/00_sedres > "$RAIZ/sudoers.d/00_sedres"
pkexec cat /etc/default/useradd > "$RAIZ/default/useradd"
pkexec cat /etc/libaudit.conf > "$RAIZ/libaudit.conf"
echo "✔ Privilegios copiados en $RAIZ (referencia, no se aplican solos)"
