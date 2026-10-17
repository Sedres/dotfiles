pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.components.widgets
import qs.services

// Brillo de pantalla (event-driven, sin polling):
//  - Detecta el device de backlight en /sys/class/backlight (legible sin root).
//  - `udevadm monitor --kernel --subsystem=backlight` es un watcher de
//    eventos nativo del kernel: emite una línea por cada cambio REAL de brillo
//    (nuestras teclas, brightnessctl, DDC…). Al recibir el evento se lee el
//    sysfs una sola vez. Cero timers de sondeo, cero CPU en reposo.
//  - Para escribir hace falta permiso: sysfs escribible (grupo `video`) o
//    brightnessctl instalado.
Singleton {
  id: brightness

  // ── Estado del dispositivo ─────────────────────────────────────────────────
  property string sysfsDevice: ""
  property int maxBrightness: 0
  property int level: 0            // 0..100
  property bool writable: false    // ¿podemos escribir el sysfs?
  readonly property string brightnessPath: brightness.sysfsDevice + "/brightness"

  property int _probeIdx: 0
  property bool _initialized: false

  // ── Estado del OSD ─────────────────────────────────────────────────────────
  property bool osdActive: false
  property int osdLevel: 0
  property double suppressUntil: 0

  // ── Auto-cierre del OSD ────────────────────────────────────────────────────
  Delayer {
    id: osdHide
    threshold: Settings.osdDuration
    onDone: brightness.osdActive = false
  }

  // ── Vigilante de eventos udev (sin polling) ────────────────────────────────
  // `udevadm monitor` se queda bloqueado en read()/poll() y emite una línea
  // KERNEL por cada cambio real del subsistema backlight.
  Process {
    id: udevProcess
    command: ["udevadm", "monitor", "--kernel", "--subsystem", "backlight"]
    stdout: SplitParser {
      onRead: (data) => brightness.onUdevEvent(data)
    }
    onExited: (code, status) => watcherRetry.gone()
  }

  function onUdevEvent(line: string): void {
    if (line.indexOf("change") < 0) return
    var dev = brightness.sysfsDevice.split("/").slice(-1)[0]
    if (dev === "") return
    if (line.indexOf(dev) < 0) return
    brightness.doRead()   // una lectura puntual por evento real
  }

  // Reconexión si udevadm muere (reinicio de udevd, etc.).
  WatcherRetry {
    id: watcherRetry
    proc: udevProcess
  }

  Process {
    id: readProcess
    command: []
    stdout: SplitParser {
      onRead: (data) => brightness.onLevelData(data)
    }
  }

  // ── Probe: primer device de backlight legible ──────────────────────────────
  Process {
    id: probeProcess
    command: ["sh", "-c",
      "d=/sys/class/backlight; for f in \"$d\"/*/brightness; do test -r \"$f\" && { echo \"${f%/brightness}\"; cat \"${f%/brightness}/max_brightness\"; break; }; done"]
    stdout: SplitParser {
      onRead: (data) => brightness.onProbeData(data)
    }
  }

  Process {
    id: writableProcess
    command: []
    stdout: SplitParser {
      onRead: (data) => { if (data.trim() === "yes") brightness.writable = true }
    }
  }

  function onProbeData(data: string): void {
    var line = data.trim()
    if (line === "") return
    if (brightness._probeIdx === 0) brightness.sysfsDevice = line
    else brightness.maxBrightness = parseInt(line, 10) || 0
    brightness._probeIdx += 1
    if (brightness._probeIdx >= 2) brightness.onDeviceReady()
  }

  function onDeviceReady(): void {
    if (brightness.maxBrightness <= 0) return
    // ¿El sysfs es escribible por este usuario? (grupo video)
    writableProcess.command = ["sh", "-c", "test -w '" + brightness.brightnessPath + "' && echo yes"]
    if (!writableProcess.running) writableProcess.running = true
    brightness.doRead()
  }

  function doRead(): void {
    if (brightness.maxBrightness <= 0 || brightness.sysfsDevice === "") return
    if (readProcess.running) return
    readProcess.command = ["sh", "-c", "cat '" + brightness.brightnessPath + "' 2>/dev/null"]
    readProcess.running = true
  }

  function onLevelData(data: string): void {
    if (brightness.maxBrightness <= 0) return
    var raw = parseInt(data.trim(), 10)
    if (isNaN(raw)) return
    var newLevel = brightness.clampStep(raw / brightness.maxBrightness * 100)
    if (newLevel === brightness.level) {
      brightness._initialized = true
      return
    }
    brightness.level = newLevel
    if (brightness._initialized && Date.now() / 1000 >= brightness.suppressUntil) brightness.showOsd()
    brightness._initialized = true
  }

  // ── OSD ────────────────────────────────────────────────────────────────────
  function showOsd(): void {
    // "Lo último gana" (services/Surfaces.qml): descarta el otro OSD, el banner
    // y todas las superficies, y enciende el propio al final, nunca antes.
    //
    // Igual que en Audio: si este OSD ya estaba puesto no se descarta nada
    // (apagar y encender `osdActive` relanzaría el giro del icono en cada
    // paso de brillo); solo se refrescan nivel y temporizador.
    if (!brightness.osdActive) Surfaces.supersede()
    brightness.osdLevel = brightness.level
    brightness.osdActive = true
    osdHide.restart()
  }

  // Anti-duplicado en StepGuard (clave "brightness", reloj propio).

  // ── Acciones (IPC / teclas) ────────────────────────────────────────────────
  readonly property int minimum: Settings.minBrightness

  // Nivel porcentual recortado al mínimo y redondeado a la rejilla de 10 en 10.
  function clampStep(v: real): int {
    return Math.max(brightness.minimum, Math.min(100, Math.round(v / 10) * 10))
  }

  function setRelative(delta: int): void {
    if (!StepGuard.allow("brightness", delta > 0)) return
    brightness.suppressUntil = Date.now() / 1000 + 3
    var base = brightness.clampStep(brightness.level)
    var target = delta > 0
      ? Math.min(100, base + 10)
      : Math.max(brightness.minimum, base - 10)
    // `level` solo se mueve si la escritura ocurrió de verdad. Antes se
    // asignaba siempre, y como udev solo emite evento al CAMBIAR el valor, un
    // fallo de escritura (dispositivo sin detectar todavía) dejaba `level`
    // desincronizado del brillo real para siempre: la UI mentía y no había
    // nada que la corrigiera.
    if (!brightness.writeLevel(target)) return
    brightness.level = target
    brightness.showOsd()
  }

  // Devuelve true si el valor se ha escrito en el dispositivo, false si no se
  // pudo (aún sin detectar, o `maxBrightness` desconocido). Quien llama usa el
  // retorno para no mover `level` si no hubo escritura real.
  function writeLevel(targetPct: int): bool {
    if (brightness.maxBrightness <= 0) return false
    // Nunca por debajo del mínimo (evita apagar la pantalla con brillo 0) y
    // siempre en pasos de 10.
    var clamped = brightness.clampStep(targetPct)
    var value = Math.round(clamped / 100 * brightness.maxBrightness)
    if (brightness.writable) {
      // Escritura directa en sysfs (permiso de grupo video)
      Quickshell.execDetached(["sh", "-c",
        "echo '" + value + "' > '" + brightness.brightnessPath + "'"])
    } else {
      // Fallback a brightnessctl (si está instalado)
      Quickshell.execDetached(["brightnessctl", "set", String(value)])
    }
    return true
  }

  // Nivel absoluto para el slider del panel: SIN OSD (suppressUntil evita que
  // el watcher udev abra el OSD mientras se arrastra y cierre el panel).
  function setLevel(pct: int): void {
    brightness.suppressUntil = Date.now() / 1000 + 3
    if (!brightness.writeLevel(pct)) return
    brightness.level = pct
  }

  Component.onCompleted: {
    probeProcess.running = true
    udevProcess.running = true
  }
}