import QtQuick

import qs.services

// Selector de fondos (Mod+Shift+W): panel con un BUSCADOR por nombre de
// archivo y un CARRUSEL horizontal de previsualizaciones 16:9.
//  - Buscador: filtra por el nombre del archivo (sin distinguir mayúsculas);
//    la pequeña × lo borra.
//  - Carrusel: la previsualización grande centrada es la marcada; a los lados
//    asoma la anterior/siguiente (clic en una asomada la centra).
//  - Cambiar de marcada: flechas ◀/▶ del teclado, rueda del ratón sobre el
//    carrusel o los chevrones del panel. La marcada lleva el anillo de acento
//    (sin punto); es circular: la última vuelve al principio.
//  - Aplicar: clic en la centrada o Intro. El fondo aplicado lleva el punto
//    de estado + anillo; al abrir, la marcada salta al aplicado. Como el
//    listado llega por proceso y suele llegar tarde, el salto se reintenta
//    cuando llega la lista, salvo que el usuario ya haya movido la marcada.
//  - Cerrar sin cambiar: Escape o clic en el hueco del panel fuera de piezas.
//
// Teclado (niri/Wayland): mientras el selector está abierto la ventana toma
// foco exclusive (IslandWindow.keyboardFocus), así las flechas/Intro/Escape
// funcionan en cuanto se abre, sin clic previo. Los atajos de flechas tienen
// prioridad sobre el cursor del texto (moverse por el texto se hace con el
// ratón). Se declaran dos caminos de Keys: en la raíz (foco: opened, cuando
// el foco no está en el buscador) y en el buscador (por si el cuadro los
// traga). Sin QML Shortcut: su destructor segfaulta en el teardown de Qt 6.11.
Item {
  id: root

  readonly property int pad: 24
  readonly property int searchH: 40
  readonly property int gapY: 14

  // Previsualización grande (16:9), fija según el ancho del panel: no depende
  // del tamaño actual del island para que el morph sea estable.
  readonly property int tileW: Math.max(260,
    Math.round((Settings.surfaceSizes.wallpaper.width - root.pad * 2) * 0.68))
  readonly property int tileH: Math.round(root.tileW * 9 / 16)
  readonly property real step: root.tileW * 0.64
  readonly property int centerX: Math.round(Settings.surfaceSizes.wallpaper.width / 2)
  readonly property int carouselTop: root.pad + root.searchH + root.gapY
  readonly property real sideScale: 0.72

  readonly property bool opened: Wallpapers.menuActive

  // Texto del buscador (filtro por nombre de archivo). `cursor` es la marcada
  // entre los fondos que pasan el filtro (columna visible); `count` cuántos
  // pasan; `matchIdx` mapea el índice del modelo → columna visible (-1 oculto).
  property string query: ""
  property int cursor: 0
  property int count: 0
  property var matchIdx: []

  // El usuario ya ha movido la marcada a mano: mientras sea falso, la llegada
  // tardía del listado (el `find` es un proceso) puede recolocar la marcada
  // donde toca sin estorbarle. Antes no había forma de distinguirlo, así que
  // el salto al fondo aplicado se intentaba en el abrir (con la lista aún
  // vacía, no hacía nada) y al llegar la lista NO se repetía: el carrusel se
  // quedaba en el primero de la carpeta, no en el fondo puesto.
  property bool userMoved: false

  function basename(path) {
    const i = path.lastIndexOf("/")
    return i >= 0 ? path.slice(i + 1) : path
  }

  function refreshFilter(jumpToCurrent) {
    const q = root.query.trim().toLowerCase()
    const list = Wallpapers.wallpapers
    const idx = new Array(list.length).fill(-1)
    let col = 0
    const cur = Wallpapers.current
    for (let i = 0; i < list.length; i++) {
      if (q === "" || root.basename(list[i].file).toLowerCase().includes(q)) idx[i] = col++
    }
    root.matchIdx = idx
    root.count = col
    if (jumpToCurrent) {
      // Al abrir, la marcada salta al fondo aplicado (si está en la carpeta).
      let found = -1
      for (let i = 0; i < list.length; i++) {
        if (cur !== "" && list[i].file === cur && idx[i] >= 0) { found = idx[i]; break }
      }
      root.cursor = found >= 0 ? found : 0
    } else if (root.count === 0) {
      root.cursor = -1
    } else if (root.cursor < 0 || root.cursor >= root.count) {
      root.cursor = 0
    }
  }

  // Posición circular: offset MÁS CORTO desde la marcada al tile. Así el
  // carrusel es cerrado (al dar la vuelta, el último pasa al lado contrario y
  // nunca queda un hueco junto a la pieza centrada).
  function wrappedPosition(col, cursor, count) {
    var d = col - cursor
    if (d > count / 2) d -= count
    else if (d <= -count / 2) d += count
    return d
  }

  // Avanza/pasa la marcada una posición (carrusel circular).
  function moveCursor(d) {
    if (root.count <= 0) return
    root.userMoved = true
    root.cursor = (root.cursor + d + root.count) % root.count
  }

  function applyCurrent() {
    if (root.cursor < 0 || root.count === 0) return
    for (let i = 0; i < Wallpapers.wallpapers.length; i++) {
      if (root.matchIdx[i] === root.cursor) {
        Wallpapers.apply(Wallpapers.wallpapers[i].file, true)
        return
      }
    }
  }

  // Clic en una pieza: si ya es la marcada la aplica; si no, la centra.
  function onTileClicked(modelIndex, pos) {
    if (pos === 0) Wallpapers.apply(Wallpapers.wallpapers[modelIndex].file, true)
    else {
      root.userMoved = true
      root.cursor = root.matchIdx[modelIndex]
    }
  }

  // ── Apertura y cambios del catálogo ────────────────────────────────────────
  onOpenedChanged: {
    if (root.opened) {
      root.query = ""
      root.userMoved = false
      root.refreshFilter(true)
      searchInput.forceActiveFocus()
    }
  }
  onQueryChanged: root.refreshFilter(false)
  Component.onCompleted: root.refreshFilter(false)

  // Guard de foco (igual que el launcher): la (re)activación de la ventana al
  // conceder el teclado pisa el `forceActiveFocus` de apertura; mientras el
  // selector esté abierto se re-afirma en cuanto se pierde.
  Timer {
    id: focusGuard
    interval: 60
    repeat: true
    running: root.opened && root.visible
    onTriggered: {
      if (root.opened && root.visible && !searchInput.activeFocus)
        searchInput.forceActiveFocus()
    }
  }

  Connections {
    target: Wallpapers
    // El listado llega por proceso, casi siempre después de abrir el panel: si
    // el usuario aún no ha tocado nada se aprovecha para colocarlo en el fondo
    // que hay puesto (antes se quedaba en el primero de la carpeta). Si ya ha
    // movido la marcada, su posición manda.
    function onWallpapersChanged(): void { root.refreshFilter(!root.userMoved) }
    // El fondo puesto también se averigua por proceso, y llega más tarde: si
    // cambia con el panel abierto (se acaba de aplicar, o lo cambió otro
    // programa), la marcada vuelve al sitio bueno mientras el usuario no haya
    // tocado nada.
    function onCurrentChanged(): void {
      if (root.opened && !root.userMoved) root.refreshFilter(true)
    }
  }

  // Clic en el hueco del panel (fuera de piezas/buscador): cierra sin cambiar.
  MouseArea {
    anchors.fill: parent
    onClicked: Wallpapers.close()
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

    // Marcador de posición (placeholder) dibujado aparte, porque
    // `placeholderColor` no existe en esta versión de Qt: solo se ve cuando
    // el cuadro está vacío y queda por debajo del TextInput (el clic enfoca).
    Text {
      text: Lang.tr("wall.search")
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
      // que las flechas/Intro/Escape sigan perteneciendo al carrusel (ver
      // cabecera: los Keys de la raíz cubren el resto de los casos).
      Keys.onLeftPressed: (e) => { e.accepted = true; root.moveCursor(-1) }
      Keys.onRightPressed: (e) => { e.accepted = true; root.moveCursor(1) }
      Keys.onReturnPressed: (e) => { e.accepted = true; root.applyCurrent() }
      Keys.onEscapePressed: (e) => { e.accepted = true; Wallpapers.close() }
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
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          root.query = ""
          searchInput.forceActiveFocus()
        }
      }
    }
  }

  // ── Carrusel ───────────────────────────────────────────────────────────────
  // Ancho FIJO (el del panel expandido) y centrado en el panel: así las piezas
  // NO se mueven durante el morph (el ancho del island anima 76→700 px y un
  // centro móvil + Behavior de x haría que el carrusel "pasease" a remolque,
  // como le pasaba al chip de la fecha). El shell (clip:true) lo revela al
  // crecer; los desplazamientos del cursor sí se animan (Behavior 240 ms).
  Item {
    id: carousel
    width: Settings.surfaceSizes.wallpaper.width
    height: root.tileH
    anchors.top: parent.top
    anchors.topMargin: root.carouselTop
    anchors.horizontalCenter: parent.horizontalCenter
    clip: true

    // Rueda del ratón: avanza/pasa la marcada. También traga los clics sobre
    // la banda del carrusel (fuera de las piezas) para que no cierren el panel.
    MouseArea {
      anchors.fill: parent
      onWheel: {
        if (wheel.angleDelta.y > 0) root.moveCursor(-1)
        else if (wheel.angleDelta.y < 0) root.moveCursor(1)
      }
    }

    Repeater {
      id: tileRepeater
      model: Wallpapers.wallpapers

      delegate: WallpaperTile {
        required property int index
        required property var modelData

        readonly property int col: root.matchIdx[index] === undefined ? -1 : root.matchIdx[index]
        readonly property bool shown: root.count > 0 && root.cursor >= 0 && col >= 0
        readonly property int pos: shown ? root.wrappedPosition(col, root.cursor, root.count) : -100

        width: root.tileW
        height: root.tileH
        file: modelData.file
        path: modelData.path
        // El punto de estado marca lo que hay REALMENTE puesto (lo que dice el
        // swaybg vivo), no lo que la shell recuerda: así no señala una imagen
        // que no está en pantalla.
        current: modelData.file === Wallpapers.current
        highlighted: shown && pos === 0
        enabled: shown
        // Solo se piden las miniaturas que están a la vista (y una de margen):
        // los originales llegan a 9830x5529, y pedirlos todos a la vez era lo
        // que bloqueaba la GUI al abrir el selector.
        load: shown && Math.abs(pos) <= 2

        x: root.centerX + pos * root.step - root.tileW / 2
        scale: shown ? (pos === 0 ? 1 : root.sideScale) : root.sideScale
        opacity: shown ? (pos === 0 ? 1 : 0.8) : 0
        z: shown ? (pos === 0 ? 2 : 1) : 0

        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        onClicked: root.onTileClicked(index, pos)
      }
    }
  }

  // ── Chevrones prev/next (chip circular, cheurón dibujado) ──────────────────
  // Se llama ChevronButton y NO Chevron a propósito: `Chevron` es el glifo
  // compartido de components/island/Chevron.qml (9.2x5.4, apunta abajo, sin
  // senal). Este es un boton de 36x36 con `clicked`, y llamarlo igual que el
  // glifo es una trampa: si algun dia este fichero importa qs.components.island,
  // el local lo tapa en silencio y el glifo se vuelve inalcanzable aqui.
  component ChevronButton: Rectangle {
    // ¡Ojo con el ámbito! Dentro de un componente inline, `root` resuelve al
    // Item externo del menú, no a este chip. Por eso el MouseArea interno
    // emite `chevron.clicked()` (id propio del componente), nunca `root.clicked()`.
    id: chevron
    property bool prev: false   // true = cheurón hacia atrás (flecha ◀)
    signal clicked()
    width: 36
    height: 36
    radius: 18
    color: chArea.containsMouse
      ? Qt.alpha(Settings.foreground, 0.12)
      : Qt.alpha(Settings.background, 0.55)
    border.color: Qt.alpha(Settings.foreground, 0.22)
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }

    Rectangle {
      anchors.centerIn: parent
      anchors.verticalCenterOffset: -3
      width: 10
      height: 2
      radius: 1
      color: Settings.foreground
      rotation: prev ? -45 : 45
    }
    Rectangle {
      anchors.centerIn: parent
      anchors.verticalCenterOffset: 3
      width: 10
      height: 2
      radius: 1
      color: Settings.foreground
      rotation: prev ? 45 : -45
    }

    MouseArea {
      id: chArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chevron.clicked()
    }
  }

  ChevronButton {
    prev: true
    z: 3
    x: root.pad
    y: root.carouselTop + Math.round((root.tileH - height) / 2)
    onClicked: root.moveCursor(-1)
  }
  ChevronButton {
    z: 3
    x: root.width - root.pad - width
    y: root.carouselTop + Math.round((root.tileH - height) / 2)
    onClicked: root.moveCursor(1)
  }

  // ── Mensajes ───────────────────────────────────────────────────────────────
  // Listando la carpeta: antes se pintaba el aviso de "añade fondos" durante
  // el ratito que tardaba el `find` en devolver la lista, en la primera
  // apertura tras arrancar la shell. Se distingue "aún no lo sé" de "vacía".
  Text {
    anchors.centerIn: parent
    visible: !Wallpapers.ready
    text: Lang.tr("wall.searching")
    color: Settings.muted
    font.pixelSize: 11
  }

  // Sin fondos en la carpeta (y ya se ha comprobado que es así de verdad).
  Text {
    anchors.centerIn: parent
    visible: Wallpapers.ready && Wallpapers.wallpapers.length === 0
    text: Lang.trf("wall.emptyDir", { d: Wallpapers.wallpaperDir })
    color: Settings.muted
    font.pixelSize: 11
    elide: Text.ElideMiddle
    maximumLineCount: 1
  }

  // La búsqueda no encuentra ningún fondo.
  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    y: root.carouselTop + Math.round((root.tileH - height) / 2)
    visible: Wallpapers.ready && Wallpapers.wallpapers.length > 0 && root.count === 0
    text: Lang.trf("wall.noResults", { q: root.query })
    color: Settings.muted
    font.pixelSize: 11
  }

  // Fallo al aplicar (fichero que ya no se puede leer, swaybg que no arranca).
  // El selector se queda abierto en ese caso, así que el aviso va aquí abajo.
  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    y: root.carouselTop + root.tileH + root.gapY
    visible: Wallpapers.lastError !== ""
    text: Wallpapers.lastError
    color: Settings.foreground
    font.pixelSize: 11
  }

  // ── Teclado (solo con el foco del panel; ver cabecera). Sin QML Shortcut:
  // su destructor segfaulta en el teardown de Qt 6.11 (QShortcutMap al cerrar
  // la shell); el foco + Keys es el patrón ya usado en la captura de pantalla.
  focus: root.opened
  Keys.onLeftPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(-1) } }
  Keys.onRightPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(1) } }
  Keys.onReturnPressed: (e) => { if (root.opened && root.count > 0) { e.accepted = true; root.applyCurrent() } }
  Keys.onEscapePressed: (e) => { if (root.opened) { e.accepted = true; Wallpapers.close() } }
}