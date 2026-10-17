#!/usr/bin/env bash
#
# sincronizar.sh — lleva los colores y el fondo de tu shell al greeter de SDDM.
#
# Lee `config/settings.json` de la shell y escribe en `configs/shell.conf`:
# el acento, la tinta (foreground), el apagado (muted), el fondo (background) y
# el wallpaper. Así el login y el escritorio son la MISMA paleta y no dos temas
# que se parecen, que es de lo que se quejaba el tema anterior.
#
# Se lee de `settings.json` y no del swaybg vivo porque aquí lo que importa es
# copiar una paleta, no comprobar qué hay en pantalla: los cuatro colores son
# siempre los últimos que la shell guardó.
#
# Uso:
#   ./sincronizar.sh                # sincroniza
#   ./sincronizar.sh --mostrar      # sólo enseña qué escribiría
#   ./sincronizar.sh --instalar     # sincronización automática (systemd de usuario)
#   ./sincronizar.sh --desinstalar  # la quita
set -uo pipefail

TEMA_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="$TEMA_DIR/configs/shell.conf"

# ── DÓNDE ESTÁ LA SHELL ──────────────────────────────────────────────────────
SHELL_DIR="${SHELL_DIR:-}"
if [ -z "$SHELL_DIR" ]; then
  for _c in "$HOME/.config/quickshell/shell" "$HOME/Shell"; do
    [ -f "$_c/config/settings.json" ] && { SHELL_DIR="$_c"; break; }
  done
fi
AJUSTES="${SHELL_DIR:+$SHELL_DIR/config/settings.json}"

MOSTRAR=0
INSTALAR=0
DESINSTALAR=0
while [ $# -gt 0 ]; do
  case "$1" in
    --mostrar)     MOSTRAR=1 ;;
    --instalar)    INSTALAR=1 ;;
    --desinstalar) DESINSTALAR=1 ;;
    -h|--help)     sed -n '3,22p' "$0" | sed 's/^# \{0,1\}//' | sed '/^$/d'; exit 0 ;;
    *) echo "opción desconocida: $1" >&2; exit 1 ;;
  esac
  shift
done

if [ -z "$AJUSTES" ] || [ ! -f "$AJUSTES" ]; then
  echo "✗ no encuentro el settings.json de la shell (SHELL_DIR=\"${SHELL_DIR:-}\")" >&2
  exit 1
fi

# ── LEER EL JSON DE LA SHELL ─────────────────────────────────────────────────
# Con python y no con grep: los valores son cadenas y un `#` o un `/` rompen una
# expresión regular sin que se note.
leer() {
  python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    d = json.load(f)
v = d.get(sys.argv[2], "")
print(v if v is not None else "")
' "$AJUSTES" "$1" 2>/dev/null || true
}

ACCENT="$(leer accent)"
FOREGROUND="$(leer foreground)"
MUTED="$(leer muted)"
BACKGROUND="$(leer background)"
WALLPAPER="$(leer wallpaper)"

# De fábrica, si la shell no tiene la clave.
ACCENT="${ACCENT:-#00daf0}"
FOREGROUND="${FOREGROUND:-#d7e5e7}"
MUTED="${MUTED:-#869395}"
BACKGROUND="${BACKGROUND:-#000000}"

if [ "$MOSTRAR" = 1 ]; then
  echo "shell:      $SHELL_DIR"
  echo "accent:     $ACCENT"
  echo "foreground: $FOREGROUND"
  echo "muted:      $MUTED"
  echo "background: $BACKGROUND"
  echo "wallpaper:  ${WALLPAPER:-(ninguno)}"
  echo "→ escribiría en $CONF"
  exit 0
fi

# ── ESCRIBIR LAS CLAVES EN [General] ─────────────────────────────────────────
# Se reescribe el fichero entero troceado en secciones: sólo se sustituye la
# línea cuya clave coincide DENTRO de la sección correcta, y una clave nueva se
# añade al final de SU sección y no al final del fichero. Con `sed` la clave
# nueva acababa debajo de la última sección, `config` no la encontraba —sin dar
# error— y el tema caía al valor de fábrica sin que nada lo delatara.
escribir() {
  local objetivo="$1"; shift
  python3 -c '
import sys
path, objetivo = sys.argv[1], sys.argv[2]
pares = dict(a.partition("=")[::2] for a in sys.argv[3:])

with open(path, encoding="utf-8") as f:
    lineas = f.readlines()

bloques = []
for l in lineas:
    s = l.strip()
    if s.startswith("[") and s.endswith("]"):
        bloques.append((s[1:-1], [l]))
    elif bloques:
        bloques[-1][1].append(l)
    else:
        bloques.append((None, [l]))

salida, hecho = [], set()
for nombre, cuerpo in bloques:
    dentro = (nombre == objetivo)
    nuevas = []
    for l in cuerpo:
        s = l.strip()
        if dentro and "=" in s and not s.startswith(";") and not s.startswith("#"):
            k = s.split("=", 1)[0].strip()
            if k in pares:
                nuevas.append("%s = %s\n" % (k, pares[k]))
                hecho.add(k)
                continue
        nuevas.append(l)
    if dentro:
        for k, v in pares.items():
            if k not in hecho:
                nuevas.append("%s = %s\n" % (k, v))
    salida.append((nombre, nuevas))

with open(path, "w", encoding="utf-8") as f:
    for _, cuerpo in salida:
        f.writelines(cuerpo)
' "$CONF" "$objetivo" "$@"
}

escribir General \
  "background=$BACKGROUND" \
  "foreground=$FOREGROUND" \
  "accent=$ACCENT" \
  "muted=$MUTED" \
  "wallpaper=$WALLPAPER"

echo "✓ sincronizado con la shell: accent $ACCENT, fondo ${WALLPAPER##*/}"

# ── SINCRONIZACIÓN AUTOMÁTICA ────────────────────────────────────────────────
# Un `.path` de systemd de usuario que observa `settings.json` y vuelve a lanzar
# este script cuando cambia. Es un aviso del propio fichero, así que no hay
# ningún proceso mirando en bucle.
UNIDAD="$HOME/.config/systemd/user"
if [ "$INSTALAR" = 1 ]; then
  mkdir -p "$UNIDAD"
  cat > "$UNIDAD/sddm-shell-sync.path" <<EOF
[Unit]
Description=Vigila settings.json de la shell para el tema de SDDM

[Path]
PathChanged=$AJUSTES

[Install]
WantedBy=default.target
EOF
  cat > "$UNIDAD/sddm-shell-sync.service" <<EOF
[Unit]
Description=Sincroniza el tema de SDDM con la shell

[Service]
Type=oneshot
ExecStart=$TEMA_DIR/sincronizar.sh
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now sddm-shell-sync.path
  echo "✓ sincronización automática activada (sddm-shell-sync.path)"
fi

if [ "$DESINSTALAR" = 1 ]; then
  systemctl --user disable --now sddm-shell-sync.path 2>/dev/null || true
  rm -f "$UNIDAD/sddm-shell-sync.path" "$UNIDAD/sddm-shell-sync.service"
  systemctl --user daemon-reload
  echo "✓ sincronización automática desactivada"
fi
