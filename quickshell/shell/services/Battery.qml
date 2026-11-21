pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.components.widgets

// Batería desde sysfs (/sys/class/power_supply), event-driven:
//  - Lectura inicial inmediata (sin esperas de D-Bus).
//  - `udevadm monitor` avisa cuando el kernel cambia algún dato de la batería
//    o del adaptador → se relee una sola vez.
//  - Las peticiones de lectura NO se descartan: si llega un evento mientras
//    una lectura está en vuelo, se encola una relectura al terminar (al
//    enchufar, udev emite una ráfaga de eventos adaptador+batería y la última
//    suele capturar el status ya en "Charging").
//  - Al enchufar (AC online 0→1) se programa una confirmación ~350 ms después:
//    el kernel puede tardar unos ms en pasar el status de la batería a
//    "Charging" y el icono no debía ser intermitente.
//  - Timer de 5 min de red de seguridad (si udev se pierde algo); el grueso
//    de los cambios llega por eventos, así que 1 min generaba ~1.400 procesos
//    al día sin aportar nada.
Singleton {
  id: battery

  property bool present: false
  property int level: 0
  property bool charging: false
  property bool acOnline: false

  // ── Lectura ────────────────────────────────────────────────────────────────
  Process {
    id: reader
    command: ["sh", "-c",
      "for d in /sys/class/power_supply/*; do " +
      "  t=$(cat \"$d/type\" 2>/dev/null); " +
      "  if [ \"$t\" = \"Battery\" ]; then " +
      "    cap=$(cat \"$d/capacity\" 2>/dev/null); " +
      "    st=$(cat \"$d/status\" 2>/dev/null); " +
      "    echo \"B|${cap:-0}|${st:-}\"; " +
      "  fi; " +
      "done; " +
      "ac=0; " +
      "for d in /sys/class/power_supply/*; do " +
      "  case \"$(basename \"$d\")\" in " +
      "    AC*|ADP*) [ \"$(cat \"$d/online\" 2>/dev/null)\" = \"1\" ] && ac=1 ;; " +
      "  esac; " +
      "done; " +
      "echo \"A|$ac\""]
    stdout: SplitParser {
      onRead: (data) => battery.onLine(data)
    }
    onExited: (code, status) => {
      // Los eventos llegan en ráfaga (adaptador + batería): si se pidió leer
      // mientras esta lectura seguía viva, no se descarta — se re-lee al salir.
      if (battery._pendingRead) {
        battery._pendingRead = false
        battery.read()
      }
    }
  }

  Timer {
    id: safety
    interval: 300000
    repeat: true
    running: true
    onTriggered: battery.read()
  }

  // Relectura confirmatoria al ENCHUFAR (AC online 0→1): el status de la
  // batería puede tardar unos ms en pasar a "Charging" en sysfs.
  Timer {
    id: confirmPlug
    interval: 350
    onTriggered: battery.read()
  }

  property bool _pendingRead: false
  property bool _wasOnline: false

  function read(): void {
    if (reader.running) {
      // No descartar: se re-lee justo al terminar la lectura en curso.
      battery._pendingRead = true
      return
    }
    reader.running = true
  }

  function onLine(line: string): void {
    var t = line.trim()
    if (t === "") return
    var i = t.indexOf("|")
    if (i < 0) return
    var kind = t.substring(0, i)
    var rest = t.substring(i + 1)
    if (kind === "B") {
      battery.present = true
      var f = rest.split("|")
      var lvl = parseInt(f[0], 10)
      battery.level = isNaN(lvl) ? 0 : Math.max(0, Math.min(100, lvl))
      battery.charging = (f[1] || "") === "Charging"
    } else if (kind === "A") {
      var online = rest === "1"
      battery.acOnline = online
      // Flanco de enchufe: confirmar el status de la batería poco después
      // (puede tardar unos ms en pasar a "Charging"; el flash del enchufe
      // depende de este dato y no debe ser intermitente).
      if (online && !battery._wasOnline) confirmPlug.restart()
      battery._wasOnline = online
    }
    battery.checkLow()
  }

  // Aviso de batería baja: una sola vez por bajada. Se rearma al subir del
  // umbral, al cargar o al enchufar.
  property bool _lowAlerted: false

  function checkLow(): void {
    if (!Settings.loaded) return
    var low = battery.present && !battery.charging && !battery.acOnline
      && battery.level <= Settings.lowBatteryLevel
    if (!low) {
      battery._lowAlerted = false
      return
    }
    if (battery._lowAlerted || !Settings.lowBatteryAlert) return
    battery._lowAlerted = true
    Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Batería",
      "Batería baja", battery.level + " % restante · conecta el cargador"])
  }

  // ── Watcher de udev: cambios de power_supply → releer ──────────────────────
  Process {
    id: monitor
    command: ["setpriv", "--pdeathsig", "TERM", "--", "udevadm", "monitor", "--kernel", "--subsystem", "power_supply"]
    stdout: SplitParser {
      onRead: (data) => { if (data.trim() !== "") battery.read() }
    }
    onExited: (code, status) => monitorRetry.gone()
  }

  // Reintento si udevadm muere (componente compartido).
  WatcherRetry {
    id: monitorRetry
    proc: monitor
  }

  Component.onCompleted: {
    battery.read()
    monitor.running = true
  }
}