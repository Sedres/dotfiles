import QtQuick

import qs.services

// Popup COMPACTO de emojis para insertarlos en el campo que lo abre (el título
// de un evento del calendario), sin pasar por el selector de siempre (Mod+.).
// Ese selector ocupa toda la píldora y, al abrirse, cierra la vista «hoy» y con
// ella el formulario a medias; aquí solo se quiere meter un emoji en el título,
// así que este vive DENTRO del formulario y no toca las superficies: nada se
// cierra.
//
//  - Buscador + rejilla; al elegir emite `picked(emoji)` y se cierra.
//  - Flechas mueven la marca por la rejilla y Enter elige, como en el grande.
//  - Escape o un clic fuera (lo cierra el anfitrión) cierran sin elegir.
//  - Es opaco a propósito: mientras está abierto tapa el formulario de debajo
//    (es una elección puntual, no una capa permanente). De ahí que traiga su
//    propio MouseArea de fondo, para que el clic dentro no se escape al
//    anfitrión y lo cierre.
//  - El anfitrión decide el tamaño y el sitio; aquí el ancho manda (el número
//    de columnas sale del ancho real, así sirve igual con el título a toda la
//    banda).
Item {
  id: root

  signal picked(string emoji)

  property bool showing: false

  // El popup solo existe en pantalla mientras se pide: oculto no tapa el
  // formulario, pero sus hijos siguen vivos (ocultar no destruye), así que
  // abrir/cerrar es barato y no rehace la rejilla.
  visible: root.showing

  readonly property int pad: 10
  readonly property int searchH: 30
  readonly property int cell: 40

  // Texto del buscador. Es una propiedad propia (y no `searchInput.text` leído
  // desde el binding), para no depender del orden de declaración: el binding de
  // `results` va antes que el buscador y así no depende de que exista todavía.
  property string query: ""

  // El modelo es una función pura del buscador: al teclear, la rejilla se
  // rehace sola. Sin categorías: en el popup se busca, no se navega.
  readonly property var results: Emoji.search(root.query, "")
  readonly property int columns: Math.max(1, Math.floor((width - root.pad * 2) / root.cell))

  // Al abrir: búsqueda en blanco, marca al principio y foco al buscador. El foco
  // va aquí (y no en `open()`) porque solo funciona con el popup ya visible, que
  // es justo lo que cambia `showing` (patrón de EmojiPanel/ClipboardPanel).
  onShowingChanged: {
    if (root.showing) {
      root.query = ""
      searchInput.text = ""
      grid.currentIndex = 0
      searchInput.forceActiveFocus()
    }
  }

  function open(): void {
    root.showing = true
  }

  function close(): void {
    root.showing = false
  }

  function choose(entry): void {
    if (!entry || !entry[0]) return
    // Cerrar ANTES de avisar: el anfitrión inserta al recibir `picked` (y ahí
    // devuelve el foco al título); con el popup ya cerrado no compiten.
    root.close()
    root.picked(entry[0])
  }

  function chooseCurrent(): void {
    if (grid.currentIndex >= 0 && grid.currentIndex < root.results.length)
      root.choose(root.results[grid.currentIndex])
  }

  function moveCursor(dx: int, dy: int): void {
    var n = root.results.length
    if (n === 0) return
    var i = grid.currentIndex + dx + dy * root.columns
    if (i < 0) i = 0
    if (i >= n) i = n - 1
    grid.currentIndex = i
  }

  function followCursor(): void {
    if (root.results.length === 0) return
    grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
  }

  // ── Fondo del tema + traga-clics ───────────────────────────────────────────
  // `Settings.surface` es translúcido con cristal y opaco sin él.
  Rectangle {
    anchors.fill: parent
    radius: 12
    color: Settings.surface
    border.color: Settings.glassActive ? Settings.glassEdge : Qt.alpha(Settings.foreground, 0.12)
    border.width: 1
    MouseArea { anchors.fill: parent }
  }

  // ── Buscador (píldora) ─────────────────────────────────────────────────────
  Rectangle {
    id: searchBox
    anchors.top: parent.top
    anchors.topMargin: root.pad
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: root.searchH
    radius: height / 2
    color: Qt.alpha(Settings.foreground, 0.07)
    border.color: searchInput.activeFocus
      ? Qt.alpha(Settings.accent, 0.6)
      : Qt.alpha(Settings.foreground, 0.12)
    border.width: 1
    Behavior on border.color { ColorAnimation { duration: 120 } }

    Text {
      text: Lang.tr("emoji.pop.search")
      color: Settings.muted
      font.pixelSize: 12
      elide: Text.ElideRight
      visible: searchInput.text === ""
      anchors.left: parent.left
      anchors.leftMargin: 12
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
    }

    TextInput {
      id: searchInput
      anchors.left: parent.left
      anchors.leftMargin: 12
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      color: Settings.foreground
      font.pixelSize: 12
      selectByMouse: true
      onTextChanged: { root.query = text; grid.currentIndex = 0 }
      // Las flechas mueven por la rejilla y Enter elige, como en el selector
      // grande: el buscador no “come” las teclas.
      Keys.onUpPressed: (e) => { e.accepted = true; root.moveCursor(0, -1) }
      Keys.onDownPressed: (e) => { e.accepted = true; root.moveCursor(0, 1) }
      Keys.onLeftPressed: (e) => { e.accepted = true; root.moveCursor(-1, 0) }
      Keys.onRightPressed: (e) => { e.accepted = true; root.moveCursor(1, 0) }
      Keys.onReturnPressed: (e) => { e.accepted = true; root.chooseCurrent() }
      Keys.onEscapePressed: (e) => { e.accepted = true; root.close() }
    }
  }

  // ── Rejilla ────────────────────────────────────────────────────────────────
  GridView {
    id: grid
    anchors.top: searchBox.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.pad
    clip: true
    cellWidth: root.cell
    cellHeight: root.cell
    boundsBehavior: Flickable.StopAtBounds
    model: root.results
    currentIndex: 0
    onCurrentIndexChanged: root.followCursor()

    delegate: Item {
      id: cell
      required property var modelData
      required property int index
      width: root.cell
      height: root.cell

      Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 8
        color: (cell.index === grid.currentIndex) ? Qt.alpha(Settings.accent, 0.22)
          : (cellArea.containsMouse ? Qt.alpha(Settings.foreground, 0.10) : "transparent")
      }
      Text {
        anchors.centerIn: parent
        text: cell.modelData[0]
        font.family: "Noto Color Emoji"
        font.pixelSize: 22
      }
      MouseArea {
        id: cellArea
        anchors.fill: parent
        hoverEnabled: true
        onContainsMouseChanged: { if (containsMouse) grid.currentIndex = cell.index }
        onClicked: root.choose(cell.modelData)
      }
    }
  }

  Text {
    anchors.centerIn: grid
    visible: root.results.length === 0
    text: Lang.tr("emoji.pop.none")
    color: Settings.muted
    font.pixelSize: 11
  }
}
