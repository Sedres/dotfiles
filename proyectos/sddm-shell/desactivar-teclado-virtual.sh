#!/usr/bin/env bash
#
# desactivar-teclado-virtual.sh — quita el teclado virtual del greeter de SDDM.
#
# El teclado NO lo pone el tema: lo enciende SDDM por configuración. En
# `/etc/sddm.conf.d/10-niri.conf` están las dos teclas que lo activan:
#
#   InputMethod=qtvirtualkeyboard
#   GreeterEnvironment=...,QT_IM_MODULE=qtvirtualkeyboard
#
# ── OJO CON LOS BACKUPS: SDDM LEE *TODOS* LOS ARCHIVOS DE /etc/sddm.conf.d ───
#
# No filtra por `*.conf`. Un `10-niri.conf.bak` dentro de esa carpeta se lee
# DESPUÉS del original (ordena por nombre) y vuelve a encender el teclado. Por
# eso este script guarda las copias en /var/backups/sddm, fuera de la carpeta,
# y además aparta cualquier resto (*.bak*, *~, .*.swp, #*#) que encuentre.
#
# Uso:
#   ./desactivar-teclado-virtual.sh        # pide sudo
# Para que se aplique ya (opcional):
#   sudo systemctl restart sddm
set -euo pipefail

CONF_DIR="/etc/sddm.conf.d"
CONF="$CONF_DIR/10-niri.conf"
BACKUP_DIR="/var/backups/sddm"

if [ "$(id -u)" -ne 0 ]; then
  echo "→ hacen falta permisos de root para editar $CONF_DIR"
  exec sudo "$0" "$@"
fi

mkdir -p "$BACKUP_DIR"

# 0) Aparta cualquier fichero que no sea `*.conf` (copias de este script, de un
#    editor, etc.). SDDM los leería igual y podrían reactivar lo que quitamos.
shopt -s nullglob
for f in "$CONF_DIR"/*.bak* "$CONF_DIR"/*~ "$CONF_DIR"/.*.swp "$CONF_DIR"/#*#; do
  mv -f "$f" "$BACKUP_DIR/$(basename "$f")"
  echo "→ apartado de la config (SDDM lo leería): $(basename "$f")"
done
shopt -u nullglob

if [ ! -f "$CONF" ]; then
  echo "no existe $CONF — ¿ya está quitado o usas otra config?" >&2
  exit 0
fi

# 1) Copia de seguridad EN $BACKUP_DIR, nunca dentro de la carpeta de config.
cp -a "$CONF" "$BACKUP_DIR/$(basename "$CONF").bak.$(date +%Y%m%d-%H%M%S)"

# 2) Fuera la línea que pide el teclado virtual (con o sin espacios).
sed -i -E '/^[[:space:]]*InputMethod[[:space:]]*=/d' "$CONF"

# 3) Fuera SOLO el `QT_IM_MODULE=qtvirtualkeyboard` de GreeterEnvironment,
#    respetando el resto de la lista (QML2_IMPORT_PATH, etc.).
sed -i -E \
  -e 's/,QT_IM_MODULE=qtvirtualkeyboard//g' \
  -e 's/(^|=)QT_IM_MODULE=qtvirtualkeyboard,?//g' \
  "$CONF"

echo "✓ desactivado. $CONF queda así:"
echo "────────────────────────────────────────"
cat "$CONF"
echo "────────────────────────────────────────"
echo
echo "Copias de seguridad en $BACKUP_DIR (fuera de la carpeta que lee SDDM)."
echo "Se aplica al próximo arranque del greeter (cerrar sesión o reiniciar)."
echo "Para forzarlo ahora:  sudo systemctl restart sddm"
