import QtQuick

// Reintento de un watcher (proceso largo que no debería morir: `udevadm
// monitor`, `pactl subscribe`, `nmcli monitor`): si el proceso sale, espera
// `delayMs` y lo levanta, un solo intento cada vez (sin avalancha si muere
// en bucle).
//
// Une los cuatro bloques idénticos de Battery/Brightness/Audio/Network, que
// solo se distinguían en el nombre del flag y en Delayer-vs-Timer. Es un
// reintento (Timer), no un auto-ocultado: ver la regla en Delayer.qml.
//
// (`QtObject`, y no `Item` como Delayer: esto no pinta nada. El Timer va como
// propiedad porque un `QtObject` no tiene propiedad por defecto donde anidarlo.)
QtObject {
  id: root

  // El Process largo a mantener vivo. Se asigna el id del proceso del dueño.
  property var proc: null
  property int delayMs: 2000

  property bool _waiting: false

  // Llamar desde el `onExited` del watcher.
  function gone(): void {
    if (root._waiting) return
    root._waiting = true
    root._timer.restart()
  }

  property var _timer: Timer {
    interval: root.delayMs
    onTriggered: {
      root._waiting = false
      if (root.proc && !root.proc.running) root.proc.running = true
    }
  }
}
