import Quickshell
import Quickshell.Io
import QtQuick

// Proceso corto que acumula stdout línea a línea y avisa al terminar.
// Sustituye el patrón repetido de Process + SplitParser + buffer + onExited.
Item {
  id: root

  // Comando a ejecutar. Se puede cambiar antes de start().
  property var command: []

  // Entorno opcional (lista de "KEY=VALUE" o mapa, según Quickshell).
  property var environment: undefined

  // true mientras el proceso está vivo.
  readonly property bool running: proc.running === true

  // Señal con el stdout completo (con saltos de línea) al terminar.
  signal finished(string output, int exitCode)
  // Señal por cada línea leída (stdout o stderr).
  signal lineRead(string line)

  property int exitCode: 0
  property string _buf: ""

  Process {
    id: proc
    command: root.command
    stdout: SplitParser {
      onRead: (data) => { root._buf += data + "\n"; root.lineRead(data) }
    }
    stderr: SplitParser {
      onRead: (data) => { root._buf += data + "\n"; root.lineRead(data) }
    }
    onExited: (code, status) => {
      root.exitCode = code
      root.finished(root._buf, code)
      root._buf = ""
    }
  }

  // Arranca el proceso (reinicia el buffer). No hace nada si ya está corriendo.
  function start(): void {
    if (proc.running) return
    root._buf = ""
    if (root.environment !== undefined && root.environment !== null)
      proc.environment = root.environment
    proc.running = true
  }

  // Detiene el proceso si está corriendo.
  function stop(): void {
    if (proc.running) proc.running = false
  }
}