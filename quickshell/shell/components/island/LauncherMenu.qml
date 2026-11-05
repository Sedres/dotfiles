import QtQuick

import qs.services

// Lanzador de aplicaciones del island (Mod+Space): buscador arriba + lista
// vertical de aplicaciones (icono + nombre en cada fila), con la misma
// estética chip del selector de fondos (sin icon-font: la lupa y el × están
// dibujados).
//  - Al abrir, el buscador recibe el foco y se puede teclear directamente;
//    ↑/↓ mueven el cursor por la lista, Enter abre, Escape cierra.
//  - Clic en una app la abre; clic en el hueco del panel cierra el launcher.
//  - La lista es un `ListView` de una columna: con más apps de las que caben
//    en el panel se desplaza sola para mantener la app del cursor a la vista,
//    dejando siempre un margen de filas por delante (las apps ocultas asoman
//    antes de que el cursor toque el borde) y deslizándose con animación en vez
//    de saltar de golpe (también con la rueda del ratón).
Item {
  id: root

  readonly property bool opened: Launcher.menuActive

  readonly property int pad: 24
  readonly property int searchH: 40
  readonly property int gapY: 14
  readonly property int rowH: 54
  readonly property int rowGap: 4
  readonly property int rowStep: rowH + rowGap

  // Filas que se dejan por delante del cursor antes de desplazar la vista. Con
  // 1, la lista empieza a moverse cuando aún queda una fila oculta por debajo
  // (o por encima), así las apps que no caben asoman antes de que el cursor
  // llegue al borde en vez de quedarse pegado al filo.
  readonly property int scrollMargin: 1

  property string query: ""
  property var appList: []        // apps que pasan el filtro (recortadas)
  property var displayList: []    // lista unificada: acciones especiales + apps
  property int count: displayList.length
  property int cursor: -1         // índice dentro de displayList

  // ── Filtro: coincide con el nombre o el Exec (a minúsculas) ───────────────
  // `mantenerCursor` solo lo usa el re-escaneo de la lista de apps: al cambiar
  // `apps` (cada 2 min con el panel abierto) el cursor se queda EN LA MISMA app
  // en vez de saltar al principio. Sin eso, instalar algo con el launcher abierto
  // te devolvía el cursor al primer resultado a los 2 minutos de mirar.
  // Si esa app ya no está en la lista (o el filtro la excluye), al principio, que
  // es lo único razonable.
  // Construye la lista de acciones especiales según la consulta. Devuelve un
  // array de objetos {kind:"action", title, subtitle, glyph, action}.
  function buildSpecials(qRaw: string): var {
    var res = []
    var q = qRaw.trim()
    var ql = q.toLowerCase()

    // Comandos rápidos: prefijo ">". Lista de superficies/acciones disponibles.
    if (ql.indexOf(">") === 0) {
      var resto = ql.slice(1).trim()
      var cmds = [
        {k:"settings",  t:"Panel de ajustes",        s:"niri + shell",          g:"\uf013", a:"open:settings"},
        {k:"calc",      t:"Calculadora",             s:"abrir la calculadora",  g:"\uf1ec", a:"open:calc"},
        {k:"clipboard", t:"Portapapeles",            s:"historial de copias",   g:"\uf0ea", a:"open:clipboard"},
        {k:"emoji",     t:"Selector de emoji",       s:"insertar emoji",        g:"\uf118", a:"open:emoji"},
        {k:"screenshot",t:"Captura de pantalla",     s:"región / ventana / OCR",g:"\uf030", a:"open:screenshot"},
        {k:"power",     t:"Menú de energía",         s:"apagar / reiniciar / suspender", g:"\uf011", a:"open:power"},
        {k:"wallpaper", t:"Selector de fondos",      s:"cambiar fondo",         g:"\uf03e", a:"open:wallpaper"},
        {k:"media",     t:"Reproductor de medios",   s:"MPRIS",                 g:"\uf001", a:"open:media"},
        {k:"today",     t:"Vista «hoy»",             s:"agenda del día",        g:"\uf073", a:"open:today"},
        {k:"record",    t:"Grabador de pantalla",    s:"config / cuenta / control", g:"\uf03d", a:"open:record"},
        {k:"chrono",    t:"Temporizador",            s:"config / cuenta / control", g:"\uf017", a:"open:chrono"}
      ]
      for (var i = 0; i < cmds.length; i++) {
        if (resto === "" || cmds[i].k.indexOf(resto) != -1 || cmds[i].t.toLowerCase().indexOf(resto) != -1) {
          res.push({kind:"action", title:cmds[i].t, subtitle:cmds[i].s, glyph:cmds[i].g, action:cmds[i].a})
        }
      }
      return res
    }

    // Búsqueda web: prefijos con espacio.
    var web = null
    var webQuery = ""
    var prefixes = [
      {p:"g ",   name:"Google",   url:"https://www.google.com/search?q="},
      {p:"google ", name:"Google", url:"https://www.google.com/search?q="},
      {p:"yt ",  name:"YouTube",  url:"https://www.youtube.com/results?search_query="},
      {p:"youtube ", name:"YouTube", url:"https://www.youtube.com/results?search_query="},
      {p:"w ",   name:"Wikipedia",url:"https://es.wikipedia.org/w/index.php?search="},
      {p:"wiki ",name:"Wikipedia",url:"https://es.wikipedia.org/w/index.php?search="},
      {p:"gh ",  name:"GitHub",   url:"https://github.com/search?q="},
      {p:"github ", name:"GitHub", url:"https://github.com/search?q="},
      {p:"ddg ", name:"DuckDuckGo", url:"https://duckduckgo.com/?q="}
    ]
    for (var w = 0; w < prefixes.length; w++) {
      if (ql.indexOf(prefixes[w].p) === 0) { web = prefixes[w]; webQuery = q.slice(prefixes[w].p.length).trim(); break }
    }
    if (web !== null && webQuery !== "") {
      res.push({kind:"action", title:"Buscar en " + web.name + ": " + webQuery,
        subtitle:"abrir en el navegador", glyph:"\uf002",
        action:"search:" + web.url + encodeURIComponent(webQuery)})
    }

    // Calculadora inline: solo dígitos/operadores/paréntesis/punto.
    if (/^[\d\s\.\+\-\*\/\(\)\^%]+$/.test(q) && /\d/.test(q) && /[\+\-\*\/\^%]/.test(q)) {
      var expr = q.replace(/\^/g, "**")
      var result = ""
      try { result = String(eval(expr)) } catch (e) { result = "" }
      if (result !== "" && result !== "NaN" && result !== "Infinity" && result !== "-Infinity") {
        res.push({kind:"action", title:q + " = " + result, subtitle:"copiar resultado / abrir calculadora",
          glyph:"\uf1ec", action:"calc:" + q})
      }
    }

    // Runner de comandos: prefijo "!" o "$".
    if (ql.indexOf("!") === 0 || ql.indexOf("$") === 0) {
      var cmd = q.slice(1).trim()
      if (cmd !== "") {
        res.push({kind:"action", title:"Ejecutar: " + cmd, subtitle:"en la terminal",
          glyph:"\uf120", action:"run:" + cmd})
      }
    }

    return res
  }

  function refreshFilter(mantenerCursor: bool): void {
    var q = root.query.trim().toLowerCase()
    var specials = root.buildSpecials(root.query.trim())
    var out = []
    for (var s = 0; s < specials.length; s++) out.push(specials[s])
    for (var i = 0; i < Launcher.apps.length; i++) {
      var app = Launcher.apps[i]
      if (q === "" || app.name.toLowerCase().indexOf(q) != -1
          || app.exec.toLowerCase().indexOf(q) != -1) {
        out.push({kind:"app", app:app})
      }
    }
    var previa = (mantenerCursor && root.cursor >= 0 && root.cursor < root.displayList.length)
      ? (root.displayList[root.cursor].kind === "app" ? root.displayList[root.cursor].app.id : root.displayList[root.cursor].action) : null
    root.appList = out  // se mantiene por compatibilidad (no usado por el modelo)
    root.displayList = out
    root.cursor = out.length > 0 ? 0 : -1
    if (previa !== null) {
      for (var j = 0; j < out.length; j++) {
        var key = (out[j].kind === "app") ? out[j].app.id : out[j].action
        if (key === previa) { root.cursor = j; return }
      }
    }
  }

  function moveCursor(delta: int): void {
    if (root.count === 0) return
    var next = root.cursor + delta
    if (next < 0) next = 0
    if (next >= root.count) next = root.count - 1
    root.cursor = next
  }

  // Desplaza la lista lo justo para que la app del cursor se vea SIEMPRE con
  // `scrollMargin` filas de holgura por delante. Antes se usaba
  // `positionViewAtIndex(cursor, ListView.Contain)`: mientras la fila ya fuera
  // visible no movía nada, así que el cursor se pegaba al borde inferior y solo
  // al rebasarlo la lista brincaba una fila entera, de golpe. Ahora el objetivo
  // se calcula sobre `contentY` (que el `Behavior` del ListView anima) y las
  // apps ocultas entran de forma continua y suave.
  function followCursor(): void {
    if (root.count === 0) return
    var paso = root.rowStep
    var margen = root.scrollMargin * paso
    var maxY = Math.max(0, list.contentHeight - list.height)
    var top = list.contentY
    var filaTop = root.cursor * paso
    var filaBottom = filaTop + root.rowH
    var objetivo = top
    if (filaTop < top + margen)          // demasiado arriba: sube la vista
      objetivo = filaTop - margen
    else if (filaBottom > top + list.height - margen)  // demasiado abajo: baja
      objetivo = filaBottom + margen - list.height
    list.contentY = Math.max(0, Math.min(maxY, objetivo))
  }

  function launchCurrent(): void {
    if (root.cursor < 0 || root.cursor >= root.count) return
    root.launchItem(root.displayList[root.cursor])
  }

  // Ejecuta un elemento de displayList (app o acción especial).
  function launchItem(item: var): void {
    if (item === undefined || item === null) return
    if (item.kind === "app") {
      Launcher.launch(item.app)
      return
    }
    if (item.kind !== "action") return
    Launcher.close()
    var a = item.action
    if (a.indexOf("open:") === 0) {
      var name = a.slice(5)
      if (name === "settings") {
        Quickshell.execDetached(["sh", "-c", "~/.config/quickshell/settings-panel/scripts/settings-panel.sh toggle"])
      } else if (name === "calc") {
        Calculator.open()
      } else if (name === "clipboard") {
        Clipboard.open()
      } else if (name === "emoji") {
        Emoji.open()
      } else if (name === "screenshot") {
        Screenshot.open()
      } else if (name === "power") {
        Power.open()
      } else if (name === "wallpaper") {
        Wallpapers.open()
      } else if (name === "media") {
        Media.open()
      } else if (name === "today") {
        Today.open()
      } else if (name === "record") {
        Record.openMenu()
      } else if (name === "chrono") {
        Chrono.openConfig()
      }
    } else if (a.indexOf("search:") === 0) {
      var url = a.slice(7)
      Quickshell.execDetached(["sh", "-c", "xdg-open '" + url.replace(/'/g, "'\\''") + "'"])
    } else if (a.indexOf("calc:") === 0) {
      var expr = a.slice(5)
      Calculator.expr = expr
      Calculator.open()
    } else if (a.indexOf("run:") === 0) {
      var cmd = a.slice(4)
      Quickshell.execDetached(["sh", "-c", Settings.terminalCmd + " -e " + cmd])
    }
  }

  // ── Apertura: foco inmediato en el buscador, como en el selector de fondos ─
  onOpenedChanged: {
    if (root.opened) {
      root.query = ""
      root.refreshFilter(false)
      searchInput.forceActiveFocus()
      root.cursor = root.count > 0 ? 0 : -1
    }
  }

  // Guard de foco: el `forceActiveFocus` de apertura lo pisa la (re)activación
  // de la ventana cuando el compositor concede el teclado (el foco forzado no
  // sobrevive a la activación de Qt, que restaura según `focus:` de la cadena).
  // Mientras el launcher esté abierto se re-afirma el foco en cuanto se pierde,
  // para que el buscador (y por él ↑/↓/Intro/Escape) funcionen siempre.
  Timer {
    id: focusGuard
    interval: 60
    repeat: true
    // Solo con el panel EFECTIVAMENTE visible: la copia del island sigue
    // instanciada en el estilo extendido (oculta), y su guardia llamaba a
    // `forceActiveFocus()` sobre un ítem invisible. Eso no enfoca nada: QUITA
    // el foco de la ventana. Con las dos copias abiertas —la oculta del island
    // y la de ExtendedSurfaces— se turnaban cada 60 ms y el buscador visible
    // nunca llegaba a quedarse con el teclado.
    running: root.opened && root.visible
    onTriggered: {
      if (root.opened && root.visible && !searchInput.activeFocus)
        searchInput.forceActiveFocus()
    }
  }
  onQueryChanged: root.refreshFilter(false)
  onCursorChanged: root.followCursor()
  Component.onCompleted: root.refreshFilter(false)

  // Si el listado de apps llega con el panel ya abierto, se refresca la lista.
  Connections {
    target: Launcher
    function onAppsChanged(): void { root.refreshFilter(true) }
  }

  // Clic en el hueco del panel (fuera de apps/buscador): cierra el launcher.
  MouseArea {
    anchors.fill: parent
    onClicked: Launcher.close()
  }

  // ── Buscador ───────────────────────────────────────────────────────────────
  Rectangle {
    id: searchBox
    anchors.top: parent.top
    anchors.topMargin: root.pad
    anchors.horizontalCenter: parent.horizontalCenter
    width: root.width - root.pad * 2
    height: root.searchH
    radius: root.searchH / 2
    color: Qt.alpha(Settings.foreground, 0.07)
    border.color: searchInput.activeFocus
      ? Qt.alpha(Settings.accent, 0.6)
      : Qt.alpha(Settings.foreground, 0.12)
    border.width: 1
    Behavior on border.color { ColorAnimation { duration: 120 } }

    // Traga los clics fuera del cuadro de texto (para que no cierren el panel).
    MouseArea { anchors.fill: parent }

    // Lupa dibujada (círculo hueco + mango), sin depender de icon-font.
    Item {
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      width: 16
      height: 16
      Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        width: 11
        height: 11
        radius: 5.5
        color: "transparent"
        border.color: Settings.muted
        border.width: 1.5
      }
      Rectangle {
        width: 7
        height: 1.5
        radius: 0.75
        color: Settings.muted
        rotation: 45
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -1
        anchors.bottomMargin: 0.5
      }
    }

    // Marcador de posición dibujado aparte (sin `placeholderColor` en este Qt).
    Text {
      text: Lang.tr("launch.search")
      color: Settings.muted
      font.pixelSize: 13
      elide: Text.ElideRight
      visible: searchInput.text === ""
      anchors.left: parent.left
      anchors.leftMargin: 36
      anchors.right: parent.right
      anchors.rightMargin: 36
      anchors.verticalCenter: parent.verticalCenter
    }

    TextInput {
      id: searchInput
      anchors.left: parent.left
      anchors.leftMargin: 36
      anchors.right: parent.right
      anchors.rightMargin: 36
      anchors.verticalCenter: parent.verticalCenter
      color: Settings.foreground
      font.pixelSize: 13
      selectByMouse: true
      text: root.query
      onTextChanged: root.query = text

      // Si el cuadro llegara a tragarse las teclas, se interceptan aquí para
      // que las flechas ↑/↓/Intro/Escape sigan perteneciendo a la lista (los
      // Keys de la raíz cubren el resto de los casos). ←/→ se dejan
      // libres para editar el texto.
      Keys.onUpPressed: (e) => { e.accepted = true; root.moveCursor(-1) }
      Keys.onDownPressed: (e) => { e.accepted = true; root.moveCursor(1) }
      Keys.onReturnPressed: (e) => { e.accepted = true; root.launchCurrent() }
      Keys.onEscapePressed: (e) => { e.accepted = true; Launcher.close() }
    }

    // Botón × (borrar la búsqueda): dos barras dibujadas.
    Item {
      visible: root.query !== ""
      anchors.right: parent.right
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      width: 24
      height: 24
      Rectangle {
        anchors.centerIn: parent
        width: 11
        height: 2
        radius: 1
        color: Settings.muted
        rotation: 45
      }
      Rectangle {
        anchors.centerIn: parent
        width: 11
        height: 2
        radius: 1
        color: Settings.muted
        rotation: -45
      }
      MouseArea {
        anchors.fill: parent
        onClicked: searchInput.text = ""
      }
    }
  }

  // ── Lista de aplicaciones ──────────────────────────────────────────────────
  ListView {
    id: list
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.pad
    model: root.appList
    spacing: root.rowGap
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: false        // la navegación es por cursor (↑/↓ y rueda)
    delegate: tileDelegate

    // Deslizamiento suave: al rebasar el margen, `followCursor` cambia el
    // objetivo y la vista lo alcanza animándose, en vez de saltar de golpe.
    Behavior on contentY {
      NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }

    // Si el panel cambia de alto (la isla crece/encoge al abrir), reencuadra la
    // fila del cursor para que no se quede fuera.
    onHeightChanged: root.followCursor()
  }

  // Rueda del ratón sobre la lista: mueve el cursor (que a su vez desplaza la
  // vista con `followCursor`). Sin botones (`Qt.NoButton`) para no robar los
  // clics de las apps: solo se queda con la rueda.
  MouseArea {
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.pad
    acceptedButtons: Qt.NoButton
    onWheel: (w) => { root.moveCursor(w.angleDelta.y > 0 ? -1 : 1) }
  }

  Component {
    id: tileDelegate

    // ── Una app: chip con icono/inicial + nombre ─────────────────────────────
    Rectangle {
      id: tile
      required property int index
      required property var modelData
      width: root.width - root.pad * 2
      height: root.rowH
      radius: 12
      color: "transparent"
      border.color: "transparent"
      border.width: 1

      readonly property bool selected: tile.index === root.cursor

      // Marco de selección: resalta el cursor (teclado o hover).
      Behavior on color { ColorAnimation { duration: 90 } }
      onSelectedChanged: {
        tile.color = tile.selected ? Qt.alpha(Settings.accent, 0.14) : "transparent"
        tile.border.color = tile.selected ? Qt.alpha(Settings.accent, 0.55) : "transparent"
      }
      Component.onCompleted: tile.color = tile.selected ? Qt.alpha(Settings.accent, 0.14) : "transparent"
      // Hover: coloca el cursor en esta app.
      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onContainsMouseChanged: { if (containsMouse) root.cursor = tile.index }
        onClicked: root.launchItem(tile.modelData)
      }

      // Icono de la app (ruta resuelta del tema) o chip con la inicial.
      Item {
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 38
        height: 38

        Rectangle {
          anchors.fill: parent
          radius: 10
          color: Qt.alpha(Settings.foreground, 0.09)
          border.color: Qt.alpha(Settings.foreground, 0.10)
          border.width: 1
          visible: icon.source === "" || icon.status !== Image.Ready
        }

        Text {
          anchors.centerIn: parent
          text: tile.modelData.kind === "action"
            ? tile.modelData.glyph
            : String((tile.modelData.kind === "app" ? tile.modelData.app.name : "")).charAt(0).toUpperCase()
          color: tile.modelData.kind === "action" ? Settings.accent : Settings.foreground
          font.family: tile.modelData.kind === "action" ? Theme.fontSymbols : ""
          font.pixelSize: tile.modelData.kind === "action" ? 20 : 16
          font.weight: Font.DemiBold
          visible: tile.modelData.kind === "action"
            || (icon.source === "" || icon.status !== Image.Ready)
        }

        Image {
          id: icon
          anchors.fill: parent
          anchors.margins: 6
          fillMode: Image.PreserveAspectFit
          // `icon` ya viene listo para `Image.source` desde Launcher: o una URL
          // `image://icon/<nombre>` del tema, o `file://` de una ruta, o "".
          source: (tile.modelData.kind === "app" && tile.modelData.app.icon !== "")
            ? tile.modelData.app.icon : ""
          visible: status === Image.Ready
        }
      }

      // Nombre de la app, recortado a una línea.
      Text {
        anchors.left: parent.left
        anchors.leftMargin: 58
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: tile.modelData.kind === "app"
          ? tile.modelData.app.name
          : (tile.modelData.title + (tile.modelData.subtitle ? "  —  " + tile.modelData.subtitle : ""))
        color: tile.selected ? Settings.accent : Settings.foreground
        font.pixelSize: 13
        elide: Text.ElideRight
      }
    }
  }

  // Estado sin resultados (nada coincide con la búsqueda).
  Text {
    visible: root.count === 0
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY + 40
    anchors.horizontalCenter: parent.horizontalCenter
    text: root.query === ""
      ? "Cargando aplicaciones…"
      : "Sin resultados para \u201C" + root.query + "\u201D"
    color: Settings.muted
    font.pixelSize: 12
  }

  // Aviso de la última app que no se pudo lanzar (típicamente: no hay ninguna
  // terminal instalada). Va debajo del buscador y encima de la lista, con el
  // color de peligro, y desaparece en cuanto se elige otra app o se vuelve a
  // abrir (`Launcher.lastError` se limpia entonces). Sin esto el fallo era
  // invisible: `sh -c "foot -e vim"` contra un binario inexistente se pierde en
  // silencio y el launcher parece roto sin decir por qué.
  Rectangle {
    visible: Launcher.lastError !== ""
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.horizontalCenter: parent.horizontalCenter
    width: aviso.implicitWidth + 28
    height: 30
    radius: 15
    color: Qt.alpha(Theme.danger, 0.12)
    border.color: Qt.alpha(Theme.danger, 0.45)
    border.width: 1

    Text {
      id: aviso
      anchors.centerIn: parent
      width: parent.width - 28
      text: Launcher.lastError
      color: Theme.danger
      font.pixelSize: 12
      elide: Text.ElideRight
      horizontalAlignment: Text.AlignHCenter
    }
  }

  // ── Teclado: ↑/↓/Intro/Escape del menú (si el buscador no los traga).
  // Sin QML Shortcut: su destructor segfaulta en el teardown de Qt 6.11
  // (QShortcutMap al cerrar la shell); el foco + Keys es el patrón ya usado
  // en la captura de pantalla.
  focus: root.opened
  Keys.onUpPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(-1) } }
  Keys.onDownPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(1) } }
  Keys.onReturnPressed: (e) => { if (root.opened && root.count > 0) { e.accepted = true; root.launchCurrent() } }
  Keys.onEscapePressed: (e) => { if (root.opened) { e.accepted = true; Launcher.close() } }
}