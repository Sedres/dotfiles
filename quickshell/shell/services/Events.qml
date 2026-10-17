pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../util/Dates.js" as Dates
import qs.services

// Agenda local del calendario de la vista "hoy" (sin Google, sin red, sin
// credenciales). Los eventos viven en ~/.config/shell/events.json y los maneja
// ESTE servicio, en memoria: antes eran `scripts/events.py`, un proceso de
// Python por operación.
//
// El fichero se lee UNA vez al arrancar y se escribe en cada cambio. Todo lo
// demás son búsquedas en memoria, así que:
//
//  - Pintar la rejilla de 6x7 (42 celdas) no cuesta 42 llamadas ni un proceso:
//    `eventsFor(iso)` y `countFor(iso)` leen de un índice fecha → eventos.
//  - No hay cola, ni watchdog de 45 s, ni una línea de JSON que ir cortando por
//    stdout, ni un `python3` por cada clic. Guardar es una escritura síncrona de
//    un array.
//
// Sigue siendo la misma API para la UI (`phase`, `loadMonth`, `eventsFor`,
// `createEvent`…) y el mismo fichero, de modo que los eventos que ya tuvieras
// se leen tal cual: el formato del disco no ha cambiado ni un byte.
//
//  - loadMonth(ym)   → solo apunta qué mes está en pantalla (no filtra nada).
//  - eventsFor(iso)  → los eventos de un día, ya ordenados (todo el día 1º).
//  - createEvent(ev) → guarda uno nuevo.
//  - updateEvent(ev) → guarda la edición de uno existente (reemplaza entero).
//  - removeEvent(id) → lo borra y lo APARTA para poder deshacer.
//  - undoRemove()    → lo repone con su mismo id.
//
// `phase` sigue siendo el contrato con la UI: "saving" mientras guarda, "done"
// cuando puede cerrar el editor, "error" con el motivo en `lastError`.
Singleton {
  id: root

  // ── Almacén ───────────────────────────────────────────────────────────────
  // `~` es $HOME, el mismo sitio donde el script guardaba (`~` + "/.config/shell").
  // Se escribe a mano y no con Quickshell.configPath() porque configPath depende
  // de cómo arrancó la shell: si un día la configuración viviera en otro sitio,
  // el usuario se encontraría la agenda vacía sin explicación. El respaldo
  // cubre el caso raro de $HOME sin valor (Quickshell.env devuelve "null").
  readonly property string home:
    (Quickshell.env("HOME") !== "" && Quickshell.env("HOME") !== "null"
      ? Quickshell.env("HOME")
      : Quickshell.configDir)
  readonly property string filePath: root.home + "/.config/shell/events.json"

  // TODOS los eventos, normalizados y ordenados. Antes `events` era solo el
  // mes visible; ahora da igual porque nadie lo recorre entero: la UI pide por
  // fecha (`eventsFor`) o por id (`eventById`). Así un día de otro mes también
  // se encuentra sin recargar nada.
  property var events: []

  // ── Estado para la UI ─────────────────────────────────────────────────────
  property string phase: "idle"      // idle | saving | done | error
  property string lastError: ""
  property string lastOp: ""         // create | update | del | restore
  property string month: ""          // "AAAA-MM" de la rejilla en pantalla

  // Deshacer el borrado: el evento quitado se guarda aquí y la UI ofrece unos
  // segundos para devolverlo con su mismo id.
  property var lastDeleted: null
  readonly property bool canUndo: root.lastDeleted !== null && root.phase !== "saving"

  // Ventana del "deshacer": a los 5 s el evento borrado se olvida.
  Timer {
    id: undoWindow
    interval: 5000
    repeat: false
    running: false
    onTriggered: { root.lastDeleted = null }
  }

  // Mapa fecha → eventos de ese día, derivado de `events`: la asignación de un
  // objeto nuevo dispara el cambio, así que las 42 celdas leen de aquí sin
  // filtrar la lista entera en cada pintado.
  readonly property var byDate: {
    var map = {}
    var list = root.events
    for (var i = 0; i < list.length; i++) {
      var d = list[i].date
      if (map[d] === undefined) map[d] = []
      map[d].push(list[i])
    }
    return map
  }

  function eventsFor(iso: string): var {
    var v = root.byDate[iso]
    return v === undefined ? [] : v
  }

  function countFor(iso: string): int { return root.eventsFor(iso).length }

  // `Number(id)` en los dos: la UI llama con `Events.eventById(Number(arg))`
  // desde el IPC, pero desde QML un id puede llegar como cadena y entonces
  // `===` compararía "1758" con 1758 y no encontraría nada.
  function eventById(id: var): var {
    var eid = Number(id)
    var list = root.events
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === eid) return list[i]
    }
    return null
  }

  // ── Color de un evento ────────────────────────────────────────────────────
  // "" = el accent de los ajustes; los otros cinco tonos son variaciones del
  // MATIZ de ese accent (rotados) con saturación y luz fijas, así la paleta
  // entera sigue al accent que se elija en ajustes en vez de llevar colores
  // clavados que se_DEScolocen al cambiarlo. El orden de las claves es el que
  // usa el editor para los swatches.
  readonly property var palette: {
    var base = Settings.accent
    var max = Math.max(base.r, base.g, base.b)
    var min = Math.min(base.r, base.g, base.b)
    var l = (max + min) / 2
    var d = max - min
    var s = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1))
    var h = 0
    if (d !== 0) {
      if (max === base.r) h = ((base.g - base.b) / d) % 6
      else if (max === base.g) h = (base.b - base.r) / d + 2
      else h = (base.r - base.g) / d + 4
      h = ((h * 60) % 360 + 360) % 360
    }
    return {
      "": Settings.accent,
      "green": Qt.hsla((h - 45 + 360) % 360, 0.60, 0.55, 1),
      "orange": Qt.hsla((h + 30) % 360, 0.75, 0.58, 1),
      "red": Qt.hsla((h + 95) % 360, 0.66, 0.62, 1),
      "purple": Qt.hsla((h + 165) % 360, 0.55, 0.66, 1),
      "cyan": Qt.hsla((h + 250) % 360, 0.58, 0.60, 1)
    }
  }

  function colorOf(name: string): color {
    var key = (name === undefined || name === null) ? "" : String(name)
    var c = root.palette[key]
    return c !== undefined ? c : Settings.accent
  }

  // ── Normalización y validación ────────────────────────────────────────────
  // Colores que la UI sabe pintar. "" = el accent de los ajustes; un color
  // desconocido cae en "" en vez de romper el guardado.
  readonly property var _colors: ["", "green", "orange", "red", "purple", "cyan"]

  // Topes de longitud. Recortan en silencio, como hacía el script: es un campo
  // de texto escrito a mano, no un formulario con límites.
  readonly property int _maxTitle: 120
  readonly property int _maxLocation: 120
  readonly property int _maxNotes: 600

  function _text(v: var, limit: int): string {
    if (v === undefined || v === null) return ""
    return String(v).trim().substring(0, limit)
  }

  // Acepta lo que venga de un JSON escrito por mano: true, 1, "1", "true".
  function _flag(v: var): bool {
    return v === true || v === 1 || v === "1" || v === "true"
  }

  // Entero o 0. Se rechazan las cadenas con letra pegada ("12abc" -> 0, no 12),
  // que es lo que hacía el `int()` de Python.
  //
  // El tipo de vuelta es `var` y NO `int` a propósito: los ids son marcas de
  // tiempo en milisegundos (~1,8e12) y el `int` de QML son 32 bits con signo, así
  // que anotar `: int` las trunca a un número negativo y cualquier búsqueda por
  // id deja de encontrar nada. En Python un int no tenía ese límite, así que el
  // bug no existía en el script.
  function _int(v: var): var {
    if (typeof v === "number") return isFinite(v) ? Math.trunc(v) : 0
    if (typeof v === "string") {
      var t = v.trim()
      return /^-?\d+$/.test(t) ? parseInt(t, 10) : 0
    }
    return 0
  }

  // Evento con todos los campos presentes y dentro de rango. `idNuevo` asigna el
  // id (crear/deshacer) o deja el que traía el objeto (editar).
  //
  // El orden de las claves es el que se ve después en el JSON, y coincide con el
  // que escribía el script para que el fichero se lea igual.
  function _norm(ev: var, idNuevo: var): var {
    var color = root._text(ev.color, 10)
    var notas = root._text(ev.notes, root._maxNotes)
    if (notas === "") notas = root._text(ev.desc, root._maxNotes)   // eventos viejos
    return {
      id: (idNuevo === undefined || idNuevo === null) ? root._int(ev.id) : idNuevo,
      title: root._text(ev.title, root._maxTitle),
      date: root._text(ev.date, 10),
      start: root._text(ev.start, 5),
      end: root._text(ev.end, 5),
      allday: root._flag(ev.allday),
      location: root._text(ev.location, root._maxLocation),
      notes: notas,
      color: root._colors.indexOf(color) >= 0 ? color : "",
      created: root._text(ev.created, 20) || Dates.nowStamp(),
      updated: root._text(ev.updated, 20)
    }
  }

  // Motivo del rechazo, o "" si el evento es válido.
  function _validate(ev: var): string {
    if (ev.title === "") return "el título está vacío"
    if (!Dates.validDate(ev.date)) return "fecha no válida (AAAA-MM-DD): " + ev.date
    if (!ev.allday) {
      if (!Dates.validTime(ev.start) || !Dates.validTime(ev.end)) return "horas no válidas (HH:MM)"
      // Las horas son "HH:MM" de ancho fijo, así que comparar cadenas es
      // comparar horas. El script hacía lo mismo.
      if (ev.end <= ev.start) return "la hora de fin debe ser posterior a la de inicio"
    }
    return ""
  }

  // Orden de agenda: por día, "todo el día" primero y luego por hora.
  function _cmp(a: var, b: var): int {
    if (a.date !== b.date) return a.date < b.date ? -1 : 1
    if (a.allday !== b.allday) return a.allday ? -1 : 1
    if (a.start !== b.start) return a.start < b.start ? -1 : 1
    return 0
  }

  // Id en milisegundos, sin colisión con lo que ya hay. Sin `: int` por lo de
  // arriba: son 13 dígitos y no caben en el entero de 32 bits de QML.
  function _newId(): var {
    var taken = {}
    for (var i = 0; i < root.events.length; i++) taken[String(root.events[i].id)] = true
    var id = Date.now()
    while (taken[String(id)]) id++
    return id
  }

  // ── Disco ─────────────────────────────────────────────────────────────────
  // `atomicWrites` hace la escritura atómica (temporal + rename) que el script
  // hacía con tempfile+os.replace: un corte a media escritura no deja el JSON
  // truncado. `blockWrites` la hace síncrona, que es lo que permite cerrar el
  // editor en el acto en vez de esperar un proceso.
  FileView {
    id: store
    path: root.filePath
    atomicWrites: true
    blockWrites: true
    blockLoading: true
    // El fichero no existir es lo normal la primera vez, no un aviso de error.
    printErrors: false
    onSaveFailed: (err) => root._falloGuardar("no se pudo guardar la agenda", err)
  }

  // Marca el fallo de la escritura en curso. Con blockWrites, `saveFailed` salta
  // DENTRO de setText(), así que sin esta bandera el "done" de después pisaría
  // el "error" y la UI cerraría el editor como si se hubiera guardado.
  property bool _falloPendiente: false

  function _leer(): void {
    var lista = []
    var bruto = store.text()
    if (bruto === undefined || bruto === null || String(bruto).trim() === "") {
      root.events = lista
      return
    }
    var datos = null
    try { datos = JSON.parse(bruto) } catch (e) { datos = null }
    if (!Array.isArray(datos)) {
      // No es un array (o está corrupto): se avisa por el log y se sigue con la
      // agenda vacía en vez de dejar la vista a medias. El fichero NO se toca,
      // así que el usuario puede arreglarlo a mano.
      console.warn("Events: " + root.filePath + " no contiene una lista JSON; se ignora hasta que se corrija")
      root.events = lista
      return
    }
    for (var i = 0; i < datos.length; i++) {
      var e = datos[i]
      if (e !== null && typeof e === "object" && !Array.isArray(e)) lista.push(root._norm(e, null))
    }
    lista.sort(root._cmp)
    root.events = lista
  }

  // Escribe la lista nueva y la deja en memoria SI EL DISCO LA HA ACEPTADO.
  // Devuelve si se guardó.
  //
  // El orden importa: se escribe ANTES de tocar `root.events`. Con blockWrites la
  // escritura es síncrona, así que al volver de setText() ya se sabe si ha ido
  // (`saveFailed` salta dentro de la llamada), y si no se ha guardado la memoria
  // se queda como estaba. Al revés —publicar en memoria y rezar— el evento
  // aparecería en la rejilla del calendario aunque no estuviera en el fichero, y
  // desaparecería al reiniciar la shell sin que nadie se enterase.
  //
  // El paso por "saving" se mantiene aunque el write no dé tiempo a verlo: es lo
  // que la UI mira para pintar "Guardando…" y para cerrar el editor al ver "done".
  function _commit(lista: var): bool {
    lista.sort(root._cmp)
    root.phase = "saving"
    root._falloPendiente = false
    store.setText(JSON.stringify(lista, null, 2) + "\n")
    if (root._falloPendiente) return false
    root.events = lista
    root.lastError = ""
    root.phase = "done"
    return true
  }

  // Fallo de DISCO: la escritura se rechazó. Además del aviso que ve la UI, deja
  // la bandera para que `_commit` no pise el "error" con un "done" al volver de
  // setText(), y escribe el código en el log porque el motivo no se le puede
  // enseñar tal cual a quien está usando la shell.
  function _falloGuardar(reason: string, err: int): void {
    root._falloPendiente = true
    root.phase = "error"
    root.lastError = reason
    console.warn("Events: " + reason + " (FileViewError " + err + ") en " + root.filePath)
  }

  // ── API ───────────────────────────────────────────────────────────────────
  // Antes cada operación lanzaba un proceso. Ahora son operaciones de memoria:
  // instantáneas, y no hay nada que se pueda perder por cola.
  function loadMonth(ym: string): void {
    root.month = ym
  }

  function createEvent(ev: var): void {
    root.lastError = ""
    root.lastOp = "create"
    var e = root._norm(ev, root._newId())
    var err = root._validate(e)
    if (err !== "") { root._rechazo(err); return }
    root._commit(root.events.concat([e]))
  }

  function updateEvent(ev: var): void {
    root.lastError = ""
    root.lastOp = "update"
    var eid = root._int(ev.id)
    if (eid <= 0) { root._rechazo(Lang.tr("ev.err.noId")); return }
    // La edición REEMPLAZA el evento entero (no es un parche campo a campo), así
    // que hace falta el payload completo: se avisa de la fecha que falta en vez
    // de dejar que la validación la rechace con un mensaje genérico.
    if (root._text(ev.date, 10) === "") {
      root._rechazo(Lang.tr("ev.err.noDate"))
      return
    }
    var lista = root.events.slice()
    var idx = -1
    for (var i = 0; i < lista.length; i++) {
      if (lista[i].id === eid) { idx = i; break }
    }
    if (idx < 0) { root._rechazo(Lang.trf("ev.err.noSuch", { id: eid })); return }
    var e = root._norm(ev, eid)
    var err = root._validate(e)
    if (err !== "") { root._rechazo(err); return }
    e.created = lista[idx].created || e.created      // la fecha de creación no se toca
    e.updated = Dates.nowStamp()
    lista[idx] = e
    root._commit(lista)
  }

  function removeEvent(id: var): void {
    root.lastError = ""
    root.lastOp = "del"
    var eid = Number(id)
    var lista = []
    var quitado = null
    for (var i = 0; i < root.events.length; i++) {
      if (root.events[i].id === eid) quitado = root.events[i]
      else lista.push(root.events[i])
    }
    if (quitado === null) { root._rechazo(Lang.trf("ev.err.noSuch", { id: eid })); return }
    // El "deshacer" solo se ofrece si el borrado llegó a guardarse: si el disco
    // no lo aceptó, el evento sigue ahí y ofrecer "deshacerlo" sería mentira.
    root.lastDeleted = null
    if (root._commit(lista)) {
      root.lastDeleted = quitado
      undoWindow.restart()
    }
  }

  function undoRemove(): void {
    if (root.lastDeleted === null) return
    var previo = root.lastDeleted
    for (var i = 0; i < root.events.length; i++) {
      // Ya está (se guardó otra vez mientras estaba en la ventana): reponerlo
      // duplicaría el evento, así que no se toca nada.
      if (root.events[i].id === previo.id) { root.lastDeleted = null; return }
    }
    root.lastDeleted = null
    root.lastError = ""
    root.lastOp = "restore"
    var e = root._norm(previo, previo.id)
    var err = root._validate(e)
    if (err !== "") { root._rechazo(err); return }
    root._commit(root.events.concat([e]))
  }

  // Rechazo de la VALIDACIÓN: mismo contrato que un fallo de guardado (la UI lee
  // `phase`/`lastError`), pero sin haber tocado el disco y sin tocar la lista, así
  // que el evento que no pasó ni se crea ni se descarta a medias.
  function _rechazo(msg: string): void {
    root.phase = "error"
    root.lastError = msg
  }

  // Devuelve phase a idle tras mostrar un resultado (done/error).
  function clearResult(): void {
    if (root.phase === "done" || root.phase === "error") root.phase = "idle"
  }

  // Síncrono, para depurar desde el IPC: `qs -c shell ipc call shell eventState`
  function state(): string {
    var dias = 0
    for (var k in root.byDate) {
      if (root.byDate[k].length > 0) dias++
    }
    return "phase=" + root.phase + " op=" + root.lastOp + " month=" + root.month
      + " ev=" + root.events.length + " dias=" + dias
      + (root.canUndo ? " undo=1" : "") + " err=" + root.lastError
  }

  Component.onCompleted: root._leer()
}
