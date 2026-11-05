import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

import qs.services

// Historial del portapapeles (Mod+V). Diseño en tarjetas, en la línea del
// resto de la shell (Material You / Android 16):
//  - Cabecera: SOLO el buscador en píldora (sin adornos que lo estrechen).
//  - Cada entrada es una tarjeta redondeada; la marcada lleva la barra de
//    acento del borde izquierdo, el tinte y el anillo fino.
//  - Las acciones de una tarjeta son dos ICONOS compactos (copiar y borrar) en
//    el borde derecho, y solo en la tarjeta marcada o bajo el cursor.
//  - El pie junta lo suelto: recuento a la izquierda, ayuda de teclas en el
//    centro y "limpiar todo" (papelera) a la derecha.
//
// Teclado (foco exclusive de la ventana, IslandWindow.keyboardFocus): ↑/↓
// mueven la marca, Enter pega (con wtype) o copia y cierra, Supr borra la
// entrada, Escape cierra. Clic en una tarjeta = Enter; doble clic = copiar.
// Clic en el hueco del panel cierra sin tocar nada.
//
// La funcionalidad (cliphist) vive en services/Clipboard.qml.
Item {
  id: root

  readonly property bool opened: Clipboard.menuActive

  // ── Métricas ──────────────────────────────────────────────────────────────
  readonly property int pad: 20
  readonly property int searchH: 42
  readonly property int gapY: 12
  readonly property int rowH: 60
  readonly property int imgRowH: 140
  readonly property int maxRowH: 220
  readonly property int rowGap: 8

  // Holgura (px) que se deja por delante de la tarjeta marcada al desplazar la
  // lista: la siguiente tarjeta (de alto variable) asoma antes de que la
  // marcada toque el borde. Ver `followCursor`.
  readonly property int scrollMargin: 40

  function activate(entry): void {
    if (Clipboard.hasWtype) Clipboard.paste(entry)
    else Clipboard.copyToClipboard(entry)
  }

  function activateCurrent(): void {
    var i = listView.currentIndex
    if (i >= 0 && i < Clipboard.filteredEntries.length)
      root.activate(Clipboard.filteredEntries[i])
  }

  function removeCurrent(): void {
    var i = listView.currentIndex
    if (i >= 0 && i < Clipboard.filteredEntries.length) {
      Clipboard.remove(Clipboard.filteredEntries[i])
      if (listView.currentIndex >= Clipboard.filteredEntries.length && listView.currentIndex > 0)
        listView.currentIndex--
    }
  }

  // Desplaza la lista lo justo para que la tarjeta marcada se vea con
  // `scrollMargin` px de holgura por delante. Las tarjetas son de alto VARIABLE
  // (60 de base, hasta 220), así que no vale multiplicar el índice por un paso:
  // cuando la tarjeta está instanciada se leen su `y`/`height` reales y la vista
  // se anima hasta el objetivo (`Behavior on contentY`). Antes se usaba
  // `positionViewAtIndex(currentIndex, ListView.Contain)`: mientras la tarjeta
  // ya fuera visible no movía nada, así que la marca se pegaba al borde inferior
  // y solo al rebasarlo la lista saltaba, sin holgura y sin animación.
  function followCursor(): void {
    if (Clipboard.filteredEntries.length === 0) return
    var idx = listView.currentIndex
    var it = listView.itemAtIndex(idx)
    if (it === null) {
      // Fuera del caché (salto grande: filtro o hover lejano). Sin la tarjeta
      // instanciada no hay `y`/`height` que leer, así que se pide a la vista que
      // la traiga; no se le puede añadir la holgura.
      listView.positionViewAtIndex(idx, ListView.Contain)
      return
    }
    var margen = root.scrollMargin
    var viewH = listView.height
    var maxY = Math.max(0, listView.contentHeight - viewH)
    var top = listView.contentY
    var yTop = it.y
    var yBottom = it.y + it.height
    var objetivo = top
    if (yTop < top + margen)               // demasiado arriba: sube la vista
      objetivo = yTop - margen
    else if (yBottom > top + viewH - margen)   // demasiado abajo: baja
      objetivo = yBottom + margen - viewH
    listView.contentY = Math.max(0, Math.min(maxY, objetivo))
  }

  // ── Apertura: cursor al principio y foco en el buscador ───────────────────
  onOpenedChanged: {
    if (root.opened) {
      listView.currentIndex = 0
      searchInput.forceActiveFocus()
    }
  }

  // Guard de foco (igual que el selector de fondos): la (re)activación de la
  // ventana al conceder el teclado pisa el `forceActiveFocus` de apertura;
  // mientras el panel esté abierto se re-afirma en cuanto se pierde.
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

  // Clic en el hueco del panel (fuera de piezas): cierra sin tocar nada.
  MouseArea {
    anchors.fill: parent
    onClicked: Clipboard.close()
  }

  // ── Buscador (píldora a todo lo ancho, como la del selector de fondos) ────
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
      text: Lang.tr("clip.search")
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
      text: Clipboard.query
      onTextChanged: {
        Clipboard.query = text
        listView.currentIndex = 0
      }

      Keys.onUpPressed: (e) => { e.accepted = true; listView.decrementCurrentIndex() }
      Keys.onDownPressed: (e) => { e.accepted = true; listView.incrementCurrentIndex() }
      Keys.onReturnPressed: (e) => { e.accepted = true; root.activateCurrent() }
      Keys.onDeletePressed: (e) => { e.accepted = true; root.removeCurrent() }
      Keys.onEscapePressed: (e) => { e.accepted = true; Clipboard.close() }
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

  // ── Lista de tarjetas ──────────────────────────────────────────────────────
  ListView {
    id: listView
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: footer.top
    anchors.bottomMargin: 10
    clip: true
    spacing: root.rowGap
    boundsBehavior: Flickable.StopAtBounds
    // La navegación es por cursor (↑/↓ y rueda) y la vista lo sigue animada;
    // sin arrastre propio, que pelearía con el `Behavior on contentY`.
    interactive: false
    // Sin seguimiento interno del índice: el desplazamiento lo controla
    // `followCursor` (el resaltado lo pinta el delegate, no un `highlight`), así
    // que no hay dos escritores de `contentY` peleándose.
    highlightFollowsCurrentItem: false
    model: Clipboard.filteredEntries
    currentIndex: 0
    onCurrentIndexChanged: root.followCursor()

    // Deslizamiento suave: el objetivo que calcula `followCursor` se alcanza
    // animándose, en vez de saltar de golpe.
    Behavior on contentY {
      NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
    }

    // Si cambia el alto visible (la isla crece/encoge al abrir), reencuadra la
    // tarjeta marcada para que no se quede fuera.
    onHeightChanged: root.followCursor()

    delegate: Rectangle {
      id: tile
      required property int index
      required property var modelData
      width: ListView.view.width
      // La tarjeta abraza el contenido: 60 de base y hasta 150 con textos
      // largos (unas 5 líneas a este ancho). `previewText` se declara más
      // abajo; la referencia hacia adelante se resuelve diferida.
      height: tile.modelData.isImage ? root.imgRowH
        : Math.min(Math.max(previewText.implicitHeight + 26, root.rowH), root.maxRowH)
      radius: 14
      // Recorta el contenido: con textos largos el Text desbordaba la tarjeta
      // y las líneas se pintaban fuera, amontonadas con las vecinas.
      clip: true

      readonly property bool selected: tile.index === listView.currentIndex
      readonly property bool hovered: tileArea.containsMouse

      // Tarjeta: relleno tenue; la marcada se tiñe de acento y lleva el anillo.
      color: tile.selected ? Qt.alpha(Settings.accent, 0.13)
         : tile.hovered ? Qt.alpha(Settings.foreground, 0.08)
         : Qt.alpha(Settings.foreground, 0.05)
      border.color: tile.selected ? Qt.alpha(Settings.accent, 0.55)
        : Qt.alpha(Settings.foreground, 0.06)
      border.width: 1
      Behavior on color { ColorAnimation { duration: 110 } }
      Behavior on border.color { ColorAnimation { duration: 110 } }

      // Clic/hover de la tarjeta, ANTES del contenido para que las acciones
      // (declaradas después, encima) se queden con sus propios clics.
      MouseArea {
        id: tileArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onContainsMouseChanged: { if (containsMouse) listView.currentIndex = tile.index }
        onClicked: {
          listView.currentIndex = tile.index
          root.activate(tile.modelData)
        }
        onDoubleClicked: {
          listView.currentIndex = tile.index
          Clipboard.copyToClipboard(tile.modelData)
        }
      }

      // Barra de acento del borde izquierdo: la marca de la tarjeta elegida.
      Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height - 24
        radius: 1.5
        color: Settings.accent
        opacity: tile.selected ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
      }

      // Vista previa con salto natural: la tarjeta crece con ella (ver `height`
      // del delegate), sin `maximumLineCount` (colapsaba el interlineado con
      // previews largas). El `clip` de la tarjeta corta lo que pase del tope.
      Text {
        id: previewText
        visible: !tile.modelData.isImage
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.right: actions.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: tile.modelData.preview
        color: tile.selected ? Settings.accent : Settings.foreground
        font.pixelSize: 13
        wrapMode: Text.Wrap
      }

      // Vista previa de imagen: miniatura redondeada + etiqueta con el
      // formato. La ruta llega en diferido (Clipboard.thumbs[id]); mientras
      // tanto, o si el binario no es imagen mostrable, un placeholder.
      Item {
        visible: tile.modelData.isImage
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: actions.left
        anchors.rightMargin: 6
        anchors.top: parent.top
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10

        // Miniatura recortada con esquinas redondas (OpacityMask, como la
        // portada de MediaPanel — `clip` recorta al cuadrado).
        Item {
          id: thumbBox
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: 150
          height: parent.height
          visible: (Clipboard.thumbs[tile.modelData.id] || "") !== ""
            && thumbImg.status !== Image.Error
          layer.enabled: true
          layer.effect: OpacityMask {
            maskSource: Rectangle {
              width: thumbBox.width
              height: thumbBox.height
              radius: 10
            }
          }
          Image {
            id: thumbImg
            anchors.fill: parent
            source: "file://" + (Clipboard.thumbs[tile.modelData.id] || "")
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
          }
        }

        // Placeholder: decodificando o binario no mostrable.
        Rectangle {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: 150
          height: parent.height
          radius: 10
          color: Qt.alpha(Settings.foreground, 0.06)
          border.color: Qt.alpha(Settings.foreground, 0.08)
          border.width: 1
          visible: !thumbBox.visible
          Text {
            anchors.centerIn: parent
            text: thumbImg.status === Image.Error ? "Archivo" : "…"
            color: Settings.muted
            font.pixelSize: thumbImg.status === Image.Error ? 11 : 16
          }
        }

        // Etiqueta: formato, dimensiones y tamaño ("PNG · 1920x1080 · 124 KiB").
        Text {
          anchors.left: parent.left
          anchors.leftMargin: 160
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: tile.modelData.preview
          color: tile.selected ? Settings.accent : Settings.foreground
          font.pixelSize: 13
          elide: Text.ElideRight
        }
      }

      // Acción: solo borrar (papelera), en la marcada o bajo el cursor. Copiar
      // no necesita botón: ya lo hacen Enter, clic y doble clic.
      Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        visible: tile.selected || tile.hovered

        IconButton {
          glyph: Glyphs.mdDelete
          color: Settings.muted
          onClicked: {
            listView.currentIndex = tile.index
            Clipboard.remove(tile.modelData)
          }
        }
      }
    }
  }

  // Rueda del ratón sobre la lista: mueve el cursor una tarjeta por muesca (la
  // vista lo sigue con `followCursor`), igual que en el launcher. Sin botones
  // (`Qt.NoButton`) para no robar los clics de las tarjetas: solo la rueda.
  MouseArea {
    anchors.top: searchBox.bottom
    anchors.topMargin: root.gapY
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: footer.top
    anchors.bottomMargin: 10
    acceptedButtons: Qt.NoButton
    onWheel: (w) => {
      if (w.angleDelta.y > 0) listView.decrementCurrentIndex()
      else listView.incrementCurrentIndex()
    }
  }

  // ── Estados vacíos (cargando / sin nada / sin resultados) ─────────────────
  Text {
    anchors.centerIn: listView
    visible: Clipboard.loading
    text: Lang.tr("clip.loading")
    color: Settings.muted
    font.pixelSize: 12
  }
  Text {
    anchors.centerIn: listView
    visible: !Clipboard.loading && Clipboard.filteredEntries.length === 0
    text: Clipboard.query.trim() === ""
      ? "El historial del portapapeles está vacío"
      : "Sin resultados para \u201C" + Clipboard.query + "\u201D"
    color: Settings.muted
    font.pixelSize: 12
  }

  // Aviso de error (cliphist ausente, base corrupta…), debajo del buscador.
  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    y: searchBox.y + searchBox.height + 6
    width: parent.width - root.pad * 2
    visible: Clipboard.lastError !== ""
    text: Clipboard.lastError
    color: Theme.danger
    font.pixelSize: 11
    wrapMode: Text.Wrap
    horizontalAlignment: Text.AlignHCenter
  }

  // ── Pie: recuento · ayuda de teclas · limpiar todo ─────────────────────────
  RowLayout {
    id: footer
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad - 8   // la papelera trae su propio aire
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 8
    spacing: 4

    Text {
      text: Clipboard.entries.length + (Clipboard.entries.length === 1 ? " elemento" : " elementos")
      color: Settings.muted
      font.pixelSize: 11
    }

    Item { Layout.fillWidth: true }

    Text {
      text: (Clipboard.hasWtype ? "Enter Pegar" : "Enter Copiar") + "  ·  Supr Borrar  ·  Esc Cerrar"
      color: Settings.muted
      font.pixelSize: 11
    }

    Item { Layout.fillWidth: true }

    IconButton {
      visible: Clipboard.entries.length > 0
      glyph: Glyphs.mdDelete
      color: Theme.danger
      onClicked: Clipboard.clearAll()
    }
  }

  // ── Teclado (foco del panel; ver cabecera). Sin QML Shortcut: su destructor
  // segfaulta en el teardown de Qt 6.11; foco + Keys es el patrón de la shell.
  focus: root.opened
  Keys.onUpPressed: (e) => { if (root.opened) { e.accepted = true; listView.decrementCurrentIndex() } }
  Keys.onDownPressed: (e) => { if (root.opened) { e.accepted = true; listView.incrementCurrentIndex() } }
  Keys.onReturnPressed: (e) => { if (root.opened) { e.accepted = true; root.activateCurrent() } }
  Keys.onDeletePressed: (e) => { if (root.opened) { e.accepted = true; root.removeCurrent() } }
  Keys.onEscapePressed: (e) => { if (root.opened) { e.accepted = true; Clipboard.close() } }
}