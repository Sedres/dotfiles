pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// ¿Qué outputs quedan TAPADOS por una ventana a pantalla completa?
//
// niri ESCONDE la capa del island cuando una ventana fullscreen la cubre (por
// eso en un YouTube a pantalla completa no se ve ni el pill ni el OSD). Es un
// corte instantáneo del compositor: la shell no recibe ningún aviso, así que si
// quiere animarse al salir de pantalla completa tiene que saberlo por su cuenta.
// Eso es lo que hace este servicio: mira el estado de niri y publica qué outputs
// están cubiertos, para que IslandWindow deslice la shell ANTES de que niri la
// corte y la devuelva entrando desde arriba al salir.
//
// ── Para qué sirve ────────────────────────────────────────────────────────────
// Detectar el fullscreen es solo la mitad del trabajo: la ENTRADA (al salir de
// pantalla completa la shell baja desde arriba) sí se ve y se anima. La SALIDA
// no puede verse nunca por este motivo, porque no es la shell la que se retira:
// es el compositor, que desmonta la capa en el mismo fotograma. Ver el detalle
// en `occluded` de IslandWindow.qml.
//
// ── Cómo se detecta ───────────────────────────────────────────────────────────
// niri no tiene un evento "fullscreen": el IPC solo expone `outputs`, `windows`
// y `workspaces`. La señal es geométrica y es inequívoca: una ventana a
// pantalla completa es la que mide lo mismo que el output (1920×1080), mientras
// que una ventana normal—even aploquiada— nunca llega ahí (la más grande que
// vimos fue 1900×1012, con los huecos y márgenes del layout). Se exige además
// que su workspace sea el ACTIVO de ese output: un fullscreen en un workspace
// que no se está viendo no tapa la capa.
//
// OJO con `niri msg --json outputs`: en niri 26.04 devuelve un OBJETO indexado
// por nombre de output, no un array como en versiones anteriores. Por eso
// `forEachOutput` acepta las dos formas en vez de asumir una.
//
// ── Coste ─────────────────────────────────────────────────────────────────────
// reactivo, no un poll: se escucha `niri msg --json event-stream` y solo se
// repreguntan las tres cosas cuando niri avisa de que algo cambió de sitio. Es
// un proceso de larga vida, como el de Screenshot.qml.
Singleton {
  id: root

  // Nombres de los outputs con una ventana a pantalla completa encima. Vacío =
  // la shell se ve con normalidad.
  property var covered: []

  readonly property bool anyCovered: root.covered.length > 0

  function covers(outputName: string): bool {
    if (outputName === undefined || outputName === null || outputName === "")
      return false
    for (var i = 0; i < root.covered.length; i++) {
      if (root.covered[i] === outputName)
        return true
    }
    return false
  }

  // `niri msg --json outputs` cambió de array a objeto indexado por nombre
  // entre versiones; se acepta cualquiera de las dos formas.
  function forEachOutput(j: var, fn: var): void {
    if (Array.isArray(j)) {
      for (var i = 0; i < j.length; i++)
        fn(j[i]);
    } else {
      for (var k in j)
        fn(j[k]);
    }
  }

  property var _lines: []

  // Una consulta puede tardar ~150-300 ms, y niri avisa por el event-stream en
  // CADA fotograma mientras una ventana se anima (al entrar/salir de pantalla
  // completa llegan ráfagas de `WindowLayoutsChanged`). Durante ese tiempo
  // `query.running = true` es un NO-OP porque el proceso ya está corriendo, así
  // que el aviso se perdía y el estado se quedaba obsoleto hasta que pasaba la
  // red de seguridad de 5 s. Con `_again` el aviso NO se pierde: se apunta y, al
  // terminar la consulta en vuelo, se lanza exactamente UNA más (una por ráfaga,
  // no una por fotograma).
  property bool _again: false

  // Timer de un solo disparo para relanzar la consulta. Hace falta en vez de
  // poner `query.running = true` directo aquí porque en `onExited` el proceso
  // puede que todavía figure como corriendo: la asignación se perdería y
  // volveríamos al retraso de 5 s.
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

  // Tres consultas, una línea cada una, separadas por un marcador fijo: el
  // reparto es POR POSICIÓN (0 = outputs, 2 = windows, 4 = workspaces), nunca
  // por contenido, porque un nombre de output o un título de ventana jamás
  // pueden parecer el marcador. Los `echo` garantizan las 5 líneas aunque una
  // consulta falle (2>/dev/null = línea vacía).
  Process {
    id: query
    command: ["sh", "-c",
      "niri msg --json outputs 2>/dev/null; echo _FS_LINESEP_; "
      + "niri msg --json windows 2>/dev/null; echo _FS_LINESEP_; "
      + "niri msg --json workspaces 2>/dev/null"]
    stdout: SplitParser {
      onRead: data => { root._lines.push(data); }
    }
    onExited: (code, status) => {
      root.recompute()
      if (root._again) {
        root._again = false
        relaunch.restart()
      }
    }
  }

  // ── Recalcular qué outputs están cubiertos ────────────────────────────────
  function recompute(): void {
    var lines = root._lines
    root._lines = []
    if (lines.length < 5)
      return

    // output name → tamaño lógico en píxeles
    var sizes = {}
    try {
      root.forEachOutput(JSON.parse(lines[0]), function (o) {
        if (o && o.name !== undefined && o.logical)
          sizes[o.name] = o.logical;
      });
    } catch (e) { /* sin outputs: nada queda cubierto */ }

    // workspace id → output, y output → workspace activo en ese output
    var wsOutput = {}
    var wsActive = {}
    try {
      var ws = JSON.parse(lines[4]);
      for (var i = 0; i < ws.length; i++) {
        wsOutput[ws[i].id] = ws[i].output;
        if (ws[i].is_active)
          wsActive[ws[i].output] = ws[i].id;
      }
    } catch (e) { /* sin workspaces: nada activo */ }

    var hit = []
    try {
      var wins = JSON.parse(lines[2]);
      for (var i = 0; i < wins.length; i++) {
        var w = wins[i];
        if (!w || w.workspace_id === undefined)
          continue;
        var out = wsOutput[w.workspace_id];
        if (out === undefined)
          continue;
        // Solo la ventana del workspace que se está VIENDO tapa la capa.
        if (wsActive[out] !== w.workspace_id)
          continue;
        var lg = sizes[out];
        var sz = w.layout ? w.layout.window_size : null;
        if (!lg || !sz)
          continue;
        // Un output va una sola vez aunque lo tapen VARIAS ventanas a la vez:
        // niri permite que dos ventanas estén a pantalla completa en el mismo
        // workspace, y `covered` es una lista de outputs, no de ventanas.
        if (sz[0] >= lg.width && sz[1] >= lg.height && hit.indexOf(out) < 0)
          hit.push(out);
      }
    } catch (e) { /* sin ventanas: nada cubre */ }

    // Se publica SOLO si cambia: IslandWindow escucha `covered`, así que
    // republicar un array nuevo en cada consulta (la red de seguridad pregunta
    // cada 5 s aunque nada haya cambiado) abriría animaciones en bucle.
    var changed = hit.length !== root.covered.length
    if (!changed) {
      for (var i = 0; i < hit.length; i++) {
        if (hit[i] !== root.covered[i]) {
          changed = true;
          break;
        }
      }
    }
    if (changed)
      root.covered = hit;
  }

  // ── Cuándo recalcular ──────────────────────────────────────────────────────
  // reactivo: niri avisa por su event-stream y solo entonces se repregunta.
  // Se filtra por tipo de evento porque `WindowLayoutsChanged` llega en cada
  // fotograma mientras una ventana se mueve o se redimensiona, y repreguntar en
  // cada uno sería tirar procesos sin necesidad (cada consulta son 3 `niri msg`).
  // El stormwater lo acota `requestUpdate` (una consulta en vuelo + una
  // apalabrada), pero el filtro evita directamente la mayoría.
  //
  // La lista sale de los nombres que emite niri 26.04 (sacados del binario):
  // los que pueden cambiar la respuesta son los de ventanas, los de workspace
  // (el filtro es "solo el workspace ACTIVO de ese output") y los de output
  // (el tamaño con el que se compara viene de ahí). `WorkspaceActivated` y
  // `WindowOpenedOrChanged` faltaban en la lista, y por eso un cambio de
  // workspace no llegaba a repreguntar nada: el estado se quedaba obsoleto
  // hasta la red de seguridad de 5 s, con la shell escondida y sin aceptar
  // clics todo ese rato. `OutputsChanged` es el nombre de versiones anteriores;
  // `OutputConfigChanged`, el de ahora.
  readonly property var _events: [
    "WindowsChanged",
    "WindowLayoutsChanged",
    "WindowOpenedOrChanged",
    "WorkspacesChanged",
    "WorkspaceActivated",
    "WorkspaceActiveWindowChanged",
    "OutputConfigChanged",
    "OutputsChanged"
  ]

  // Suscripción al stream ÚNICO (services/NiriEvents.qml): el socket vive una
  // vez para toda la shell; aquí solo la lista de eventos de arriba y el
  // repreguntado. (`running` lo pide NiriEvents: en Quickshell un Process no
  // arranca solo.)
  Component.onCompleted: {
    NiriEvents.subscribe(root._events, (data) => root.requestUpdate())
    // Estado inicial: en el arranque se pregunta UNA vez sin esperar a que niri
    // mande ningún evento (si la shell arranca con un fullscreen ya puesto, la
    // shell tiene que empezar escondida y no aparecer un frame antes de ocultarse).
    root.requestUpdate()
  }

  // Red de seguridad: repregunta el estado cada 30 s (si nada ha cambiado,
  // `recompute` no publica nada y no hay coste). La reviviscencia del stream
  // vive en NiriEvents.
  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: root.requestUpdate()
  }
}
