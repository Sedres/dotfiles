#!/usr/bin/env bash
# boot-sync.sh — tu fondo y tu acento en el arranque (Plymouth, tema `shell`).
#
# Regenera los dos PNG del tema desde `~/.config/quickshell/shell/config/
# settings.json` (lo escriba matugen por el fondo o lo elijas a mano: da igual
# de dónde salga, aquí se lee el valor final, igual que el SDDM):
#   wallpaper.jpg  fondo a 1920x1080 con el velo negro del 22% (el del lock)
#   spinner.png    arco de acento de 128 px (lo gira shell.script)
#
# El tema va DENTRO del initramfs/UKI, así que cambiar imágenes exige
# reconstruir (`sudo mkinitcpio -P`). El modo --auto lo intenta sin contraseña
# (sudo -n); si pide clave, te avisa y lo dejas aplicado con `sudo mkinitcpio -P`.
#
# Uso:
#   ./boot-sync.sh                # regenera (y reconstruye si hay sudo sin clave)
#   ./boot-sync.sh --mostrar      # sólo enseña qué haría
#   ./boot-sync.sh --instalar     # además lo mantiene solo (como el SDDM)
#   ./boot-sync.sh --desinstalar  # quita el modo automático
#   ./boot-sync.sh --auto         # lo llama systemd, no tú
set -uo pipefail

PROYECTO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AJUSTES="$HOME/.config/quickshell/shell/config/settings.json"
ESTADO="$PROYECTO/.ultimo-sync"
UNIDAD="$HOME/.config/systemd/user"
FONDO="$PROYECTO/wallpaper.jpg"
ARCO="$PROYECTO/spinner.png"

leer() {
  python3 -c '
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        print(json.load(f).get(sys.argv[2], ""))
except Exception:
    print("")
' "$AJUSTES" "$1" 2>/dev/null || true
}

dibujar_arco() {
  local acento="$1"
  magick -size 128x128 xc:none -stroke "$acento" -strokewidth 7 -fill none \
    -draw "arc 10,10 118,118 15,315" "png32:$ARCO"
}

dibujar_fondo() {
  local src="$1"
  magick "$src" -resize '1920x1080^' -gravity center -extent 1920x1080 \
    -fill black -colorize 22 -quality 85 "jpg:$FONDO"
}

MODO="${1:-}"
case "$MODO" in
  --instalar)
    mkdir -p "$UNIDAD"
    cat > "$UNIDAD/plymouth-shell-sync.path" <<EOF
[Unit]
Description=Vigila settings.json de la shell para el arranque (Plymouth)

[Path]
PathChanged=$AJUSTES

[Install]
WantedBy=default.target
EOF
    cat > "$UNIDAD/plymouth-shell-sync.service" <<EOF
[Unit]
Description=Regenera el tema de arranque con fondo y acento de la shell

[Service]
Type=oneshot
ExecStart=$PROYECTO/boot-sync.sh --auto
EOF
    systemctl --user daemon-reload
    systemctl --user enable --now plymouth-shell-sync.path
    echo "✓ arranque automático activado (plymouth-shell-sync.path)"
    echo "  Cambia de fondo o de acento y el boot te seguirá."
    echo "  Para reconstruir sin contraseña: sudo mkinitcpio -P con NOPASSWD"
    echo "  (visudo: sedres ALL=(ALL) NOPASSWD: /usr/bin/mkinitcpio -P)."
    ;;
  --desinstalar)
    systemctl --user disable --now plymouth-shell-sync.path 2>/dev/null || true
    rm -f "$UNIDAD/plymouth-shell-sync.path" "$UNIDAD/plymouth-shell-sync.service"
    systemctl --user daemon-reload
    echo "✓ arranque automático desactivado"
    ;;
  --mostrar)
    echo "accent:    $(leer accent)"
    echo "wallpaper: $(leer wallpaper)"
    echo "→ generaría $FONDO y $ARCO"
    ;;
  --auto)
    # Lo dispara systemd al cambiar settings.json. La mayoría de escrituras no
    # cambian ni fondo ni acento: si coincide con lo horneado, salir.
    ACENTO="$(leer accent)"
    ACENTO="${ACENTO:-#6fc2ff}"
    FONDO_SRC="$(leer wallpaper)"
    CLAVE="$ACENTO|$FONDO_SRC"
    if [[ -f "$ESTADO" && "$(cat "$ESTADO")" == "$CLAVE" ]]; then
      exit 0
    fi
    # Como el del msi-ring: reinstala entero (recopia los PNG y reconstruye),
    # que el UKI solo se entera así. Sin sudo sin clave avisa y lo dejas
    # aplicado con `sudo bash ~/plymouth-shell/instalar.sh`.
    if sudo -n bash "$PROYECTO/instalar.sh" >/tmp/plymouth-shell-auto.log 2>&1; then
      exit 0
    fi
    echo "fondo y acento dibujados; falta copiar y reconstruir (sudo)"
    ;;
  *)
    ACENTO="$(leer accent)"
    ACENTO="${ACENTO:-#6fc2ff}"
    FONDO_SRC="$(leer wallpaper)"
    dibujar_arco "$ACENTO"
    if [[ -n "$FONDO_SRC" && -f "$FONDO_SRC" ]]; then
      dibujar_fondo "$FONDO_SRC"
    else
      echo "  (sin wallpaper en settings.json: se queda el fondo anterior)" >&2
    fi
    echo "$ACENTO|$FONDO_SRC" > "$ESTADO"
    echo "✓ fondo y arco en $ACENTO"
    echo "  Aplica con: sudo mkinitcpio -P"
    ;;
esac
