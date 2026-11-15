#!/bin/sh
# bluenight.sh <kelvin> | off | state
# Wrapper que mantiene un daemon de bluenight vivo (niri suelta la rampa gamma
# cuando el cliente que la puso se desconecta, así que el filtro tiene que
# quedarse conectado — igual que gammastep/wlsunset):
#   bluenight.sh 3795   mata el daemon anterior y lanza uno nuevo a 3795 K
#   bluenight.sh off    mata el daemon; el compositor restaura el color normal
#   bluenight.sh state  imprime el kelvin aplicado si el daemon sigue vivo, u
#                       "off" — para que la shell refleje el estado real.
# El kelvin se persiste en un fichero de estado junto al PID; la shell lo lee
# al arrancar para mostrar el interruptor y la intensidad verdaderos.
DIR="$(dirname "$0")"
if [ -z "${XDG_RUNTIME_DIR:-}" ] || [ ! -d "$XDG_RUNTIME_DIR" ]; then
  echo "XDG_RUNTIME_DIR no válido o no definido" >&2
  exit 1
fi
RUNDIR="$XDG_RUNTIME_DIR"
umask 077
PIDFILE="$RUNDIR/bluenight.pid"
STATEFILE="$RUNDIR/bluenight.state"

stop() {
  if [ -f "$PIDFILE" ]; then
    kill "$(cat "$PIDFILE")" 2>/dev/null
    rm -f "$PIDFILE"
  fi
}

case "${1:-}" in
  off)
    stop
    rm -f "$STATEFILE"
    ;;
  state)
    # Estado real para la shell: kelvin si el daemon sigue vivo, si no "off".
    if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
      PID="$(cat "$PIDFILE")"
      if [ -f "$STATEFILE" ]; then
        cat "$STATEFILE"
      elif [ -r "/proc/$PID/cmdline" ]; then
        # Daemon anterior (sin fichero de estado): el kelvin es el último
        # argumento de su línea de comandos: "bluenight daemon <kelvin>".
        tr '\0' ' ' < "/proc/$PID/cmdline" | awk '{print $NF}'
      else
        echo off
      fi
    else
      echo off
    fi
    ;;
  *)
    [ -z "$1" ] && { echo "uso: bluenight.sh <kelvin> | off | state" >&2; exit 1; }
    stop
    "$DIR/bluenight" daemon "$1" &
    echo $! > "$PIDFILE"
    echo "$1" > "$STATEFILE"
    ;;
esac