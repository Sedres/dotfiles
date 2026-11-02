pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Selector de emojis (Mod+.), estilo Win+. Bajo el mismo techo que el
// historial del portapapeles:
//  - Abre con Mod+.: buscador + categorías + rejilla de emojis.
//  - Elegir uno lo COPIA al portapapeles (wl-copy) y cierra; luego se pega
//    con Ctrl+V donde se quiera.
//  - Sin wtype instalado no hay auto-pegado (igual que el historial): copiar
//    y pegar a mano es el camino que funciona siempre.
//
// Los datos viven en services/EmojiData.qml (lista curada con palabras clave);
// aquí solo el estado (abierto, búsqueda, categoría) y el copiado.
Singleton {
  id: root

  readonly property string wlCopyBin: "wl-copy"

  // Estado
  property bool menuActive: false
  readonly property bool isOpen: menuActive
  property string lastError: ""
  property string query: ""
  property string category: ""   // id de EmojiData.groups, "" = todas

  // Entradas que pasan categoría + texto: [[emoji, keywords], ...].
  // La comparación ignora acentos y mayúsculas en los dos lados: "corazon"
  // encuentra "corazón" (las keywords CLDR llevan tilde y casi nadie la
  // escribe). `normalize("NFD")` separa letra y tilde; el rango U+0300–U+036F
  // las quita.
  function norm(s: string): string {
    return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
  }

  // El filtro es una función PURA sobre (texto, categoría) para poder
  // reutilizarlo desde el popup compacto del formulario de eventos
  // (components/island/EmojiPop.qml), que busca con su propio texto y sin
  // categorías sin tocar el estado de este selector grande.
  function search(q: string, category: string): var {
    var n = root.norm(q.trim())
    var out = []
    var gs = EmojiData.groups
    for (var g = 0; g < gs.length; g++) {
      if (category !== "" && gs[g].id !== category) continue
      var items = gs[g].items
      for (var i = 0; i < items.length; i++) {
        if (n === "" || root.norm(items[i][1]).indexOf(n) >= 0)
          out.push(items[i])
      }
    }
    return out
  }

  readonly property var filteredEntries: root.search(root.query, root.category)

  function open(): void {
    if (menuActive) return
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    Surfaces.open("emoji")
    menuActive = true
    query = ""
    category = ""
    lastError = ""
  }

  function close(): void {
    if (!menuActive) return
    menuActive = false
  }

  function toggle(): void {
    if (menuActive) close()
    else open()
  }

  // Copia el emoji al portapapeles y cierra. Misma tubería que Clipboard
  // (`printf | wl-copy -n` en vez de `Process.write()`); el porqué vive en
  // un solo sitio (services/Clipboard.qml, `copyProc`).
  function choose(entry): void {
    if (!entry || !entry[0]) return
    root._pending = entry[0]
    root.lastError = ""
    copyProc.running = true
  }

  property string _pending: ""

  Process {
    id: copyProc
    command: ["sh", "-c", "printf '%s' \"$0\" | wl-copy -n", root._pending]
    running: false
    onExited: (code) => {
      if (code === 0) {
        Qt.callLater(root.close)
      } else {
        root.lastError = Lang.tr("emoji.err.copy")
      }
    }
  }
}
