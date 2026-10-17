pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Salidas conectadas a niri, para la hoja "Pantalla" del panel (clic derecho
// en el slider de brillo).
//  - Se listan BAJO DEMANDA (`niri msg -j outputs`) al abrir la hoja o tras
//    cambiar el zoom. Sin watcher ni polling: enchufar/desenchufar un monitor
//    es infrecuente y la hoja se refresca al abrirse (criterio del BT a
//    demanda).
//  - El "aumento" (scale) se cambia EN RUNTIME con `niri msg output <name>
//    scale <f>`: se aplica al instante pero es temporal (no se escribe en la
//    config de niri), igual que en el panel del vídeo.
//  - ORDEN GARANTIZADO al cambiar el zoom: la escala se manda con un Process
//    PROPIO y la lista se relee en su onExited. Con execDetached + refresh
//    inmediato se leía el estado ANTES de que niri aplicara el cambio (carrera
//    → el preselector se quedaba en el zoom anterior y había que clicar dos
//    veces). Además la card refleja el valor elegido al vuelo (optimista) y la
//    releída posterior confirma/ajusta el valor real.
Singleton {
  id: monitors

  // Presets de zoom que ofrece cada card (los del vídeo: 1.0 / 1.25 / …).
  readonly property var scalePresets: [ 1.0, 1.25, 1.5, 2.0 ]

  // Salidas conectadas: [{ name, label, scale }]
  property var outputs: []

  property string _buf: ""
  property bool _wantRefresh: false

  Process {
    id: listProc
    command: []
    stdout: SplitParser {
      // El JSON puede llegar repartido en varios chunks: se acumula y se
      // parsea al terminar (mismo patrón que Audio.parseDevices).
      onRead: (d) => { monitors._buf += d + "\n" }
    }
    onExited: (code, status) => {
      monitors._parse(monitors._buf)
      monitors._buf = ""
      // Si mientras listaba llegó otra petición de refresco, se repite: las
      // peticiones no se pierden (p. ej. clic inmediato al abrir la hoja).
      if (monitors._wantRefresh) {
        monitors._wantRefresh = false
        monitors._startList()
      }
    }
  }

  // Pide la lista de salidas a niri. Si ya hay un listado en curso, se apunta
  // el deseo y se repite al terminar (no se descarta la petición).
  function refresh(): void {
    if (listProc.running) {
      monitors._wantRefresh = true
      return
    }
    monitors._startList()
  }

  function _startList(): void {
    monitors._buf = ""
    listProc.command = ["niri", "msg", "-j", "outputs"]
    listProc.running = true
  }

  function _parse(data: string): void {
    var j = null
    try { j = JSON.parse(data) } catch (e) { return }
    if (!j) return

    // `niri msg -j outputs` cambió de array a objeto indexado por nombre
    // entre versiones; se acepta cualquiera de las dos formas (igual que
    // Fullscreen.forEachOutput).
    var list = Array.isArray(j) ? j : Object.keys(j).map(function(k) { return j[k] })
    var out = []
    for (var i = 0; i < list.length; i++) {
      var o = list[i]
      var parts = []
      if (o.make) parts.push(String(o.make))
      if (o.model) parts.push(String(o.model))
      var scale = 1.0
      if (o.logical && o.logical.scale) scale = o.logical.scale
      out.push({
        name: String(o.name),
        label: parts.length ? parts.join(" ") : String(o.name),
        scale: scale
      })
    }
    monitors.outputs = out
  }

  Process {
    id: scaleProc
    command: []
    // Al terminar, niri YA aplicó la escala: aquí se relee el estado real.
    onExited: (code, status) => {
      monitors.refresh()
    }
  }

  // Cambia el zoom de una salida en runtime (temporal).
  function setScale(name: string, scale: real): void {
    // Reflejo inmediato en la card (el preselector del zoom se mueve ya); la
    // releída posterior confirma el valor real que aceptó niri.
    monitors._optimistic(name, scale)
    // Clics rápidos: se corta el comando en curso y el último gana.
    scaleProc.running = false
    scaleProc.command = ["niri", "msg", "output", name, "scale", String(scale)]
    scaleProc.running = true
  }

  function _optimistic(name: string, scale: real): void {
    var arr = monitors.outputs.slice()
    for (var i = 0; i < arr.length; i++) {
      if (arr[i].name === name) {
        arr[i] = { name: arr[i].name, label: arr[i].label, scale: scale }
        break
      }
    }
    monitors.outputs = arr
  }

  Component.onCompleted: monitors.refresh()
}