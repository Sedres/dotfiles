pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Modo noche: filtro anti luz azul por rampas gamma REALES (protocolo wayland
// wlr-gamma-control-unstable-v1, soportado por niri — el mismo que usan
// gammastep/wlsunset) vía scripts/bluenight. Los negros siguen negros; no es
// un tinte encima de la pantalla.
//  - `intensity`: 0..100 (0 = apagado). Temperatura equivalente:
//    kelvin = 6000 - 35*intensity → 6000 K (sin filtro) .. 2500 K (fuerte).
//  - `toggle()` (clic izquierdo del tile): enciende/apaga recordando la
//    intensidad (si estaba en 0, sube al preset Medio).
//  - `setIntensity(v)` (slider/presets del menú): ajusta y enciende al
//    instante (con pequeño debounce al arrastrar el slider).
//  - `cyclePreset()` (fallback IPC): recorre Suave→Medio→Fuerte→Suave.
//  - Al arrancar se consulta el estado real (`bluenight.sh state`): si hay un
//    daemon vivo, se restauran `enabled` e `intensity` desde el kelvin
//    persistido, así el interruptor y el % reflejan lo que de verdad hay en
//    pantalla (antes se arrancaba siempre "apagado" a 63).
Singleton {
  id: night

  property bool enabled: false
  // Arranca con la intensidad recordada (settings.json); la sonda del daemon
  // vivo la corrige si hay un filtro real en pantalla, que manda sobre el
  // recuerdo. El binding se rompe con la primera escritura propia (QML), y a
  // partir de ahí manda el `Connections` de abajo para los cambios que lleguen
  // por el panel (IPC `settings setValue`).
  property real intensity: Settings.nightIntensity         // 0..100 (0 = apagado)

  readonly property real kelvin: 6000 - night.intensity * 35
  readonly property var presets: [
    { name: "Suave", value: 43 },
    { name: "Medio", value: 63 },
    { name: "Fuerte", value: 86 }
  ]

  Process {
    id: proc
    command: ["sh", Quickshell.shellPath("scripts/bluenight.sh"), "off"]
  }
  Timer {
    id: applyTimer
    interval: 150
    onTriggered: night.applyNow()
  }

  // Consulta del estado real (una vez, al arrancar): lee el kelvin persistido
  // por bluenight.sh si el daemon sigue vivo. Solo refleja; no toca el daemon.
  Process {
    id: probe
    command: []
    stdout: SplitParser {
      // Una línea por evento; se acumula y se parsea al terminar.
      onRead: (d) => { night._buf += d + "\n" }
    }
    onExited: (code, status) => {
      night._applyState(night._buf)
      night._buf = ""
    }
  }
  property string _buf: ""

  // Restaura el estado real del filtro al arrancar.
  function refresh(): void {
    if (probe.running) return
    night._buf = ""
    probe.command = ["sh", Quickshell.shellPath("scripts/bluenight.sh"), "state"]
    probe.running = true
  }

  // El daemon imprime el kelvin activo (p. ej. "4495") o "off" si no hay.
  function _applyState(out: string): void {
    var v = out.trim()
    if (v === "" || v === "off") {
      night.enabled = false
      return
    }
    var k = parseFloat(v)
    if (!isNaN(k) && k > 0) {
      night.enabled = true
      night.intensity = Math.max(0, Math.min(100, Math.round((6000 - k) / 35)))
    }
  }

  // Con debounce: al arrastrar el slider solo se dispara la última vez.
  function apply(): void {
    applyTimer.restart()
  }

  function applyNow(): void {
    if (proc.running) return
    proc.command = [
      "sh", Quickshell.shellPath("scripts/bluenight.sh"),
      night.enabled ? String(Math.round(night.kelvin)) : "off"
    ]
    proc.running = true
  }

  function setIntensity(v: real): void {
    night.intensity = Math.max(0, Math.min(100, Math.round(v)))
    night.enabled = night.intensity > 0
    // Se recuerda: la próxima sesión propone este nivel. `set()` no escribe
    // si no cambió, así que arrastrar el deslizador no machaca el fichero.
    Settings.set("nightIntensity", Math.round(night.intensity))
    if (night.enabled) night.apply()
    else night.applyNow()    // llegar a 0 apaga al instante
  }

  // Cambios desde fuera (panel de ajustes por IPC): el binding inicial ya se
  // rompió con la primera escritura propia, así que se aplican aquí. Con
  // guardas de igualdad en los dos sentidos no hay bucle: `set()` no escribe
  // lo igual y aquí no se aplica lo igual.
  Connections {
    target: Settings
    function onNightIntensityChanged() {
      var v = Math.max(0, Math.min(100, Math.round(Settings.nightIntensity)))
      if (v !== Math.round(night.intensity)) night.setIntensity(v)
    }
  }

  function toggle(): void {
    night.enabled = !night.enabled
    if (night.enabled && night.intensity <= 0) night.setIntensity(Settings.defaultNightIntensity)
    else night.apply()
  }

  function cyclePreset(): void {
    var cur = 0
    for (var i = 1; i < night.presets.length; i++)
      if (Math.abs(night.intensity - night.presets[i].value)
          < Math.abs(night.intensity - night.presets[cur].value)) cur = i
    night.intensity = night.presets[(cur + 1) % night.presets.length].value
    night.enabled = true
    night.apply()
  }

  Component.onCompleted: night.refresh()
}