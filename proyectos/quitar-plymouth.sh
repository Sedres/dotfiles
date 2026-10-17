#!/usr/bin/env bash
# Quita Plymouth POR COMPLETO del arranque (Arch + systemd-boot + UKI).
#
# CONTEXTO (2026-10-12, FINAL): Plymouth está quitado. Se probó a fondo el relevo
# canónico (deactivate antes de SDDM) y no funcionó: la unidad `Before=sddm` sin
# las dependencias de sddm corría ~3 s antes de X y destapaba el logo. Se decidió
# dejar un arranque mudo y limpio SIN Plymouth: firmware -> consola negra (quiet)
# -> SDDM. Ver el detalle del intento en arranque-sin-logo.sh. Este script queda
# para volver a quitarlo si alguna vez se reinstala.
#
# Uso:
#   sudo bash ~/.config/proyectos/quitar-plymouth.sh               # quitar
#   sudo bash ~/.config/proyectos/quitar-plymouth.sh --reinstalar   # dejarlo listo para reusar
#
# `quitar` (idempotente) hace:
#   1) quita el hook `plymouth` de /etc/mkinitcpio.conf      (con copia .bak)
#   2) quita `splash` de /etc/kernel/cmdline                 (con copia .bak)
#   3) rehornea el initramfs/UKI                             (mkinitcpio -P)
#   4) desinstala el paquete `plymouth`                      (pacman -Rns)
#   5) desactiva el vigilante de usuario plymouth-shell-sync.path
#
# `--reinstalar` (tras `sudo pacman -S plymouth`) hace:
#   1) vuelve a poner el hook `plymouth` justo tras `udev`
#   2) vuelve a poner `splash` en la cmdline
#   3) rehornea el initramfs/UKI
#   (el tema se activa luego con instalar-plymouth.sh)
set -euo pipefail

MK="/etc/mkinitcpio.conf"
CMD="/etc/kernel/cmdline"
TS="$(date +%Y%m%d-%H%M%S)"
ACCION="${1:-quitar}"

if [[ $EUID -ne 0 ]]; then
  echo "Necesita sudo:  sudo bash $0 [quitar|--reinstalar]" >&2
  exit 1
fi

backup() { cp -a "$1" "$1.bak.$TS"; }

desactivar_vigilante_usuario() {
  local u="${SUDO_USER:-}"
  [[ -n "$u" ]] || return 0
  sudo -u "$u" XDG_RUNTIME_DIR="/run/user/$(id -u "$u")" \
    systemctl --user disable --now plymouth-shell-sync.path 2>/dev/null || true
}

case "$ACCION" in
  quitar)
    backup "$MK"; backup "$CMD"
    sed -i 's/^HOOKS=(base udev plymouth /HOOKS=(base udev /' "$MK"
    sed -i 's/ splash / /' "$CMD"
    mkinitcpio -P
    if pacman -Q plymouth >/dev/null 2>&1; then
      pacman -Rns --noconfirm plymouth
    fi
    desactivar_vigilante_usuario
    echo "✔ Plymouth quitado por completo."
    echo "  El arranque ahora va directo: firmware -> consola (quiet) -> SDDM."
    echo "  Para ver el log del arranque, quita 'quiet loglevel=3' de $CMD."
    ;;

  --reinstalar|reinstalar)
    [[ -f "$MK" && -f "$CMD" ]] || { echo "✗ Falta $MK o $CMD" >&2; exit 1; }
    backup "$MK"; backup "$CMD"
    grep -qE '^HOOKS=\(.*[[:space:](]plymouth([[:space:])]|$)' "$MK" || \
      sed -i 's/^HOOKS=(base udev /HOOKS=(base udev plymouth /' "$MK"
    grep -qw splash "$CMD" || sed -i 's/\(rootfstype=ext4[[:space:]]\)quiet/\1splash quiet/' "$CMD"
    mkinitcpio -P
    echo "✔ Plymouth reincorporado al arranque."
    echo "  Activa un tema con:  sudo bash ~/.config/proyectos/instalar-plymouth.sh <tema>"
    ;;

  *) echo "Uso:  sudo bash $0 [quitar|--reinstalar]" >&2; exit 1 ;;
esac
