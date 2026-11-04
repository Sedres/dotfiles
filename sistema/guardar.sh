#!/usr/bin/env bash
#
# guardar.sh — Refresca lo que NO vive en ~/.config y sube TODO el repo.
#
# El repo es ~/.config versionado EN VIVO: lo que edites en ~/.config ya está
# en el repo. Esta carpeta (`sistema/`) guarda lo que no cabe ahí:
#   - home/         dotfiles de ~ (.bashrc, .gitconfig, .icons/…)
#   - local-bin/    scripts de ~/.local/bin (temas y capturas; sin binarios)
#   - applications/ .desktop propios de ~/.local/share/applications
#   - etc/          snapshots de /etc (SDDM, cmdline, mkinitcpio, hooks)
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

# ── etc/ : snapshots de referencia de /etc ───────────────────────────────────
mkdir -p "$SISTEMA/etc/sddm.conf.d" "$SISTEMA/etc/kernel" "$SISTEMA/etc/pacman.d/hooks"
[ -d /etc/sddm.conf.d ] && cp -a /etc/sddm.conf.d/. "$SISTEMA/etc/sddm.conf.d/" || true
[ -r /etc/kernel/cmdline ] && cp -a /etc/kernel/cmdline "$SISTEMA/etc/kernel/cmdline" || true
[ -r /etc/mkinitcpio.conf ] && cp -a /etc/mkinitcpio.conf "$SISTEMA/etc/mkinitcpio.conf" || true
[ -r /etc/pacman.d/hooks/launcher-refresh.hook ] && \
  cp -a /etc/pacman.d/hooks/launcher-refresh.hook "$SISTEMA/etc/pacman.d/hooks/" || true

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
