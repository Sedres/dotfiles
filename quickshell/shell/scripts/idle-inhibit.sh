#!/bin/sh
# idle-inhibit.sh on|off|state — mantiene la pantalla encendida.
# Usa systemd-inhibit (si está) o, si no, escribe un marcador que el usuario
# puede consultar. El inhibidor se mantiene vivo con `sleep infinity`.
RUNDIR="${XDG_RUNTIME_DIR:-/tmp}"
PIDFILE="$RUNDIR/idle-inhibit.pid"

case "${1:-state}" in
  on)
    if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
      echo "ya activo"; exit 0
    fi
    if command -v systemd-inhibit >/dev/null 2>&1; then
      systemd-inhibit --what=idle --who=quickshell --why="idle inhibitor" sleep infinity &
      echo $! > "$PIDFILE"
      echo "on"
    else
      echo "systemd-inhibit no disponible" >&2
      exit 1
    fi
    ;;
  off)
    if [ -f "$PIDFILE" ]; then
      kill "$(cat "$PIDFILE")" 2>/dev/null
      rm -f "$PIDFILE"
    fi
    echo "off"
    ;;
  state)
    if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
      echo "on"
    else
      echo "off"
    fi
    ;;
  *)
    echo "uso: idle-inhibit.sh on|off|state" >&2
    exit 1
    ;;
esac