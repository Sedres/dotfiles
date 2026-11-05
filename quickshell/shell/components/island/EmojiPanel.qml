import QtQuick
import QtQuick.Layouts

import qs.services

// Selector de emojis (Mod+.), con la misma estética del panel del portapapeles:
// buscador en píldora, fila de categorías y rejilla de emojis grandes.
//  - Elegir uno lo copia al portapapeles y cierra (luego Ctrl+V donde toque).
//  - ↑/↓/←/→ mueven la marca por la rejilla, Enter elige, Escape cierra.
//  - Clic en un emoji = Enter. Clic en el hueco del panel cierra sin copiar.
//
// La fuente de los glifos es "Noto Color Emoji" (a color); el resto del texto,
// la normal de la shell. Los datos viven en services/EmojiData.qml.
Item {
  id: root

  readonly property bool opened: Emoji.menuActive

  // ── Métricas ──────────────────────────────────────────────────────────────
  readonly property int pad: 20
  readonly property int searchH: 42
  readonly property int gapY: 10
  readonly property int catH: 32
  readonly property int cell: 52

  // Columnas de la rejilla según el ancho real del panel.
  readonly property int columns: Math.max(1, Math.floor((width - root.pad * 2) / root.cell))

  function activate(entry): void {
    Emoji.choose(entry)
  }

  function activateCurrent(): void {
    var i = grid.currentIndex
    if (i >= 0 && i < Emoji.filteredEntries.length)
      root.activate(Emoji.filteredEntries[i])
  }

  function moveCursor(dx: int, dy: int): void {
    var n = Emoji.filteredEntries.length
    if (n === 0) return
    var c = root.columns
    var i = grid.currentIndex + dx + dy * c
    if (i < 0) i = 0
    if (i >= n) i = n - 1
    grid.currentIndex = i
  }

  function followCursor(): void {
    if (Emoji.filteredEntries.length === 0) return
    grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
  }

  // ── Apertura: cursor al principio y foco en el buscador ───────────────────
  onOpenedChanged: {
    if (root.opened) {
      grid.currentIndex = 0
      searchInput.forceActiveFocus()
    }
  }

  // Guard de foco (igual que el portapapeles): la (re)activación de la ventana
  // al conceder el teclado pisa el `forceActiveFocus` de apertura.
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

  // Clic en el hueco del panel (fuera de piezas): cierra sin copiar.
  MouseArea {
    anchors.fill: parent
    onClicked: Emoji.close()
  }

  // ── Buscador (píldora a todo lo ancho) ─────────────────────────────────────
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

    Text {
      text: Lang.tr("emoji.search")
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
      text: Emoji.query
      onTextChanged: {
        Emoji.query = text
        grid.currentIndex = 0
      }

      Keys.onUpPressed: (e) => { e.accepted = true; root.moveCursor(0, -1) }
      Keys.onDownPressed: (e) => { e.accepted = true; root.moveCursor(0, 1) }
      Keys.onLeftPressed: (e) => { e.accepted = true; root.moveCursor(-1, 0) }
      Keys.onRightPressed: (e) => { e.accepted = true; root.moveCursor(1, 0) }
      Keys.onReturnPressed: (e) => { e.accepted = true; root.activateCurrent() }
      Keys.onEscapePressed: (e) => { e.accepted = true; Emoji.close() }
    }

    // Botón × (borrar la búsqueda): dos barras dibujadas.
    Item {
      visible: searchInput.text !== ""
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
          searchInput.text = ""
          searchInput.forceActiveFocus()
        }
      }
    }
  }

  // ── Categorías: chips en fila con scroll horizontal ────────────────────────
  Flickable {
    id: catRow
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: root.catH
    contentWidth: catContent.width
    clip: true
    flickableDirection: Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds

    Row {
      id: catContent
      height: parent.height
      spacing: 8

      // "Todas" + una por grupo de EmojiData.
      Repeater {
        model: [{ id: "", name: "Todo" }].concat(EmojiData.groups)

        delegate: Rectangle {
          required property var modelData
          height: root.catH - 4
          width: catLabel.implicitWidth + 26
          radius: (root.catH - 4) / 2
          color: Emoji.category === modelData.id
            ? Qt.alpha(Settings.accent, 0.18)
            : Qt.alpha(Settings.foreground, 0.06)
          border.color: Emoji.category === modelData.id
            ? Qt.alpha(Settings.accent, 0.55)
            : Qt.alpha(Settings.foreground, 0.08)
          border.width: 1
          Behavior on color { ColorAnimation { duration: 110 } }

          Text {
            id: catLabel
            anchors.centerIn: parent
            text: modelData.name
            color: Emoji.category === modelData.id ? Settings.accent : Settings.muted
            font.pixelSize: 12
            font.weight: Emoji.category === modelData.id ? Font.DemiBold : Font.Normal
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              Emoji.category = modelData.id
              grid.currentIndex = 0
            }
          }
        }
      }
    }
  }

  // ── Rejilla de emojis ──────────────────────────────────────────────────────
  GridView {
    id: grid
    anchors.top: catRow.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: footer.top
    anchors.bottomMargin: 10
    clip: true
    cellWidth: root.cell
    cellHeight: root.cell
    boundsBehavior: Flickable.StopAtBounds
    model: Emoji.filteredEntries
    currentIndex: 0
    onCurrentIndexChanged: root.followCursor()

    delegate: Item {
      id: cellItem
      required property int index
      required property var modelData
      width: GridView.view.cellWidth
      height: GridView.view.cellHeight

      readonly property bool selected: cellItem.index === grid.currentIndex
      readonly property bool hovered: cellArea.containsMouse

      Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: 12
        color: cellItem.selected ? Qt.alpha(Settings.accent, 0.16)
           : cellItem.hovered ? Qt.alpha(Settings.foreground, 0.08)
           : "transparent"
        border.color: cellItem.selected ? Qt.alpha(Settings.accent, 0.55) : "transparent"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 100 } }

        Text {
          anchors.centerIn: parent
          text: cellItem.modelData[0]
          font.family: "Noto Color Emoji"
          font.pixelSize: 28
        }
      }

      MouseArea {
        id: cellArea
        anchors.fill: parent
        hoverEnabled: true
        onContainsMouseChanged: { if (containsMouse) grid.currentIndex = cellItem.index }
        onClicked: {
          grid.currentIndex = cellItem.index
          root.activate(cellItem.modelData)
        }
      }
    }
  }

  // ── Estados vacíos ─────────────────────────────────────────────────────────
  Text {
    anchors.centerIn: grid
    visible: Emoji.filteredEntries.length === 0
    text: Emoji.query.trim() === ""
      ? "No hay emojis en esta categoría"
      : "Sin resultados para \u201C" + Emoji.query + "\u201D"
    color: Settings.muted
    font.pixelSize: 12
  }

  // Aviso de error, debajo del buscador.
  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    y: searchBox.y + searchBox.height + 6
    width: parent.width - root.pad * 2
    visible: Emoji.lastError !== ""
    text: Emoji.lastError
    color: Theme.danger
    font.pixelSize: 11
    wrapMode: Text.Wrap
    horizontalAlignment: Text.AlignHCenter
  }

  // ── Pie: recuento + ayuda de teclas ────────────────────────────────────────
  RowLayout {
    id: footer
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 14
    spacing: 10

    Text {
      text: Emoji.filteredEntries.length + (Emoji.filteredEntries.length === 1 ? " emoji" : " emojis")
      color: Settings.muted
      font.pixelSize: 11
    }

    Item { Layout.fillWidth: true }

    Text {
      text: Lang.tr("emoji.hint")
      color: Settings.muted
      font.pixelSize: 11
    }
  }

  // ── Teclado (foco del panel). Sin QML Shortcut: su destructor segfaulta en
  // el teardown de Qt 6.11; foco + Keys es el patrón de la shell.
  focus: root.opened
  Keys.onUpPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(0, -1) } }
  Keys.onDownPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(0, 1) } }
  Keys.onLeftPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(-1, 0) } }
  Keys.onRightPressed: (e) => { if (root.opened) { e.accepted = true; root.moveCursor(1, 0) } }
  Keys.onReturnPressed: (e) => { if (root.opened) { e.accepted = true; root.activateCurrent() } }
  Keys.onEscapePressed: (e) => { if (root.opened) { e.accepted = true; Emoji.close() } }
}