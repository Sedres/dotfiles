pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Estado del bloqueo de mayúsculas (Caps Lock). Se lee del LED del teclado
// (sysfs), que es la única fuente fiable en Wayland sin un agente propio.
// El LED puede tardar unos ms en actualizarse tras pulsar la tecla; se sondea
// cada 200 ms, que es imperceptible y barato.
Singleton {
  id: caps

  property bool capsLock: false
  property bool _last: false
  property bool _initialized: false

  Process {
    id: readProc
    command: ["sh", "-c", "cat /sys/class/leds/*capslock/brightness 2>/dev/null | head -n1"]
    stdout: StdioCollector {
      id: col
      waitForEnd: true
    }
    onExited: (code, status) => {
      var v = col.text.trim()
      var on = (v === "1")
      caps.capsLock = on
      if (caps._initialized && on !== caps._last) {
        Quickshell.execDetached(["notify-send", "-a", "Teclado", "-t", "1200",
          on ? "Bloq Mayús activado" : "Bloq Mayús desactivado"])
      }
      caps._last = on
      caps._initialized = true
    }
  }

  Timer {
    interval: 200
    running: true
    repeat: true
    onTriggered: {
      if (!readProc.running) {
        readProc.command = readProc.command
        readProc.running = true
      }
    }
  }

  Component.onCompleted: {
    // lectura inicial sin notificar
    if (!readProc.running) readProc.running = true
  }
}