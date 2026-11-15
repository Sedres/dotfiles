pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Historial del portapapeles (estilo Windows), basado en cliphist.
//  - Recolecta: un vigilante (`wl-paste --watch cliphist store`) mete en la base
//    de datos de cliphist cada cambio del portapapeles. cliphist NO se entera de
//    los copiados por sí solo; sin este proceso `cliphist list` vuelve siempre
//    vacío y el historial parece roto aunque todo lo demás esté bien.
//  - Lista entradas con `cliphist list` (preview).
//  - Al seleccionar, decodifica el contenido completo con `cliphist decode <id>` y
//    lo pone en el portapapeles (wl-copy). Opcionalmente pega con auto-escritura.
//  - Permite borrar una entrada (`cliphist delete <id>`) y limpiar todo (`cliphist wipe`).
Singleton {
  id: root

  readonly property string cliphistBin: "cliphist"
  readonly property string wlCopyBin: "wl-copy"
  readonly property string wlPasteBin: "wl-paste"
  readonly property string wlTypeBin: "wtype"

  // Estado
  property bool loading: false
  property string lastError: ""
  property bool menuActive: false
  readonly property bool isOpen: menuActive
  property bool hasWtype: true

  // Lista de entradas
  property var entries: []
  // Búsqueda
  property string query: ""

  // Entradas filtradas
  readonly property var filteredEntries: {
    if (query.trim() === "") return entries
    var q = query.toLowerCase()
    var out = []
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      var t = (e.preview || e.text || "").toLowerCase()
      if (t.indexOf(q) >= 0) out.push(e)
    }
    return out
  }

  function open(): void {
    if (menuActive) return
    // "Lo último gana": cierra las demás superficies antes de ponernos
    // (services/Surfaces.qml, que tiene la tabla entera). Sin este paso
    // `Surfaces.active` no llega a valer "clipboard" y el panel no se muestra.
    Surfaces.open("clipboard")
    menuActive = true
    query = ""
    lastError = ""
    refresh()
  }

  function close(): void {
    if (!menuActive) return
    menuActive = false
  }

  function toggle(): void {
    if (menuActive) close()
    else open()
  }

  // ── Recolector del historial ───────────────────────────────────────────────
  // `wl-paste --watch <cmd>` ejecuta <cmd> UNA vez por cada cambio de la
  // selección, pasándole el contenido por stdin. Vive mientras viva la shell
  // (`running: true` desde el arranque, no se lanza al abrir el panel), igual
  // que los relojes de BtWatch. Quickshell mata el proceso al recargar/destruir
  // el singleton, así que no se acumulan vigilantes.
  Process {
    id: storeProc
    command: ["setpriv", "--pdeathsig", "TERM", "--", wlPasteBin, "--watch", cliphistBin, "store"]
    running: true
  }

  // Detecta si wtype está disponible (para "Pegar")
  Process {
    id: checkWtype
    command: ["sh", "-c", "command -v wtype >/dev/null 2>&1 && echo yes || echo no"]
    running: true
    stdout: StdioCollector {
      onStreamFinished: {
        root.hasWtype = (text.trim() === "yes")
      }
    }
  }

  // Refresca la lista
  function refresh(): void {
    if (listProc.running) return
    listProc.errText = ""
    root._thumbQueue = []
    root.loading = true
    root.lastError = ""
    listProc.running = true
  }

  // ── Los emojis no se guardan en el historial ───────────────────────────────
  // Al elegir un emoji del selector se copia al portapapeles (para pegarlo) y
  // el vigilante lo metería en el historial, llenándolo de ruido. NO se borra
  // de la base: en cliphist 0.7.0 `delete <id>` no hace nada (exit 0, la
  // entrada sigue) y `delete-query` con un emoji vació la base ENTERA
  // (comprobado). En su lugar se filtra al leer: la entrada nunca llega a
  // `entries` y el panel no la enseña.
  //
  // La comparación es exacta contra el catálogo (services/EmojiData.qml),
  // normalizando el FE0F y los tonos de piel en los dos lados: así "✌️", "✌"
  // y "👍🏻" casan con su base aunque la copia trajera otra forma. Lo que no
  // sea UN emoji suelto (texto con emojis dentro, varios seguidos) se enseña.
  property var _emojiSet: null

  function _normEmoji(s: string): string {
    // A mano con charCodeAt/substr (ES5): Array.from/codePointAt no separan
    // bien los astrales en este motor QML y los tonos no se quitaban.
    var out = ""
    var i = 0
    while (i < s.length) {
      var hi = s.charCodeAt(i)
      var full = hi
      var w = 1
      if (hi >= 0xD800 && hi <= 0xDBFF && i + 1 < s.length) {
        var lo = s.charCodeAt(i + 1)
        if (lo >= 0xDC00 && lo <= 0xDFFF) {
          full = (hi - 0xD800) * 0x400 + (lo - 0xDC00) + 0x10000
          w = 2
        }
      }
      if (full === 0xFE0F) { i += w; continue }                 // variación
      if (full >= 0x1F3FB && full <= 0x1F3FF) { i += w; continue } // tonos
      out += s.substr(i, w)
      i += w
    }
    return out
  }

  function isEmojiOnly(s): bool {
    if (root._emojiSet === null) {
      var set = {}
      var gs = EmojiData.groups
      for (var g = 0; g < gs.length; g++) {
        var items = gs[g].items
        for (var i = 0; i < items.length; i++)
          set[root._normEmoji(items[i][0])] = true
      }
      root._emojiSet = set
    }
    var n = root._normEmoji((s || "").trim())
    return n !== "" && root._emojiSet[n] === true
  }

  // Etiqueta legible para una entrada binaria. El interior es algo como
  // "124 KiB png 1920x1080" (tamaño, formato, dimensiones): se reordena a
  // "PNG · 1920x1080 · 124 KiB". Si el formato no trae nada reconocible se
  // devuelve tal cual y el delegate enseña un placeholder genérico.
  function binaryLabel(inner: string): string {
    var p = inner.trim().split(/\s+/)
    if (p.length < 3) return inner.trim() === "" ? Lang.tr("clip.bindata") : inner.trim()
    var size = p[0] + " " + p[1]
    var fmt = p[2].toUpperCase()
    var dims = p.slice(3).join(" ")
    return fmt + (dims !== "" ? " · " + dims : "") + " · " + size
  }

  // Lista: cliphist list
  //
  // Cada línea es `<id>\t<preview>`: el id va el primero y el resto es la vista
  // previa. El separador es un TAB, no un espacio: partir por el primer espacio
  // metía el principio del contenido dentro del id (para «2\tsudo cat …» el id
  // salía «2\tsudo») y `decode`/`delete` fallaban en cuanto la entrada llevaba
  // un espacio — que es casi siempre.
  //
  // La base vacía no es un fallo: cliphist avisa por stderr («opening db: please
  // store something first»), sale con 1 y aquí eso se traduce a lista vacía.
  //
  // `-preview-width 600`: el preview de serie se corta a 100 caracteres y la
  // tarjeta crece con el contenido hasta 220 px (unas 11 líneas), así se ve
  // gran parte sin abrir nada. El flag va ANTES del subcomando (es de Go:
  // detrás lo ignora y vuelve a 100).
  Process {
    id: listProc
    command: [cliphistBin, "-preview-width", "600", "list"]
    running: false
    property string errText: ""
    stdout: StdioCollector {
      onStreamFinished: {
        root.loading = false
        try {
          var lines = text.replace(/\r\n/g, "\n").split("\n")
          var out = []
          for (var i = 0; i < lines.length; i++) {
            var l = lines[i]
            if (l.trim() === "") continue
            var sp = l.indexOf("\t")
            if (sp < 0) continue
            var id = l.substring(0, sp).trim()
            var prev = l.substring(sp + 1)
            if (prev.length > 0 && prev.charAt(prev.length - 1) === "\r") prev = prev.slice(0, -1)
            // Binario (p. ej. una imagen: "[[ binary data 124 KiB png 1920x1080 ]]").
            // Se enseña con miniatura en vez de texto; el detalle sirve de
            // etiqueta buscable ("png" la encuentra).
            var bin = prev.match(/^\[\[ binary data ([^\]]*)\]\]$/)
            if (bin !== null) {
              var detail = root.binaryLabel(bin[1])
              out.push({ id: id, preview: detail, text: detail, isImage: true })
              if (!root.thumbs[id]) root._thumbQueue.push({ id: id })
              continue
            }
            // Los emojis sueltos no se guardan en el historial (ver arriba).
            if (root.isEmojiOnly(prev)) continue
            out.push({
              id: id,
              preview: prev,
              text: prev,
              // Explícito y necesario: sin este campo `visible: modelData.isImage`
              // recibe `undefined` en el delegate, el Item de imagen se muestra
              // y su etiqueta pinta encima del texto (el "duplicado").
              isImage: false
            })
          }
          root.entries = out
          Qt.callLater(root._pumpThumbs)
        } catch (e) {
          root.lastError = Lang.tr("clip.err.read")
          root.entries = []
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var e = text.trim()
        // El aviso de base vacía es el estado normal en un arranque limpio.
        if (e !== "" && e.indexOf("please store something first") < 0)
          listProc.errText = e
      }
    }
    onExited: (code) => {
      root.loading = false
      if (root.entries.length === 0 && listProc.errText !== "")
        root.lastError = Lang.trf("clip.err.readDetail", { e: listProc.errText })
    }
  }

  property string _pendingDecodeId: ""
  property bool _pendingAutoPaste: false

  // Miniaturas de imágenes: id → ruta del fichero decodificado. Se REASIGNA
  // el objeto entero al añadir (los cambios dentro de un `var` no avisan y el
  // Image del delegate no recargaría).
  property var thumbs: ({})
  property var _thumbQueue: []
  readonly property string thumbDir: Quickshell.env("HOME") + "/.cache/quickshell/shell/clip-thumbs"

  function thumbPath(id): string {
    return root.thumbDir + "/" + String(id).replace(/[^0-9A-Za-z_-]/g, "") + ".bin"
  }

  function _pumpThumbs(): void {
    if (thumbProc.running) return
    while (root._thumbQueue.length > 0) {
      var next = root._thumbQueue.shift()
      if (!next || !next.id) continue
      thumbProc.entryId = next.id
      thumbProc.running = true
      return
    }
  }

  function copyToClipboard(entry): void {
    if (!entry || !entry.id) return
    if (entry.isImage) copyImage(entry.id)
    else decodeAndCopy(entry.id, false)
  }

  function paste(entry): void {
    if (!entry || !entry.id) return
    // wtype solo sabe teclear: una imagen no se "pega" sola, se copia para
    // pegarla a mano donde toque.
    if (entry.isImage) { copyToClipboard(entry); return }
    decodeAndCopy(entry.id, true)
  }

  function remove(entry): void {
    if (!entry || !entry.id) return
    delProc.entryId = entry.id
    delProc.running = true
  }

  function clearAll(): void {
    wipeProc.running = true
  }

  function decodeAndCopy(id, autoPaste): void {
    root._pendingDecodeId = id
    root._pendingAutoPaste = autoPaste
    root.lastError = ""
    copyProc.running = true
  }

  // Copia una entrada al portapapeles. Se hace con una tubería de shell
  // (`cliphist decode ID | wl-copy -n`) y NO escribiendo en el stdin de un
  // wl-copy propio: wl-copy lee stdin HASTA EOF antes de servir la selección,
  // y Quickshell.Process no expone forma de cerrar ese canal, así que el dato
  // se quedaba a medias y el portapapeles no cambiaba nunca. En la tubería el
  // EOF llega solo al terminar `decode`, wl-copy bifurca y el proceso sale al
  // instante (de ahí el close/refresh de onExited). El `$0` es el id.
  Process {
    id: copyProc
    command: ["sh", "-c", "cliphist decode \"$0\" | wl-copy -n", root._pendingDecodeId]
    running: false
    onExited: (code) => { root.onCopyDone(code) }
  }

  function onCopyDone(code): void {
    if (code === 0) {
      if (root._pendingAutoPaste && root.hasWtype) {
        wtypeProc.running = true
      } else {
        Qt.callLater(root.close)
      }
      Qt.callLater(root.refresh)
    } else {
      root.lastError = Lang.tr("clip.err.copy")
    }
  }

  function copyImage(id): void {
    root._pendingAutoPaste = false
    root.lastError = ""
    copyImageProc.entryId = id
    copyImageProc.running = true
  }

  // Copia una IMAGEN al portapapeles con su tipo MIME real. wl-copy infiere el
  // tipo del contenido, pero con bytes binarios infiere texto y la imagen no
  // se podría pegar en ningún sitio: se olfatea con `file` y se pasa con -t.
  // Todo en un solo `sh` sobre un temporal (decode → file → wl-copy → rm).
  Process {
    id: copyImageProc
    property string entryId: ""
    command: ["sh", "-c", 'f=$(mktemp /tmp/clipimg.XXXXXX) && cliphist decode "$0" > "$f" && wl-copy -t "$(file --mime-type -b "$f")" < "$f"; rc=$?; rm -f "$f"; exit $rc', entryId]
    running: false
    onExited: (code) => { root.onCopyDone(code) }
  }

  // Decodifica una entrada de imagen a su miniatura en disco (una por id).
  // Va en cola: un proceso que bombea la siguiente al salir la anterior.
  Process {
    id: thumbProc
    property string entryId: ""
    command: ["sh", "-c", 'd="$0"; mkdir -p "$d" && cliphist decode "$1" > "$d/$1.bin"', thumbDir, entryId]
    running: false
    onExited: (code) => {
      if (code === 0 && thumbProc.entryId !== "")
        root.thumbs = Object.assign({}, root.thumbs, { [thumbProc.entryId]: root.thumbPath(thumbProc.entryId) })
      Qt.callLater(root._pumpThumbs)
    }
  }

  Process {
    id: wtypeProc
    command: [wlTypeBin, "-M", "ctrl", "v", "-m", "ctrl"]
    running: false
    onExited: (code) => {
      Qt.callLater(root.close)
    }
  }

  // OJO: `cliphist delete` NO acepta el id por argumento (`cliphist delete 137`
  // no hace nada, exit 0): lo lee por STDIN (ver `delete(dbPath, os.Stdin)` en
  // el fuente). De ahí la tubería; sin ella el botón/papelera y Supr no
  // borraban nunca.
  Process {
    id: delProc
    property string entryId: ""
    command: ["sh", "-c", 'printf "%s" "$0" | cliphist delete', entryId]
    running: false
    onExited: (code) => {
      Qt.callLater(root.refresh)
    }
  }

  Process {
    id: wipeProc
    command: ["sh", "-c", 'cliphist wipe; [ -n "$0" ] && rm -rf "$0"; mkdir -p "$0"', thumbDir]
    running: false
    onExited: (code) => {
      root.thumbs = {}
      root._thumbQueue = []
      Qt.callLater(root.refresh)
    }
  }
}
