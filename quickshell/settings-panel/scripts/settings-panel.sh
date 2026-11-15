#!/usr/bin/env bash
# Abre/cierra el panel de ajustes (la ventana tiled de settings-panel).
#
# POR QUÉ ESTE SCRIPT Y NO UN `qs ... ipc call` DIRECTO EN EL KEYBIND:
# `qs -c <cfg> ipc call` en Quickshell 0.3.1 NO arranca la instancia, solo le
# habla a una que ya esté corriendo. Con el `spawn-at-startup` comentado (a
# propósito, por RAM), no hay ninguna, así que el keybind directo fallaba con
#   No running instances for ".../settings-panel/shell.qml"
# sin dar error visible en niri. Aquí se arranca en segundo plano si falta y se
# espera a que conteste el `ping` del IpcHandler antes de pedir el toggle.
#
# La primera vez tarda ~1s (arrancar el daemon); las siguientes, un instante
# (la instancia ya está viva y esto es solo un IPC).
#
#   settings-panel.sh toggle      abre/cierra   (lo que usa Mod+.)
#   settings-panel.sh openPanel   abre
#   settings-panel.sh closePanel  cierra

set -u

CFG="settings-panel"
ACCION="${1:-toggle}"

# ¿Contesta ya? `ipc call` es [target] [función], así que el sondeo va al
# handler "panel". `ping` no toca nada: solo confirma que el IpcHandler está
# levantado y que ya se puede pedir el toggle de verdad.
vivo() {
  qs -c "$CFG" ipc call panel ping >/dev/null 2>&1
}

# `show` está RESERVADO por Quickshell como función integrada del IpcHandler
# (opera sobre la ventana asociada al handler, y este cuelga de ShellRoot, que
# no es una ventana): la llamada no ejecutaba nada. Por eso el panel expone
# openPanel/closePanel. Se traducen aquí para no tener que aprenderlos de memoria.
case "$ACCION" in
  show)   ACCION="openPanel" ;;
  hide)   ACCION="closePanel" ;;
esac

case "$ACCION" in
  toggle|openPanel|closePanel) ;;
  *) echo "acción no permitida: $ACCION" >&2; exit 1 ;;
esac

if ! vivo; then
  # Sin instancia: la levantamos desacoplada. setsid para que no la mate el
  # grupo de procesos del keybind, y la salida a /dev/null porque si el QML
  # tiene un error solo se vería en el log de niri, que nobody mira.
  setsid qs -c "$CFG" >/dev/null 2>&1 &

  # Espera activa del ping. 3s es un techo generoso: si no contesta, el QML
  # está roto y no tiene sentido insistir (el siguiente toggle lo reintenta).
  for _ in $(seq 1 30); do
    vivo && break
    sleep 0.1
  done
fi

qs -c "$CFG" ipc call panel "$ACCION"
