pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Espacios de trabajo de niri, en vivo, para el aviso del pill.
//
// niri los crea POR ENCARGO: no hay un "siempre son cuatro" fijo, cada espacio
// existe mientras tenga ventanas o mientras sea el activo de un output, así que
// la lista cambia sola y el aviso tiene que LEERLA, no suponerla. Y niri lo
// dice: `niri msg --json workspaces` devuelve, por cada uno, `id`, `idx`, `name`,
// `output`, `is_active`, `is_urgent` y `active_window_id` (esta máquina, niri
// 26.04: tres espacios en eDP-1, el 1 activo con la 74 seleccionada).
//
// ── Por qué también `windows` ────────────────────────────────────────────────
// El aviso enseña QUÉ HAY en cada espacio, no solo cuántos hay: `niri msg
// --json windows` trae, por ventana, el título, el `app_id`, sobre qué
// workspace cuelga (`workspace_id`), si es la seleccionada (en el workspace,
// `active_window_id`), si es urgente, si flota y su tile (`layout.window_size`).
// De ahí se monta la mini-columna de cada espacio: una franja por ventana cuyo
// alto es la proporción de su altura respecto a la columna más alta del espacio,
// imitando el layout vertical del propio niri.
//
// ── Por qué por IPC y no con un módulo ────────────────────────────────────────
// Esta build de Quickshell (0.3.2) NO trae `Quickshell.Services.Niri`: entre los
// compositores solo están Hyprland e I3, y no hay una carpeta `Niri` siquiera.
// Así que niri se lee por su IPC, que es lo que ya hace Fullscreen.qml y con el
// MISMO patrón: un `event-stream` de larga vida que avisa, y una consulta que se
// repregunta solo entonces (más una red de seguridad que además revive el stream
// si muere). Los dos comandos van juntos en UNA orden con un marcador de línea,
// como en Fullscreen, para que las dos mitades no puedan desincronizarse.
//
// ── Por qué un proceso aparte y no compartir el de Fullscreen ─────────────────
// Es un `niri msg event-stream` más (Fullscreen y Screenshot ya tienen el suyo).
// Se podría haber hecho que Fullscreen publicara también los espacios, pero los
// dos servicios sirven a dos cosas distintas y el filtro de eventos de uno
// arrastraría al otro: cada stream muere solo si a SU servicio le va mal. El
// coste es un proceso corto por aviso y uno largo en reposo, no un fork por
// fotograma.
Singleton {
  id: root

  // Lista publicada, ordenada por `idx`: [{ id, idx, name, output, active,
  // focused, urgent, count, selTitle, activeWinId, windows: [{ id, appId,
  // title, selected, urgent, floating, frac, n }] }]. `frac` es el alto
  // relativo de la ventana en la mini-columna (ya listo para pintar, no para
  // interpretar) y `n` el número de ventanas del espacio, que la UI necesita
  // para repartir el alto sin recalcular. `activeWinId` es la ventana
  // seleccionada del espacio (0 si no hay): la firma del aviso la usa para
  // enterarse del cambio de selección, y el icono de la cabecera usa `appId`.
  // Se reemplaza ENTERA en cada cambio, nunca se muta: mutar un
  // `var` no avisa a los bindings que lo leen (nota de siempre en este repo,
  // ver README).
  property var list: []

  // Los espacios de UN output, que es como se pinta: cada pantalla enseña los
  // suyos (el island es una ventana por pantalla). Un espacio que niri deja sin
  // output —existe, pero no está en ninguna pantalla— no sale en ningún lado: el
  // aviso es de dónde estás, no del catálogo entero.
  function forOutput(outputName): var {
    var out = []
    for (var i = 0; i < root.list.length; i++) {
      if (root.list[i].output === outputName)
        out.push(root.list[i])
    }
    return out
  }

  // Ir a un espacio (lo que hace el clic en su columna). Por `idx`, que es lo
  // que enseña el aviso; niri acepta índice, nombre o id indistintamente.
  function focus(idx): void {
    Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", String(idx)])
  }

  // Volcado para depuración (status del IPC): "[2]@eDP-1 3 1" —activo entre
  // corchetes, urgente entre paréntesis, y el output pegado—.
  function state(): string {
    if (root.list.length === 0) return "-"
    var parts = []
    for (var i = 0; i < root.list.length; i++) {
      var w = root.list[i]
      var s = String(w.idx)
      if (w.active) s = "[" + s + "]"
      else if (w.urgent) s = "(" + s + ")"
      if (w.output !== "") s += "@" + w.output
      parts.push(s)
    }
    return parts.join(" ")
  }

  // Firma de la lista para NO republicar cuando nada ha cambiado de verdad. La
  // red de seguridad pregunta cada 5 s, y sin esto cada consulta asignaría un
  // array nuevo y despertaría a todos los bindings (el aviso repintaría sin
  // motivo). Incluye el output, la ventana seleccionada del espacio (`#activeWinId`),
  // los ids de las ventanas y el título de la seleccionada: mover un espacio de
  // pantalla, abrir/cerrar/renombrar ventanas o CAMBIAR LA SELECCIÓN (Alt+Tab)
  // son cambios aunque el índice y el estado no varíen —y el aviso se dispara
  // por la firma `idx:selección`, así que si aquí faltara `activeWinId`, un
  // cambio de selección con el mismo título no llegaría jamás a él—.
  property string _sig: ""

  function _compute(): void {
    var lines = root._lines
    root._lines = []
    if (lines.length < 3) return
    var wsArr = []
    var winArr = []
    try { wsArr = JSON.parse(lines[0]) } catch (e) { wsArr = [] }
    try { winArr = JSON.parse(lines[2]) } catch (e) { winArr = [] }
    if (!Array.isArray(wsArr)) wsArr = []
    if (!Array.isArray(winArr)) winArr = []

    // Ventanas agrupadas por workspace, para no barrer el array en cada espacio.
    var winsByWs = {}
    for (var i = 0; i < winArr.length; i++) {
      var w = winArr[i]
      if (!w || w.workspace_id === undefined || w.workspace_id === null) continue
      if (!winsByWs[w.workspace_id])
        winsByWs[w.workspace_id] = []
      winsByWs[w.workspace_id].push(w)
    }

    var out = []
    for (var j = 0; j < wsArr.length; j++) {
      var ws = wsArr[j]
      if (!ws || ws.idx === undefined) continue
      var items = winsByWs[ws.id] || []
      var built = root._mins(ws, items)
      if (built) out.push(built)
    }
    out.sort(function (a, b) { return a.idx - b.idx })

    var sig = []
    for (var k = 0; k < out.length; k++) {
      var o = out[k]
      var ids = []
      for (var m = 0; m < o.windows.length; m++)
        ids.push(o.windows[m].id)
      sig.push(o.idx + (o.active ? "*" : "") + (o.urgent ? "!" : "")
        + "@" + o.output + "#" + o.activeWinId + "#" + o.selTitle + ":" + ids.join("."))
    }
    var s = sig.join(",")
    if (s === root._sig) return
    root._sig = s
    root.list = out
  }

  // Montar el resumen de UN workspace con sus ventanas. `frac` sale de la altura
  // de cada ventana respecto a la COLUMNA MÁS ALTA del espacio (la más alta es
  // 1), así una columna con dos ventanas a repartidas sale 0.5/0.5 y un espacio
  // con una sola ventana, 1. Las flotantes no participan en las columnas (no
  // ocupan alto de columnas en niri) y reciben una franja corta fija. Si no hay
  // columna (solo flotantes), se reparten a partes iguales.
  function _mins(ws: var, items: var): var {
    var colH = {}
    var hasColumn = false
    for (var i = 0; i < items.length; i++) {
      var it = items[i]
      if (it.is_floating || !it.layout || !it.layout.pos_in_scrolling_layout)
        continue
      var col = it.layout.pos_in_scrolling_layout[0]
      if (col === undefined || col === null) continue
      var h = (it.layout.window_size && it.layout.window_size.length > 1)
        ? it.layout.window_size[1] : 0
      if (!colH[col]) colH[col] = 0
      colH[col] += h
      hasColumn = true
    }
    var colMax = 0
    for (var c in colH)
      if (colH[c] > colMax) colMax = colH[c]
    if (colMax <= 0 && hasColumn) colMax = 1

    var selTitle = ""
    var windows = []
    var nItems = items.length
    for (var j = 0; j < nItems; j++) {
      var w = items[j]
      var selected = w.id === ws.active_window_id
      if (selected && w.title)
        selTitle = String(w.title)
      var frac = 0.3
      if (!w.is_floating) {
        if (!hasColumn) {
          frac = 1 / Math.max(1, nItems)
        } else if (colMax > 0) {
          var wh = (w.layout && w.layout.window_size && w.layout.window_size.length > 1)
            ? w.layout.window_size[1] : 0
          frac = Math.min(1, wh / colMax)
        }
      }
      windows.push({
        id: w.id,
        appId: (w.app_id !== undefined && w.app_id !== null) ? String(w.app_id) : "",
        title: (w.title !== undefined && w.title !== null) ? String(w.title) : "",
        selected: selected,
        urgent: !!w.is_urgent,
        floating: !!w.is_floating,
        frac: frac,
        n: nItems
      })
    }
    return {
      id: ws.id,
      idx: ws.idx,
      name: (ws.name !== undefined && ws.name !== null) ? String(ws.name) : "",
      output: (ws.output !== undefined && ws.output !== null) ? String(ws.output) : "",
      active: !!ws.is_active,
      focused: !!ws.is_focused,
      urgent: !!ws.is_urgent,
      count: windows.length,
      selTitle: selTitle,
      activeWinId: (ws.active_window_id !== undefined && ws.active_window_id !== null)
        ? Number(ws.active_window_id) : 0,
      windows: windows
    }
  }

  // ── La consulta puntual ─────────────────────────────────────────────────────
  // Una orden con las DOS mitades separadas por un marcador fijo: el reparto es
  // POR POSICIÓN (0 = workspaces, 2 = windows), nunca por contenido. Los `echo`
  // garantizan las 3 líneas aunque una consulta falle (2>/dev/null = vacía).
  //
  // El aviso que llega con una consulta EN VUELO se apunta (`_again`) en vez de
  // perderse: niri manda ráfagas al mover ventanas (un `WindowLayoutsChanged`
  // por fotograma), y como `query.running = true` sobre un proceso que ya corre
  // es un no-op, el último aviso de la ráfaga se perdía y el estado se quedaba
  // obsoleto hasta la red de seguridad. Con `_again` se lanza exactamente una
  // consulta más al terminar la que estaba corriendo.
  property bool _again: false
  property var _lines: []

  // Un reloj de un solo disparo para relanzar: en `onExited` el proceso puede
  // figurar todavía como corriendo y una asignación directa se perdería.
  Timer {
    id: relaunch
    interval: 1
    onTriggered: query.running = true
  }

  function requestUpdate(): void {
    if (query.running) {
      root._again = true
      return
    }
    query.running = true
  }

  Process {
    id: query
    command: ["sh", "-c",
      "niri msg --json workspaces 2>/dev/null; echo _WS_LINESEP_; "
      + "niri msg --json windows 2>/dev/null"]
    stdout: SplitParser {
      onRead: data => { root._lines.push(data) }
    }
    onExited: (code, status) => {
      root._compute()
      if (root._again) {
        root._again = false
        relaunch.restart()
      }
    }
  }

  // ── Cuándo preguntar ────────────────────────────────────────────────────────
  // reactivo: el event-stream avisa y solo entonces se repregunta. Los eventos
  // que pueden cambiar la lista o cuál está activo son los de espacios (crear,
  // borrar, mover, activar, urgencia) y los de VENTANAS: en niri mover una
  // ventana a un borde crea un espacio, y al cerrar la última ventana de uno el
  // espacio desaparece, así que la lista depende de las dos cosas.
  readonly property var _events: [
    "WorkspacesChanged",
    "WorkspaceActivated",
    "WorkspaceActiveWindowChanged",
    "WorkspaceUrgencyChanged",
    "WindowsChanged",
    "WindowOpenedOrChanged",
    "WindowClosed",
    "WindowLayoutsChanged",
    "OutputsChanged",
    "OutputConfigChanged"
  ]

  // Suscripción al stream ÚNICO (services/NiriEvents.qml): el socket vive una
  // vez para toda la shell; aquí solo la lista de eventos de arriba y el
  // repreguntado.
  Component.onCompleted: {
    NiriEvents.subscribe(root._events, (data) => root.requestUpdate())
    // Estado inicial sin esperar a ningún evento: si la shell arranca con
    // espacios ya puestos, el aviso tiene que salir con ellos y no un segundo
    // después.
    root.requestUpdate()
  }

  // Red de seguridad: repregunta el estado cada 5 s —que si no cambió no
  // publica nada, ver `_sig`—. La reviviscencia del stream vive en NiriEvents.
  Timer {
    interval: 5000
    running: true
    repeat: true
    onTriggered: root.requestUpdate()
  }
}