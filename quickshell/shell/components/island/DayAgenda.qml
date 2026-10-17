import QtQuick
import qs.services

// AGENDA del DÍA ELEGIDO, el contenido de la banda que se despliega bajo el
// carrusel. Es la parte "qué hago" del sistema de eventos y la única que se
// escribe: aquí se ven los eventos del día que marca el carrusel, y desde aquí se
// crean, editan y borran.
//  - Cabecera: el día ("Hoy · sábado 26"), el recuento y el [+ Nuevo] que abre el
//    formulario. El botón vive aquí y no junto al carrusel a propósito: el +
//    siempre significa "en el día que estás viendo".
//  - Filas: sin cajas. Una raya fina de 2 px con el color del evento, la hora
//    (o "Todo el día") en columna fija, el título y la línea de detalle (lugar y
//    notas) cuando los hay, un filete de 1 px que separa las filas, y ni fondo
//    ni papelera hasta que pasas el cursor por encima: la lista se lee como un
//    listado, no como cinco botones. Clic en la fila = editar; la papelera
//    borra, y el borrado se puede deshacer desde la barra de abajo.
//  - Hasta 5 filas a la vez; con más, la lista scrollea con la rueda dentro del
//    MISMO alto y la banda de los galones avisa de lo que queda. El alto de la banda es fijo, así que un
//    día con 12 eventos no mueve nada (era justo lo que pasaba antes, cuando la
//    altura de la agenda dependía del nº de eventos).
Item {
  id: root

  readonly property string day: Today.selectedDate
  readonly property var list: Events.eventsFor(root.day)
  readonly property int count: root.list.length
  readonly property int rowH: 42
  readonly property int maxRows: 5
  readonly property bool hasMore: root.count > root.maxRows
  // Márgenes por dentro de la banda: el contenido no toca los bordes de la
  // tarjeta (la cabecera pegada al filo y las filas de borde a borde era lo que
  // hacía que el gestor pareciera amontonado).
  readonly property int padH: 14
  readonly property int padTop: 10
  readonly property int padBottom: 10
  // Alto de la cabecera (día + recuento). El de la lista sale de los márgenes
  // y del separador: 288 − 10 (arriba) − 24 − 1 − 6 (hueco) − 10 (abajo) = 237,
  // de los que la banda de los galones se lleva 15 y quedan 222 para cinco filas de 42
  // (218) con 4 de margen.
  readonly property int headH: 24

  // Cabecera: el día elegido. "Hoy · sábado 26" cuando es hoy o mañana (que es
  // cuando de verdad se mira), el día de la semana si está en el mes visible y
  // el día largo completo si es de otro mes (mismo criterio que el resto de
  // cabeceras del sistema, en Today.dayTitle).
  readonly property string dayLabel: Today.dayTitle(root.day)

  // ── Cabecera de la banda ──────────────────────────────────────────────────
  Item {
    id: head
    anchors.top: parent.top
    anchors.topMargin: root.padTop
    anchors.left: parent.left
    anchors.leftMargin: root.padH
    anchors.right: parent.right
    anchors.rightMargin: root.padH
    height: root.headH

    Text {
      anchors.left: parent.left
      anchors.right: countLabel.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      text: root.dayLabel
      color: Settings.accent
      font.pixelSize: 13
      font.weight: Font.DemiBold
      elide: Text.ElideRight
      textFormat: Text.PlainText
    }

    // El recuento se ancla por su DERECHA al botón (antes por la izquierda, y
    // sin ancla derecha: crecía hacia la derecha encima del [+ Nuevo], que es
    // justo lo que se veía —"8 eventos" detrás del botón).
    Text {
      id: countLabel
      anchors.right: addBtn.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      text: root.count > 0 ? Today.eventsWord(root.count) : ""
      color: Settings.muted
      font.pixelSize: 11
      visible: root.count > 0
      textFormat: Text.PlainText
    }

    // Crear en el día elegido. Un cuadro propio (más pequeño que el IconButton de
    // 36 de las cabeceras) porque aquí el botón va al final de una línea de texto.
    Item {
      id: addBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 26
      height: 24
      visible: !Today.editorOpen

      Rectangle {
        anchors.fill: parent
        radius: 8
        color: Qt.alpha(Settings.accent, addHover.hovered ? 0.26 : 0.14)
        border.color: Qt.alpha(Settings.accent, addHover.hovered ? 0.70 : 0.40)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }
      }
      // Sin desplazamiento: en esta fuente los glifos de Material llenan
      // exactamente su caja de avance (tinta 0..1192 de un avance de 1192), así
      // que centrar el texto ya centra la tinta. Antes había aquí un +1 que lo
      // empujaba a la derecha y por eso el icono se veía torcido.
      Text {
        anchors.centerIn: parent
        text: String.fromCodePoint(0xF0415)   // md-plus
        color: Settings.accent
        font.family: Theme.fontSymbols
        font.pixelSize: 13
        textFormat: Text.PlainText
      }
      HoverHandler {
        id: addHover
        cursorShape: Qt.PointingHandCursor
      }
      TapHandler {
        onTapped: Today.openNew()
      }
    }
  }

  // Separador bajo la cabecera: separa el "qué día" de "qué hay". Lleva 4 px de
  // aire por arriba a propósito: el [+ Nuevo] mide justo el alto de la cabecera
  // (24), así que pegado al filete su borde inferior caía sobre la raya y el +
  // parecía estar encima del separador. El margen de la lista se recorta en la
  // misma medida (6 → 2) para que el alto de la lista no cambie.
  Rectangle {
    id: rule
    anchors.top: head.bottom
    anchors.topMargin: 4
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.padH
    anchors.rightMargin: root.padH
    height: 1
    color: Qt.alpha(Settings.foreground, 0.09)
  }

  // ── Lista del día ─────────────────────────────────────────────────────────
  Item {
    id: listBox
    anchors.top: rule.bottom
    anchors.topMargin: 2
    anchors.left: parent.left
    anchors.leftMargin: root.padH
    anchors.right: parent.right
    anchors.rightMargin: root.padH
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.padBottom

    ListView {
      id: list
      width: parent.width
      height: parent.height - (root.hasMore ? 15 : 0)
      clip: true
      spacing: 2
      model: root.list
      boundsBehavior: Flickable.StopAtBounds
      // La rueda sobre la lista scrollea los eventos del día, no el historial de
      // notificaciones que hay debajo: sin esto los dos Flickable de la vista se
      // pelearían por el mismo gesto.
      WheelHandler {
        onWheel: (wheel) => {
          if (root._scroll(wheel.angleDelta.y)) wheel.accepted = true
        }
      }

      delegate: Item {
        id: row
        required property var modelData
        required property int index

        width: list.width
        height: root.rowH

        // Fondo solo al pasar el cursor. Con cinco cajas siempre puestas la
        // lista parecía amontonada y el color del evento quedaba enterrado
        // dentro de su propia caja gris.
        Rectangle {
          anchors.fill: parent
          radius: 8
          color: Qt.alpha(Settings.foreground, rowHover.hovered ? 0.07 : 0)
          Behavior on color { ColorAnimation { duration: 120 } }
        }

        // Filete entre eventos (no en el último), alineado con la columna de
        // horas para no cruzar la raya de color. Es lo que separa las filas sin
        // necesidad de ninguna caja.
        Rectangle {
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.leftMargin: 12
          width: parent.width - 12
          height: 1
          color: Qt.alpha(Settings.foreground, 0.06)
          visible: list.count > 1 && row.index < list.count - 1
        }

        // Raya de color del evento a la izquierda, pegada al borde de la fila y
        // alineada con el texto de la cabecera: identifica el evento de un
        // vistazo y es el mismo color que su punto en el carrusel.
        Rectangle {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: 2
          height: parent.height - 16
          radius: 1
          color: Events.colorOf(row.modelData.color)
        }

        // Hora (o "Todo el día") en columna de ancho FIJO: alinea los títulos de
        // todos los eventos del día y deja el resto de la fila para el texto
        // (columna fija en vez de `right ↔ left` anclados entre sí, que sería un
        // bucle de anclajes).
        Item {
          id: timeBox
          anchors.left: parent.left
          anchors.leftMargin: 12
          anchors.verticalCenter: parent.verticalCenter
          // 68 a 10 px es lo que mide "10:00–11:00" con aire: la columna
          // justa: ni un hueco grande antes del título ni un recorte.
          width: 68

          Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.allday ? Lang.tr("cal.allDay")
              : row.modelData.start + "–" + row.modelData.end
            color: row.modelData.allday ? Settings.accent : Settings.muted
            font.pixelSize: 10
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            textFormat: Text.PlainText
          }
        }

        // Título + detalle (lugar y notas) en columna CENTRADA en la fila: el
        // alto de la fila es fijo y el texto son dos líneas, así que anclarlo
        // arriba dejaba un hueco raro abajo en las filas sin detalle y lo
        // pegaba al borde en las que lo tienen. Centrado, siempre respira igual.
        Item {
          id: textBox
          anchors.left: timeBox.right
          anchors.leftMargin: 10
          anchors.right: delBtn.left
          anchors.rightMargin: 6
          anchors.verticalCenter: parent.verticalCenter

          Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
              id: titleLabel
              width: parent.width
              text: row.modelData.title
              color: Settings.foreground
              font.pixelSize: 13
              font.weight: Font.DemiBold
              elide: Text.ElideRight
              textFormat: Text.PlainText
            }

            Text {
              width: parent.width
              visible: row._detail !== ""
              text: row._detail
              color: Settings.muted
              font.pixelSize: 10
              elide: Text.ElideRight
              textFormat: Text.PlainText
            }
          }
        }

        // Borrar: papelera en un cuadro que se enciende al pasar el cursor (por
        // la fila o por el botón). Sale a la vista sin confirmar porque el
        // borrado tiene "deshacer" en la barra inferior de la banda.
        // El cuadro es de 28 (no 22) y la papelera de 16 px: se pincha rápido y
        // no cuesta acertarla, que es lo que importa en un botón de borrar.
        // La fila es de 42, así que el cuadro mayor sigue dejando aire arriba y
        // abajo y no se solapa con las filas de al lado.
        Item {
          id: delBtn
          anchors.right: parent.right
          anchors.rightMargin: 8
          anchors.verticalCenter: parent.verticalCenter
          width: 28
          height: 28
          visible: !Today.editorOpen
          // Cinco papeleras siempre puestas delatan una lista de cinco
          // botones. Aparece al pasar por la fila (y se enciende del todo al
          // pasar por ella), que es cuando se puede usar.
          opacity: rowHover.hovered || delHover.hovered ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 120 } }

          Rectangle {
            anchors.fill: parent
            radius: 9
            color: Qt.alpha(Theme.danger, delHover.hovered ? 0.20 : 0.09)
            Behavior on color { ColorAnimation { duration: 120 } }
          }
          Text {
            anchors.centerIn: parent
            text: Glyphs.mdDelete
            color: delHover.hovered ? Theme.danger : Qt.alpha(Theme.danger, 0.9)
            font.family: Theme.fontSymbols
            font.pixelSize: 16
            textFormat: Text.PlainText
            Behavior on color { ColorAnimation { duration: 120 } }
          }
          HoverHandler {
            id: delHover
            cursorShape: Qt.PointingHandCursor
          }
          TapHandler {
            // Presa exclusiva al Pulsar. Por defecto (DragThreshold) el handler
            // solo coge la presa pasiva y no para la propagación, así que el clic
            // le llegaba también al handler de la fila —que es su ancestro— y al
            // borrar se abría además el formulario de edición. Con WithinBounds
            // la papelera se queda con el punto al pulsar y el de la fila se
            // cancela; de paso, si el puntero se sale de la papelera antes de
            // soltar, el borrado también se cancela.
            gesturePolicy: TapHandler.WithinBounds
            onTapped: Events.removeEvent(row.modelData.id)
          }
        }

        HoverHandler {
          id: rowHover
          enabled: !Today.editorOpen
          cursorShape: Qt.PointingHandCursor
        }
        TapHandler {
          enabled: !Today.editorOpen
          onTapped: Today.openEdit(row.modelData)
        }

        // Línea de detalle de la fila: lugar y notas, unidos con "·". Vacía si el
        // evento no tiene ninguno (y entonces no ocupa alto).
        readonly property string _detail: {
          var parts = []
          if (row.modelData.location !== undefined && row.modelData.location !== "")
            parts.push(row.modelData.location)
          if (row.modelData.notes !== undefined && row.modelData.notes !== "")
            parts.push(row.modelData.notes)
          return parts.join(" · ")
        }
      }

      // (Los hijos de un ListView acaban en su contentItem y scrollean con él.)
    }

    // Los galones de lo que queda, el mismo sistema que el del vistazo: la de
    // ABAJO mientras haya más lista por bajar (al empezar, que es cuando se ve)
    // y la de ARRIBA en cuanto la lista ha bajado. Cada una desaparece al llegar
    // a su extremo, así que nunca queda un galón apuntando al vacío, y si todo
    // cabe no se pinta ninguno. No son pulsables: el scroll es solo con la rueda.
    Item {
      anchors.bottom: parent.bottom
      width: parent.width
      height: root.hasMore ? 15 : 0
      visible: root._canScrollUp() || root._canScrollDown()

      Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 15
        spacing: 9

        Item {
          width: 9.2
          height: 15
          rotation: 180
          opacity: root._canScrollUp() ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 130 } }

          Chevron {
            anchors.centerIn: parent
            color: Settings.muted
          }
        }

        Item {
          width: 9.2
          height: 15
          opacity: root._canScrollDown() ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 130 } }

          Chevron {
            anchors.centerIn: parent
            color: Settings.muted
          }
        }
      }
    }

    // ── Estado vacío: un día sin eventos también se gestiona ────────────────
    Item {
      anchors.fill: parent
      visible: root.count === 0

      Row {
        anchors.centerIn: parent
        spacing: 8

        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("cal.noEventsDay")
          color: Settings.muted
          font.pixelSize: 11
          textFormat: Text.PlainText
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: "·"
          color: Qt.alpha(Settings.muted, 0.5)
          font.pixelSize: 11
          textFormat: Text.PlainText
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("cal.createHint")
          color: Qt.alpha(Settings.muted, 0.75)
          font.pixelSize: 11
          textFormat: Text.PlainText
        }
      }
    }
  }

  // ── Scroll de la lista ────────────────────────────────────────────────────
  // El desplazamiento vive aquí y no dentro de la rueda, para que las
  // condiciones de los galones sean el mismo sitio que decide hasta dónde se
  // puede llegar. Devuelve si llegó a moverse, que es lo que la rueda necesita
  // saber para aceitar el gesto (si no queda nada, el gesto sigue de largo).
  function _scroll(delta: real): bool {
    if (delta === 0 || list.contentHeight <= list.height) return false
    list.contentY = Math.max(0, Math.min(
      list.contentHeight - list.height, list.contentY - delta / 120 * 48))
    return true
  }
  function _canScrollUp(): bool {
    return list.contentY > 0.5
  }
  function _canScrollDown(): bool {
    return list.contentHeight - list.height - list.contentY > 0.5
  }
}
