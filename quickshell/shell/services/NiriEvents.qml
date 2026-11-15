pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// El ÚNICO `niri event-stream` de la shell.
//
// Antes Fullscreen y Workspaces abrían cada uno el suyo (dos procesos
// permanentes con el mismo `isRelevant`, la misma reviviscencia y el mismo
// temporizador de seguridad): dos lecturas del mismo socket para el mismo
// chorro de eventos. Aquí vive el socket una vez y cada servicio se suscribe
// con SU lista de eventos y SU callback; lo que hace cada uno al avisar
// (repreguntar outputs, workspaces…) sigue en su servicio.
//
// Reglas:
//  - El callback recibe la línea tal cual (`{"<Evento>": {...}}`).
//  - Los suscriptores de hoy son singletons y viven lo que la shell: no hay
//    baja (y no hace falta).
//  - El estado inicial NO sale de aquí: cada servicio repregunta lo suyo al
//    arrancar (si la shell nace con un fullscreen puesto, tiene que empezar
//    escondida sin esperar al primer evento).
Singleton {
  id: root

  // [{ events: [...], onEvent: fn }], en orden de alta.
  property var _subs: []

  // Alta. Devuelve el índice por si algún día hace falta la baja.
  function subscribe(events: var, onEvent: var): int {
    root._subs = root._subs.concat([{ events: events, onEvent: onEvent }])
    return root._subs.length - 1
  }

  function _dispatch(data: string): void {
    for (var i = 0; i < root._subs.length; i++) {
      var s = root._subs[i]
      for (var j = 0; j < s.events.length; j++) {
        if (data.indexOf('"' + s.events[j] + '"') >= 0) {
          s.onEvent(data)
          break
        }
      }
    }
  }

  Process {
    id: stream
    command: ["setpriv", "--pdeathsig", "TERM", "--", "niri", "msg", "--json", "event-stream"]
    // `running` hay que pedirlo expresamente: en Quickshell un Process no
    // arranca solo.
    running: true
    stdout: SplitParser {
      onRead: data => root._dispatch(data)
    }
    onExited: (code, status) => root._revive.restart()
  }

  // Autoreparación: si el stream muere (niri se reinicia o recarga su
  // config), se revive solo. El repreguntado periódico del ESTADO sigue en
  // cada servicio (su temporizador de 5 s), que es quien sabe qué preguntar.
  Timer {
    id: _revive
    interval: 2000
    onTriggered: { if (!stream.running) stream.running = true }
  }

  Component.onCompleted: { if (!stream.running) stream.running = true }
}
