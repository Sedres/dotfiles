#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# ESTADO FINAL (2026-10-12): Plymouth está QUITADO del sistema (ver
# quitar-plymouth.sh) y este handoff está REVERTIDO. El script queda como
# referencia por si algún día se reintenta.
#
# POR QUÉ FALLÓ EL HANDOFF (medido en el arranque de las 03:32):
#   `plymouth-deactivate.service` llevaba `Before=display-manager.service` pero
#   NINGUNA de las dependencias de sddm (`After=sysinit.target basic.target
#   systemd-user-sessions.service ...`). En systemd, `Before=X` solo ordena
#   respecto a X: NO retrasa la unidad hasta ese instante. Con tan pocas
#   dependencias, el `deactivate` corrió a los 6,44 s (justo tras arrancar
#   Plymouth), ~3 s antes de que X estuviera listo → destapó el framebuffer y
#   reapareció el logo. Para que corriera "justo antes de SDDM" habría que darle
#   las MISMAS dependencias que sddm.service, o meterlo como `ExecStartPre` de
#   sddm.
#
# NOTA: el primer intento que "no dio buen resultado" tampoco fue válido (llevaba
# `systemd.unit=multi-user.target` → SDDM nunca arrancó). Aquello no invalidó el
# handoff, pero este segundo intento sí lo hizo, por el motivo de arriba.
# ─────────────────────────────────────────────────────────────────────────────
# Relevo (handoff) entre el splash de Plymouth y SDDM, sin hueco con el logo.
#
# SÍNTOMA: la animación de Plymouth se cortaba ~1,7 s antes de aparecer SDDM y
# en ese hueco reaparecía el logo de la UEFI/MSI.
#
# POR QUÉ (medido en el journal + docs):
#   1) `plymouth-quit.service` corre ANTES que SDDM (el `sddm.service` de serie
#      es `After=plymouth-quit.service`), así que Plymouth se cerraba ~1,7 s
#      antes de que X estuviera listo.
#   2) El kernel de Arch lleva CONFIG_FRAMEBUFFER_CONSOLE_DEFERRED_TAKEOVER=y y
#      CONFIG_ACPI_BGRT=y: al irse Plymouth, `fbcon` toma la consola y el
#      firmware vuelve a pintar su logo (BGRT). El ArchWiki (Silent boot) lo
#      confirma: el logo del firmware NO se puede desactivar sin recompilar el
#      kernel, solo taparlo hasta que otra cosa pinte encima.
#   Matiz medido: con Plymouth vivo, `fbcon` difiere el takeover hasta que
#   Plymouth suelta la consola; el logo aparece justo en ese instante. Si la VT
#   que toma fbcon está en modo gráfico (X/conpositor), el takeover NO pinta nada
#   visible → de ahí que el `quit` se haga tarde, con el greeter ya pintado.
#
# EL MECANISMO CANÓNICO (el que usa GDM; la wiki de Arch dice que solo GDM lo
# trae "out of the box"):
#   El gestor de pantalla:
#     a) entra en conflicto con `plymouth-quit(.service)`/`plymouth-quit-wait`
#        para que Plymouth NO se cierre al llegar a multi-user;
#     b) llama a `plymouth deactivate` justo ANTES de arrancar el servidor
#        gráfico: suelta el dispositivo (DRM master) CONSERVANDO la última
#        imagen, de modo que X pueda tomar el control sin que se destape nada;
#     c) cierra Plymouth (`plymouth quit`) cuando el greeter ya está pintado.
#   SDDM no lo hace por sí solo (issue upstream sddm#196). Existe un PR sin
#   fusionar (sddm/sddm#1013, opción SMOOTH_PLYMOUTH_TRANSITION, OFF por
#   defecto) que además referencia una unidad `plymouth-deactivate.service` que
#   Plymouth NO trae; por eso lo orquestamos aquí con unidades propias.
#
# QUÉ CAMBIA RESPECTO DEL INTENTO ANTERIOR:
#   Antes deactivábamos sobrescribiendo `plymouth-quit.service`, que corre en
#   `multi-user.target` → ~2 s ANTES de SDDM. Ese `deactivate` temprano era
#   justo lo que destapaba el framebuffer y dejaba ver el logo. Ahora el
#   `deactivate` va en `plymouth-deactivate.service`, ordenado `Before=sddm`, es
#   decir, lo más tarde posible.
#
# NOTA HISTÓRICA: un intento con solo `plymouth quit --retain-splash` quedaba
# con la pantalla congelada; `--retain-splash` conserva la imagen pero NO hace
# el traspaso del dispositivo. Sin `deactivate` antes, X no puede tomar el
# control. Por eso el deactivate es imprescindible.
#
# Uso:  sudo bash ~/.config/proyectos/arranque-sin-logo.sh aplicar
#       sudo bash ~/.config/proyectos/arranque-sin-logo.sh estado
#       sudo bash ~/.config/proyectos/arranque-sin-logo.sh revertir
set -euo pipefail

SISTEMA="/etc/systemd/system"
DEACTIVATE="$SISTEMA/plymouth-deactivate.service"          # deactivate antes de X
SDDM_DROPIN="$SISTEMA/sddm.service.d/10-plymouth-handoff.conf"
LIMPIEZA_SERVICE="$SISTEMA/plymouth-handoff-quit.service"  # limpieza / red de seguridad
LIMPIEZA_TIMER="$SISTEMA/plymouth-handoff-quit.timer"

ACCION="${1:-}"

if [[ $EUID -ne 0 ]]; then
  echo "Necesita sudo:  sudo bash $0 [aplicar|estado|revertir]" >&2
  exit 1
fi

escribir() {  # $1=ruta  (contenido por stdin)
  mkdir -p "$(dirname "$1")"
  cat > "$1"
}

aplicar() {
  if ! command -v plymouthd >/dev/null 2>&1; then
    echo "✗ Plymouth no está instalado: no hay nada que integrar." >&2
    exit 1
  fi

  # Drop-in de SDDM: que Plymouth siga vivo y que se desactive justo antes de X.
  escribir "$SDDM_DROPIN" <<'EOF'
# Relevo Plymouth -> SDDM (mecanismo canónico; ver arranque-sin-logo.sh).
#   Conflicts : impide que `plymouth-quit(.service)`/`plymouth-quit-wait` se
#               ejecuten al llegar a multi-user, así Plymouth sigue mostrando
#               el splash hasta que SDDM va a arrancar.
#   Wants/After: trae y espera a `plymouth-deactivate.service`, que suelta la
#               pantalla conservando la última imagen justo antes de X.
# El `plymouth quit` final NO va aquí: lo dispara el timer
# `plymouth-handoff-quit.timer` cuando el greeter ya lleva rato pintado y la VT
# de X está en modo gráfico, de modo que el `fbcon` que recupera la consola al
# salir Plymouth no llega a dibujar el logo.
[Unit]
Conflicts=getty@tty1.service plymouth-quit.service plymouth-quit-wait.service
Wants=plymouth-deactivate.service
After=systemd-user-sessions.service getty@tty1.service plymouth-deactivate.service
EOF

  # desactivate antes de X: suelta el dispositivo conservando la imagen.
  escribir "$DEACTIVATE" <<'EOF'
# Handoff Plymouth -> SDDM: suelta la pantalla (DRM master) conservando la
# última imagen, justo antes de que arranque el gestor de pantalla.
# Lo arranca sddm.service (Wants= + After=); NO va habilitado por sí solo.
[Unit]
Description=Relevo Plymouth -> SDDM: soltar la pantalla conservando la imagen
Documentation=man:plymouth(1)
DefaultDependencies=no
After=plymouth-start.service
Before=display-manager.service shutdown.target
ConditionPathExists=/run/plymouth/pid

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/plymouth deactivate
EOF

  # Red de seguridad: cierra Plymouth cuando el greeter ya está pintado.
  escribir "$LIMPIEZA_SERVICE" <<'EOF'
# Cierra Plymouth conservando la imagen, ya arrancado el greeter.
# Idempotente y a prueba de bloqueos: si plymouthd no responde, `TimeoutStartSec`
# corta el `quit` y el `pkill` final lo remata. Todo con `-` para que un fallo
# aquí no arrastre al arranque.
[Unit]
Description=Relevo Plymouth -> SDDM: cerrar Plymouth ya pintado el greeter

[Service]
Type=oneshot
TimeoutStartSec=10
ExecStart=-/usr/bin/plymouth quit --retain-splash
ExecStart=-/bin/sh -c 'sleep 1; pkill -9 -x plymouthd 2>/dev/null || true'
EOF

  escribir "$LIMPIEZA_TIMER" <<'EOF'
# Cierra Plymouth poco después del arranque. En arranques normales el greeter
# ya está pintado cuando dispara, así que `quit --retain-splash` no se ve.
# Si SDDM no arrancara (p. ej. multi-user), actúa de red de seguridad.
[Unit]
Description=Relevo Plymouth -> SDDM: cerrar Plymouth poco después del arranque

[Timer]
OnBootSec=20s
AccuracySec=1s

[Install]
WantedBy=timers.target
EOF

  systemctl daemon-reload
  systemctl enable --now plymouth-handoff-quit.timer >/dev/null 2>&1 || true
  echo "✔ Handoff Plymouth -> SDDM aplicado (mecanismo canónico)."
  echo "  Ficheros:"
  printf '    %s\n' "$DEACTIVATE" "$SDDM_DROPIN" "$LIMPIEZA_SERVICE" "$LIMPIEZA_TIMER"
  echo
  echo "  Reinicia para probarlo:  systemctl reboot"
  echo "  Si algo fallara, desde OTRA VT (Ctrl+Alt+F2):"
  echo "    sudo bash $0 revertir && sudo systemctl reboot"
}

revertir() {
  systemctl disable --now plymouth-handoff-quit.timer >/dev/null 2>&1 || true
  rm -f "$DEACTIVATE" "$SDDM_DROPIN" "$LIMPIEZA_SERVICE" "$LIMPIEZA_TIMER"
  rmdir "$SISTEMA/sddm.service.d" 2>/dev/null || true
  systemctl daemon-reload
  echo "✔ Revertido: Plymouth vuelve al comportamiento estándar (se cierra antes de SDDM)."
}

estado() {
  echo "=== Ficheros del handoff ==="
  for f in "$DEACTIVATE" "$SDDM_DROPIN" "$LIMPIEZA_SERVICE" "$LIMPIEZA_TIMER"; do
    if [[ -e "$f" ]]; then echo "  [x] $f"; else echo "  [ ] $f"; fi
  done
  echo
  echo "=== sddm.service: Conflicts / Wants / After efectivos ==="
  systemctl show -p Conflicts -p Wants -p After sddm.service | tr ' ' '\n' | grep -iE 'plymouth|^Conflicts|^Wants|^After'
  echo
  echo "=== sddm.service: ExecStart / ExecStartPre / ExecStartPost ==="
  systemctl show -p ExecStart -p ExecStartPre -p ExecStartPost sddm.service
  echo
  echo "=== plymouth-deactivate.service ==="
  systemctl show -p Description -p ExecStart plymouth-deactivate.service 2>/dev/null || true
  echo
  echo "=== limpieza ==="
  systemctl show -p Description -p ExecStart plymouth-handoff-quit.service 2>/dev/null || true
  systemctl list-timers plymouth-handoff-quit.timer --no-pager 2>/dev/null || true
}

case "${ACCION:-}" in
  aplicar)  aplicar ;;
  estado)   estado ;;
  revertir) revertir ;;
  *) echo "Uso:  sudo bash $0 [aplicar|estado|revertir]" >&2; exit 1 ;;
esac
