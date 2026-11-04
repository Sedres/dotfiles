#!/bin/bash
# Respaldo del agente de polkit.
#
# La shell (services/Polkit.qml) registra su propio agente y pide la contraseña
# en su diálogo. Polkit solo admite UN agente por sesión, así que este script
# mantiene la regla:
#
#   - shell corriendo  → no debe haber agente de GNOME (la shell ocupa el sitio)
#   - shell parada     → se levanta polkit-gnome para que siga habiendo diálogo
#
# Se lanza desde niri al iniciar sesión (conf.d/startup.kdl). El retardo inicial
# le da tiempo a la shell a arrancar antes de decidir; si aun así se adelanta, la
# shell retira el de GNOME al registrarse y reintenta si hizo falta.

set -u

GNOME_AGENT=/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1
# Los corchetes evitan que pgrep/pkill se encuentren a sí mismos: su propia
# línea de comandos contiene el patrón, pero con "[p]" literal no coincide.
PATTERN='[p]olkit-gnome-authentication-agent-1'
SHELL_PATTERN='qs -c shell$'

shell_running() {
  pgrep -f "$SHELL_PATTERN" >/dev/null 2>&1
}

gnome_running() {
  pgrep -f "$PATTERN" >/dev/null 2>&1
}

stop_gnome() {
  gnome_running || return 0
  pkill -f "$PATTERN" >/dev/null 2>&1
  # Espera a que libere el nombre en D-Bus antes de que la shell reintente.
  for _ in $(seq 1 20); do
    gnome_running || return 0
    sleep 0.1
  done
}

# Margen de arranque: que la shell tenga ocasión de registrarse primero.
sleep 2

while :; do
  if shell_running; then
    stop_gnome
  elif ! gnome_running; then
    # Sin shell no hay diálogo propio: se levanta el de GNOME.
    "$GNOME_AGENT" >/dev/null 2>&1 &
  fi
  sleep 2
done
