pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Los atajos de niri (`~/.config/niri/conf.d/keybinds.kdl`), para el editor del
// panel.
//
// POR QUÉ NO CUELGA DE NiriConfig, como los demás ajustes de niri: el motor de
// NiriConfig (`niri-dump.py`/`niri-set.py`) entiende ajustes con la forma
// `clave valor`. Un bind NO es eso — es `Tecla flags { acción; }`, con un cuerpo
// entre llaves—, así que ni se puede leer ni reescribir con aquel motor. De ahí
// que tenga su propio script (`scripts/niri-binds.py`) y su propio servicio.
//
// UNA SOLA FUENTE: el script es el que sabe de KDL. Aquí solo se guarda lo que
// devuelve (`binds`, `categories`) y se le mandan órdenes (`set`, `add`,
// `remove`). Cada orden devuelve el dump nuevo, así que la lista se refresca con
// la respuesta del propio script, sin releer el archivo por separado y sin dos
// verdades en danza.
Singleton {
  id: root

  readonly property string file:
    Quickshell.env("HOME") + "/.config/niri/conf.d/keybinds.kdl"
  readonly property string script:
    Quickshell.shellPath("scripts/niri-binds.py")

  // El dump: la lista de binds con su categoría, su combinación, sus flags y
  // sus acciones. `categories` es el orden de los comentarios `── … ──` del
  // archivo, que es lo que agrupa la lista en pantalla.
  property var binds: []
  property var categories: []
  property bool loaded: false
  property string lastError: ""

  // Se emite cada vez que `binds` se reescribe (lectura o confirmación de una
  // escritura). El editor lo usa para rehacer la lista.
  signal valuesReloaded()

  // ── Escritura SERIALIZADA ─────────────────────────────────────────────────
  // Es un `Process` con cola y no un `execDetached` porque hay que saber cuándo
  // termina cada orden para lanzar la siguiente: dos ediciones a la vez sobre el
  // mismo archivo se pisarían. La cola no descarta nada (cada orden es un cambio
  // distinto, no un valor que se pueda quedar con el último).
  property bool busy: false
  property var _queue: []

  function _run(args: var): void {
    root._queue = root._queue.concat([args])
    root._pump()
  }

  function _pump(): void {
    if (root.busy || root._queue.length === 0) return
    var args = root._queue[0]
    root._queue = root._queue.slice(1)
    root.busy = true
    root.lastError = ""
    writeProc.command = ["python3", root.script].concat(args)
    writeProc.running = true
  }

  // ── API de edición ────────────────────────────────────────────────────────
  // Un `payload` es `{key, flags, actions, category}`. Las tres primeras son lo
  // que se reescribe del bind; `category` solo la usa `add` para saber dónde
  // insertar.

  function saveBind(line: int, payload: var): void {
    if (line <= 0) { root.addBind(payload); return }
    root._run(["set", root.file, String(line), JSON.stringify(payload)])
  }

  function addBind(payload: var): void {
    root._run(["add", root.file, JSON.stringify(payload)])
  }

  function removeBind(line: int): void {
    root._run(["remove", root.file, String(line)])
  }

  // Un bind en blanco para el botón «Añadir atajo». La acción por defecto es una
  // niri inocua (`focus-column-left`) y la categoría, la primera del archivo:
  // así el formulario abre con algo válido y solo hay que cambiar la tecla.
  function newBindTemplate(): var {
    return {
      line: -1,
      key: "",
      flags: {
        allowWhenLocked: false,
        allowInhibiting: true,
        repeat: true,
        cooldownMs: null,
        overlayMode: "auto",
        overlayText: ""
      },
      actions: [{ command: "focus-column-left", args: [], kind: "niri" }],
      category: root.categories.length > 0 ? root.categories[0] : ""
    }
  }

  // Los binds agrupados por su categoría, EN EL ORDEN del archivo. Se recalcula
  // solo cuando `binds` cambia; el editor solo pinta lo que sale de aquí.
  readonly property var groups: {
    var out = []
    var byCat = ({})
    for (var i = 0; i < root.binds.length; i++) {
      var b = root.binds[i]
      var c = (b.category === undefined || b.category === null) ? "" : b.category
      if (byCat[c] === undefined) {
        var g = { category: c, binds: [] }
        byCat[c] = g
        out.push(g)
      }
      byCat[c].binds.push(b)
    }
    return out
  }

  function reload(): void {
    if (!dumpProc.running) {
      root._seq++
      dumpProc.running = true
    }
  }

  property int _seq: 0

  function _applyDump(raw: string): void {
    var t = String(raw === undefined || raw === null ? "" : raw).trim()
    if (t === "") return
    var obj
    try { obj = JSON.parse(t) } catch (e) {
      root.lastError = Lang.tr("binds.unreadable")
      return
    }
    root.binds = obj.binds ? obj.binds : []
    root.categories = obj.categories ? obj.categories : []
    root.loaded = true
    root.valuesReloaded()
  }

  Process {
    id: dumpProc
    command: ["python3", root.script, "dump", root.file]
    stdout: StdioCollector {
      onStreamFinished: root._applyDump(this.text)
    }
  }

  Process {
    id: writeProc

    // La respuesta de una escritura es el dump NUEVO: se aplica aquí y la lista
    // se refresca sin esperar a releer el archivo.
    stdout: StdioCollector {
      onStreamFinished: root._applyDump(this.text)
    }

    // Y el error se recoge en vez de tirarse: si el script no encuentra el bind
    // (porque el archivo cambió por debajo), hay que decirlo, no quedarse con la
    // fila optimista.
    stderr: StdioCollector {
      onStreamFinished: {
        var t = String(this.text === undefined || this.text === null ? "" : this.text).trim()
        if (t !== "") root.lastError = t
      }
    }

    onExited: (code, status) => {
      root.busy = false
      // Si la escritura falló, la lista que tenemos ya no es la del archivo:
      // se relee para no enseñar algo que no está.
      if (code !== 0) root.reload()
      root._pump()
      // Cola vacía: una sola recarga de niri para todas las órdenes seguidas.
      if (code === 0 && root._queue.length === 0) {
        Quickshell.execDetached(["niri", "msg", "action", "load-config-file"])
      }
    }
  }

  // Vigila el archivo por si lo editan a mano con el panel abierto. Con una
  // escritura en curso se salta: la confirmación de esa escritura ya relee.
  FileView {
    path: root.file
    watchChanges: true
    onFileChanged: { if (!root.busy) root.reload() }
  }

  Component.onCompleted: root.reload()
}
