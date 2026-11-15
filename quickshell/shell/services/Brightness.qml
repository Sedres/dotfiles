pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.components.widgets
import qs.services

// Brillo de pantalla (event-driven, sin polling):
//  - Detecta TODOS los devices de backlight en /sys/class/backlight (legibles
//    sin root). En un portátil hay uno (el panel interno); en un sobremesa con
//    monitores externos y `ddcci-driver-linux` hay uno por monitor (`ddcci1`,
//    `ddcci2`…). Se tratan como UN solo control: el slider y las teclas mueven
//    todos a la vez (ver `devices` y `writeLevel`). El PRIMERO es la referencia
//    de lectura, de él sale `level`.
//  - `udevadm monitor --kernel --subsystem=backlight` es un watcher de
//    eventos nativo del kernel: emite una línea por cada cambio REAL de brillo
//    (nuestras teclas, brightnessctl, DDC…). Al recibir el evento de CUALQUIERA
//    de nuestros devices se lee el sysfs una sola vez. Cero timers de sondeo,
//    cero CPU en reposo.
//  - Para escribir hace falta permiso: sysfs escribible (grupo `video`) o
//    brightnessctl instalado (que se lo pide a `systemd-logind` por D-Bus).
Singleton {
  id: brightness

  // ── Estado del dispositivo ─────────────────────────────────────────────────
  property var devices: []         // [{ path, name, max }] (referencia = [0])
  property string sysfsDevice: ""  // referencia (devices[0].path)
  property int maxBrightness: 0    // referencia (devices[0].max)
  property int level: 0            // 0..100
  property bool writable: false    // ¿escribible el sysfs de la referencia?
  readonly property string brightnessPath: brightness.sysfsDevice + "/brightness"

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
    command: ["setpriv", "--pdeathsig", "TERM", "--", "udevadm", "monitor", "--kernel", "--subsystem", "backlight"]
    stdout: SplitParser {
      onRead: (data) => brightness.onUdevEvent(data)
    }
    onExited: (code, status) => watcherRetry.gone()
  }

  function onUdevEvent(line: string): void {
    // Línea: "KERNEL[...] <acción> <devpath> (backlight)".
    var parts = line.split(" ")
    var action = parts.length >= 2 ? parts[1] : ""
    // add/remove de un backlight => aparece o desaparece un device. Importa en
    // sobremesa: `ddcci_backlight` crea los /sys/class/backlight/ddcciN unos
    // segundos DESPUÉS de arrancar, y al desconectar un monitor desaparecen.
    // Se vuelve a sondear la lista entera.
    if (action === "add" || action === "remove") { brightness.reprobe(); return }
    if (action !== "change") return
    // Reacciona a CUALQUIERA de nuestros devices (no solo al de referencia).
    var hit = false
    for (var i = 0; i < brightness.devices.length; i++) {
      if (line.indexOf(brightness.devices[i].name) >= 0) { hit = true; break }
    }
    if (!hit) return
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

  // ── Probe: TODOS los devices de backlight legibles ─────────────────────────
  // Una línea por dispositivo: "<ruta> <max_brightness>". El PRIMERO es la
  // referencia (de él se lee `level`); la escritura va a todos (writeLevel).
  Process {
    id: probeProcess
    command: ["sh", "-c",
      "d=/sys/class/backlight; for f in \"$d\"/*/brightness; do " +
      "test -r \"$f\" || continue; p=\"${f%/brightness}\"; " +
      "echo \"$p $(cat \"$p/max_brightness\" 2>/dev/null)\"; done"]
    stdout: SplitParser {
      onRead: (data) => brightness.onProbeLine(data)
    }
    onExited: (code, status) => brightness.onProbeDone()
  }

  Process {
    id: writableProcess
    command: []
    stdout: SplitParser {
      onRead: (data) => { if (data.trim() === "yes") brightness.writable = true }
    }
  }

  function onProbeLine(data: string): void {
    var line = data.trim()
    if (line === "") return
    var parts = line.split(" ")
    if (parts.length < 2) return
    var mx = parseInt(parts[1], 10) || 0
    if (mx <= 0) return
    var list = brightness.devices.slice()
    list.push({ path: parts[0], name: parts[0].split("/").slice(-1)[0], max: mx })
    brightness.devices = list
  }

  function onProbeDone(): void {
    if (brightness.devices.length === 0) return
    var ref = brightness.devices[0]
    brightness.sysfsDevice = ref.path
    brightness.maxBrightness = ref.max
    // ¿El sysfs es escribible por este usuario? (grupo video)
    brightness.writable = false
    writableProcess.command = ["sh", "-c", "test -w '" + ref.path + "/brightness' && echo yes"]
    if (!writableProcess.running) writableProcess.running = true
    brightness.doRead()
  }

  // Vuelve a sondear la lista de backlight (device aparecido o desaparecido,
  // p. ej. los ddcciN de un sobremesa). Deja la lista limpia y relanza el probe.
  function reprobe(): void {
    brightness.devices = []
    if (!probeProcess.running) probeProcess.running = true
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
    // En la barra extendida el OSD es un toast y NO debe cerrar el panel o el
    // modal que haya abierto: solo se retiran los otros avisos.
    //
    // Igual que en Audio: si este OSD ya estaba puesto no se descarta nada
    // (apagar y encender `osdActive` relanzaría el giro del icono en cada
    // paso de brillo); solo se refrescan nivel y temporizador.
    if (!brightness.osdActive) {
      if (!Settings.extendedBar) {
        if (Notifications.osdActive) Notifications.interrupt()
        else Surfaces.supersede()
        if (Notifications.interrupted) Surfaces.closeAll()
      }
    }
    brightness.osdLevel = brightness.level
    brightness.osdActive = true
    osdHide.restart()
  }

  // Anti-duplicado en StepGuard (clave "brightness", reloj propio).

  // ── Acciones (IPC / teclas) ────────────────────────────────────────────────
  readonly property int minimum: Settings.minBrightness

  // Nivel porcentual redondeado a la rejilla de 10 en 10. Se permite 0 (pantalla
  // apagada); el mínimo configurado (`Settings.minBrightness`) solo gobierna el
  // clic rápido del icono, no el rango del deslizador ni las teclas.
  function clampStep(v: real): int {
    return Math.max(0, Math.min(100, Math.round(v / 10) * 10))
  }

  function setRelative(delta: int): void {
    if (!StepGuard.allow("brightness", delta > 0)) return
    brightness.suppressUntil = Date.now() / 1000 + 3
    var base = brightness.clampStep(brightness.level)
    var target = delta > 0
      ? Math.min(100, base + 10)
      : Math.max(0, base - 10)
    // `level` solo se mueve si la escritura ocurrió de verdad. Antes se
    // asignaba siempre, y como udev solo emite evento al CAMBIAR el valor, un
    // fallo de escritura (dispositivo sin detectar todavía) dejaba `level`
    // desincronizado del brillo real para siempre: la UI mentía y no había
    // nada que la corrigiera.
    if (!brightness.writeLevel(target)) return
    brightness.level = target
    brightness.showOsd()
  }

  // Devuelve true si el valor se ha escrito en el/los dispositivo(s), false si
  // no se pudo (aún sin detectar, o sin `devices`). Quien llama usa el retorno
  // para no mover `level` si no hubo escritura real.
  function writeLevel(targetPct: int): bool {
    if (brightness.devices.length === 0) return false
    // Siempre en pasos de 10; se permite 0 (pantalla apagada). El mínimo
    // configurado solo gobierna el clic rápido del icono.
    var clamped = brightness.clampStep(targetPct)
    // Se escribe en TODOS los dispositivos a la vez (un solo control): en un
    // portátil es uno; en un sobremesa con ddcci, los monitores externos. Cada
    // uno tiene su propio máximo, así que el valor se escala por dispositivo.
    for (var i = 0; i < brightness.devices.length; i++) {
      var dev = brightness.devices[i]
      var value = Math.round(clamped / 100 * dev.max)
      if (brightness.writable) {
        // Escritura directa en sysfs (permiso de grupo video)
        Quickshell.execDetached(["sh", "-c",
          "echo '" + value + "' > '" + dev.path + "/brightness'"])
      } else {
        // Fallback a brightnessctl, POR DISPOSITIVO (`-d` explícito): sin él
        // elegiría su device por defecto, que con varios podría no ser el
        // nuestro. brightnessctl lo resuelve él solo (logind, SetBrightness).
        Quickshell.execDetached(["brightnessctl", "-d", dev.name, "set", String(value)])
      }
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