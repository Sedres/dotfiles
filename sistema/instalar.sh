#!/usr/bin/env bash
#
# instalar.sh — Restaura la configuración de WolfArch en una instalación limpia.
#
# Uso (desde la carpeta sistema/ del repo):
#   ./instalar.sh --simular   muestra lo que haría, sin tocar nada
#   ./instalar.sh             pide confirmación y lo aplica
#
# Antes de ejecutarlo (no lo hace el script):
#   1. Arch instalado, con tu usuario (no root) y conexión a internet.
#   2. Repos [cachyos] en /etc/pacman.conf y cachyos-keyring instalado
#      (la lista de paquetes oficiales incluye paquetes de cachyos).
#
# No aplica automáticamente: fstab, kernel/cmdline, pacman.conf y mirrorlists
# (dependen del disco o del hardware) ni credenciales (gh, opencode/secrets,
# kdeconnect). Quedan en sistema/etc/ para revisarlos a mano.
set -euo pipefail

SISTEMA="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_URL="https://github.com/Sedres/dotfiles.git"
CONFIG="$HOME/.config"
FECHA="$(date '+%Y%m%d-%H%M%S')"
SIMULAR=0
[ "${1:-}" = "--simular" ] && SIMULAR=1

EXCLUIDOS=(fstab kernel/cmdline pacman.conf pacman.d/mirrorlist pacman.d/cachyos-mirrorlist hostname localtime.txt)

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m!! %s\033[0m\n' "$*"; }
ejecutar() {
  if [ "$SIMULAR" -eq 1 ]; then echo "  [simular] $*"; else "$@"; fi
}

esta_excluido() {
  local e
  for e in "${EXCLUIDOS[@]}"; do
    [ "$1" = "$e" ] && return 0
  done
  return 1
}

# copiar <origen> <destino> <raiz 0|1>
# No toca el destino si ya es idéntico. Si difiere, lo guarda como .bak-FECHA.
copiar() {
  local origen="$1" destino="$2" raiz="$3" cmd=()
  [ "$raiz" = 1 ] && cmd=(sudo)
  if [ -e "$destino" ] && cmp -s "$origen" "$destino"; then
    return 0
  fi
  if [ -e "$destino" ]; then
    ejecutar "${cmd[@]}" cp -a "$destino" "$destino.bak-$FECHA"
  fi
  ejecutar "${cmd[@]}" mkdir -p "$(dirname "$destino")"
  ejecutar "${cmd[@]}" cp -a "$origen" "$destino"
}

paso_base() {
  log "Herramientas base y paru"
  ejecutar sudo pacman -S --needed --noconfirm base-devel git
  if command -v paru >/dev/null 2>&1; then
    echo "  paru ya instalado"
    return
  fi
  local tmp
  tmp="$(mktemp -d)"
  ejecutar git clone https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin"
  ejecutar bash -c "cd '$tmp/paru-bin' && makepkg -si --noconfirm"
}

paso_paquetes() {
  log "Actualizar sistema e instalar paquetes oficiales y AUR"
  ejecutar sudo pacman -Syu
  mapfile -t OFICIALES < "$SISTEMA/paquetes/oficiales.txt"
  if [ "${#OFICIALES[@]}" -gt 0 ]; then
    ejecutar sudo pacman -S --needed "${OFICIALES[@]}"
  fi
  mapfile -t AUR < "$SISTEMA/paquetes/aur.txt"
  if [ "${#AUR[@]}" -gt 0 ]; then
    ejecutar paru -S --needed "${AUR[@]}"
  fi
}

paso_etc() {
  log "Configuración de /etc"
  while IFS= read -r -d '' f; do
    rel="${f#"$SISTEMA/etc/"}"
    if esta_excluido "$rel"; then
      warn "no aplicado automáticamente: /etc/$rel (revísalo a mano)"
      continue
    fi
    copiar "$f" "/etc/$rel" 1
  done < <(find "$SISTEMA/etc" -type f -print0)
  ejecutar sudo systemd-hwdb update
  ejecutar sudo udevadm control --reload
}

paso_servicios() {
  log "Servicios habilitados"
  ejecutar sudo systemctl daemon-reload
  while read -r u; do
    [ -n "$u" ] || continue
    case "$u" in
      *@.*) continue ;;
    esac
    ejecutar sudo systemctl enable "$u" || warn "no se pudo habilitar $u"
  done < "$SISTEMA/servicios/sistema.txt"
  while read -r u; do
    [ -n "$u" ] || continue
    ejecutar systemctl --user enable "$u" || warn "no se pudo habilitar (usuario) $u"
  done < "$SISTEMA/servicios/usuario.txt"
}

paso_home() {
  log "Dotfiles de ~"
  while IFS= read -r -d '' f; do
    b="$(basename "$f")"
    if [ -d "$f" ]; then
      ejecutar cp -a "$f" "$HOME/"
    else
      copiar "$f" "$HOME/$b" 0
    fi
  done < <(find "$SISTEMA/home" -mindepth 1 -maxdepth 1 -print0)
}

paso_usuario() {
  log "Scripts, .desktop e iconos de usuario"
  ejecutar mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications" "$HOME/.local/share/icons"
  for f in "$SISTEMA"/local-bin/*; do
    if [ -e "$f" ]; then copiar "$f" "$HOME/.local/bin/$(basename "$f")" 0; fi
  done
  for f in "$SISTEMA"/applications/*; do
    if [ -e "$f" ]; then copiar "$f" "$HOME/.local/share/applications/$(basename "$f")" 0; fi
  done
  if [ -d "$SISTEMA/icons/Papirus-Uniform" ]; then
    ejecutar cp -a "$SISTEMA/icons/Papirus-Uniform" "$HOME/.local/share/icons/"
  fi
}

paso_config() {
  log "Repositorio ~/.config"
  if [ -d "$CONFIG/.git" ]; then
    echo "  ~/.config ya es un repositorio: se actualiza"
    ejecutar git -C "$CONFIG" pull --ff-only
    return
  fi
  if [ -d "$CONFIG" ] && [ -n "$(ls -A "$CONFIG" 2>/dev/null)" ]; then
    local copia="$HOME/config-antes-de-instalar-$FECHA.tar.gz"
    warn "~/.config existe: copia de seguridad en $copia (sin credenciales ni cachés de apps)"
    ejecutar tar -czf "$copia" -C "$CONFIG" \
      --exclude='./gh' --exclude='./pulse' --exclude='./opencode/secrets' \
      --exclude='./kdeconnect' --exclude='./google-chrome' --exclude='./vesktop' \
      --exclude='./discord' --exclude='./mozilla' --exclude='./Code/Cache*' \
      --exclude='./Code/CachedData' --exclude='./Code/User/workspaceStorage' \
      --exclude='*/cache' --exclude='*/Cache' .
  fi
  ejecutar mkdir -p "$CONFIG"
  ejecutar git -C "$CONFIG" init -q
  ejecutar git -C "$CONFIG" remote remove origin 2>/dev/null || true
  ejecutar git -C "$CONFIG" remote add origin "$REPO_URL"
  ejecutar git -C "$CONFIG" fetch -q origin
  ejecutar git -C "$CONFIG" checkout -f -B main origin/main
}

paso_temas() {
  log "Temas de arranque (Plymouth) y de login (SDDM)"
  if [ -d "$SISTEMA/plymouth-temas/bgrt-clean" ]; then
    if [ -d /usr/share/plymouth/themes/bgrt-clean ]; then
      echo "  bgrt-clean ya existe en /usr/share/plymouth/themes"
    else
      ejecutar sudo cp -a "$SISTEMA/plymouth-temas/bgrt-clean" /usr/share/plymouth/themes/
    fi
  fi
  if [ -f "$CONFIG/proyectos/sddm-shell/instalar.sh" ]; then
    ejecutar bash "$CONFIG/proyectos/sddm-shell/instalar.sh"
  else
    warn "no encuentro proyectos/sddm-shell/instalar.sh: el tema de SDDM no se instala"
  fi
  if [ -f "$CONFIG/proyectos/plymouth-shell/instalar.sh" ]; then
    ejecutar sudo bash "$CONFIG/proyectos/plymouth-shell/instalar.sh"
  else
    warn "no encuentro proyectos/plymouth-shell/instalar.sh: el tema shell de Plymouth no se instala"
  fi
  ejecutar sudo mkinitcpio -P
}

main() {
  if [ "$(id -u)" -eq 0 ]; then
    echo "No ejecutes este script como root. Usa tu usuario; pedirá sudo cuando haga falta."
    exit 1
  fi
  if [ ! -f /etc/arch-release ]; then
    echo "Este script es para Arch Linux."
    exit 1
  fi
  if [ ! -d "$SISTEMA/paquetes" ]; then
    echo "No encuentro $SISTEMA/paquetes. Ejecuta el script desde la carpeta sistema/ del repo."
    exit 1
  fi
  if [ "$SIMULAR" -eq 0 ]; then
    read -r -p "¿Aplicar la configuración en este equipo? [s/N] " r
    case "$r" in
      s|S) ;;
      *) echo "Cancelado."; exit 0 ;;
    esac
  else
    echo "Modo simulación: no se cambia nada."
  fi

  paso_base
  paso_paquetes
  paso_etc
  paso_servicios
  paso_home
  paso_usuario
  paso_config
  paso_temas

  log "Listo. Pasos manuales pendientes"
  cat <<EOF
  - Credenciales: 'gh auth login', y restaura opencode/secrets/ desde tu gestor de contraseñas.
  - fstab, kernel/cmdline y mirrorlists: revísalos en sistema/etc/ y ajusta los UUID del disco nuevo.
  - Cargador de arranque: sistema/arranque/ tiene loader.conf y entradas (con el UUID del disco
    original). No se aplican solas; compáralas con /boot/loader en el equipo nuevo.
  - kdeconnect: vuelve a emparejar el móvil.
  - Reinicia el equipo para aplicar drivers, servicios y temas de arranque.
EOF
}

main "$@"
