#!/usr/bin/env bash
#
# guardar.sh — Refresca lo que NO vive en ~/.config y sube TODO el repo.
#
# El repo es ~/.config versionado EN VIVO: lo que edites en ~/.config ya está
# en el repo. Esta carpeta (`sistema/`) guarda lo que no cabe ahí:
#   - home/         dotfiles de ~ (.bashrc, .gitconfig, .icons/…)
#   - local-bin/    scripts de ~/.local/bin (temas y capturas; sin binarios)
#   - applications/ .desktop propios de ~/.local/share/applications
#   - icons/        tema de iconos derivado
#   - etc/          configuración de /etc (SIN secretos, ver lista abajo)
#   - paquetes/     paquetes instalados explícitamente (oficiales y AUR)
#   - servicios/    unidades de systemd habilitadas (sistema y usuario)
#
# Uso:
#   ./guardar.sh                -> refresca, commit con fecha y push
#   ./guardar.sh "Descripción"  -> commit con tu descripción + fecha
#   ./guardar.sh --solo-copiar  -> refresca sin commit ni push
set -euo pipefail

SISTEMA="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SISTEMA/.." && pwd)"   # = ~/.config

# ── home/ : dotfiles de ~ ────────────────────────────────────────────────────
HOME_FILES=(.bashrc .bash_profile .bash_logout .gitconfig .npmrc .face.icon .nvidia-settings-rc)
mkdir -p "$SISTEMA/home"
for f in "${HOME_FILES[@]}"; do
  [ -e "$HOME/$f" ] && cp -a "$HOME/$f" "$SISTEMA/home/$f" || true
done
if [ -d "$HOME/.icons" ]; then
  rm -rf "$SISTEMA/home/.icons"
  cp -a "$HOME/.icons" "$SISTEMA/home/.icons"
fi

# ── local-bin/ : scripts de ~/.local/bin (sin binarios ni enlaces) ───────────
# Los binarios (artcraft-launcher, matugen, starship) y los symlinks (npm, npx)
# NO se versionan: son programas, no configuración.
rm -rf "$SISTEMA/local-bin"
mkdir -p "$SISTEMA/local-bin"
for f in "$HOME"/.local/bin/*; do
  [ -e "$f" ] || continue
  b="$(basename "$f")"
  [ -L "$f" ] && continue
  [ -d "$f" ] && continue
  case "$b" in
    artcraft-launcher|gh|matugen|starship) continue ;;
  esac
  cp -a "$f" "$SISTEMA/local-bin/$b"
done

# ── applications/ : .desktop propios ─────────────────────────────────────────
rm -rf "$SISTEMA/applications"
mkdir -p "$SISTEMA/applications"
for f in "$HOME"/.local/share/applications/ai.storyteller.*.desktop \
         "$HOME"/.local/share/applications/claude-code-url-handler.desktop \
         "$HOME"/.local/share/applications/code.desktop; do
  [ -f "$f" ] && cp -a "$f" "$SISTEMA/applications/" || true
done

# ── icons/ : tema de iconos derivado (Papirus recoloreado para Thunar) ───────
rm -rf "$SISTEMA/icons/Papirus-Uniform"
if [ -d "$HOME/.local/share/icons/Papirus-Uniform" ]; then
  cp -a "$HOME/.local/share/icons/Papirus-Uniform" "$SISTEMA/icons/Papirus-Uniform"
fi

# ── plymouth-temas/ : temas de arranque instalados a mano (no son de paquete)
rm -rf "$SISTEMA/plymouth-temas"
mkdir -p "$SISTEMA/plymouth-temas"
if [ -d /usr/share/plymouth/themes/bgrt-clean ]; then
  cp -a /usr/share/plymouth/themes/bgrt-clean "$SISTEMA/plymouth-temas/"
fi

# ── etc/ : configuración de /etc, SIN secretos ───────────────────────────────
# Excluido a propósito: NetworkManager/system-connections (contraseñas Wi-Fi),
# shadow/gshadow, crypttab, pacman.d/gnupg (claves), polkit y credstore*.
# cp --parents conserva la ruta relativa dentro de sistema/etc/.
rm -rf "$SISTEMA/etc"
ETC_ITEMS=(
  fstab hostname locale.conf locale.gen vconsole.conf environment
  pacman.conf makepkg.conf paru.conf nanorc
  auto-cpufreq.conf intel-undervolt.conf
  mkinitcpio.conf mkinitcpio.conf.d makepkg.conf.d
  modprobe.d modules-load.d sysctl.d udev/rules.d
  pacman.d/mirrorlist pacman.d/cachyos-mirrorlist pacman.d/hooks
  NetworkManager/NetworkManager.conf NetworkManager/conf.d
  conf.d default/pcscd default/sndiod
  X11/xorg.conf.d X11/xinit
  sddm.conf.d kernel/cmdline
  systemd/system/cpu-power-limit.service systemd/system/gpu-clock-limit.service
  plymouth/plymouthd.conf
  mkinitcpio.d/linux.preset mkinitcpio.d/linux-cachyos.preset
  systemd/zram-generator.conf
  udev/hwdb.d/99-msi-color-key.hwdb
  subuid subgid shells
)
for item in "${ETC_ITEMS[@]}"; do
  [ -e "/etc/$item" ] && cp -a --parents "/etc/$item" "$SISTEMA/" || true
done
mkdir -p "$SISTEMA/etc"
readlink /etc/localtime > "$SISTEMA/etc/localtime.txt" 2>/dev/null || true

# ── paquetes/ : lo instalado explícitamente (sin dependencias) ───────────────
mkdir -p "$SISTEMA/paquetes"
pacman -Qqen > "$SISTEMA/paquetes/oficiales.txt"
pacman -Qqem > "$SISTEMA/paquetes/aur.txt" 2>/dev/null || true

# ── servicios/ : unidades habilitadas ────────────────────────────────────────
mkdir -p "$SISTEMA/servicios"
systemctl list-unit-files --state=enabled --no-legend --no-pager | awk '{print $1}' > "$SISTEMA/servicios/sistema.txt"
systemctl --user list-unit-files --state=enabled --no-legend --no-pager | awk '{print $1}' > "$SISTEMA/servicios/usuario.txt"

if [ "${1:-}" = "--solo-copiar" ]; then
  echo "✔ Refrescado $SISTEMA (sin commit)."
  exit 0
fi

# ── commit + push de TODO ~/.config ─────────────────────────────────────────
cd "$REPO"
if git diff --quiet && git diff --cached --quiet && [ -z "$(git ls-files --others --exclude-standard)" ]; then
  echo "Nada que guardar. Todo está al día."
  exit 0
fi

FECHA="$(date '+%Y-%m-%d %H:%M:%S')"
if [ "$#" -ge 1 ]; then MENSAJE="$* (${FECHA})"; else MENSAJE="Guardado automático ${FECHA}"; fi

git add -A
git commit -m "$MENSAJE"
echo "✔ Guardado:"; git log --oneline -1

if git remote | grep -q .; then
  if git push -q 2>/dev/null; then
    echo "✔ Subido al remoto"
  else
    echo "⚠ No se pudo subir (revisa conexión o credenciales). Los cambios están a salvo en local."
  fi
fi
