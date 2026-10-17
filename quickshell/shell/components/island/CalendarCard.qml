import QtQuick
import qs.services

// BANDA de eventos de la vista "hoy": la tarjeta que se desplieba DEBAJO del
// carrusel con el clic DERECHO en el cuadro del día (Today.dayExpanded) o con el
// botón [+ Nuevo] / Enter. Un solo hueco con dos contenidos, ambos del MISMO alto
// (Today.bandHeight):
//   - la AGENDA del día elegido (DayAgenda): cabecera con el día y el recuento,
//     filas con hora/título/detalle, papelera por fila y el botón [+ Nuevo];
//   - el FORMULARIO (EventEditor) para crear o editar, pintado encima.
//
// Que el formulario sea un overlay de la banda y no una capa más es lo que
// mantiene la geometría quieta: cambiar de agenda a formulario (y guardar,
// cancelar o pasar de crear a editar) no mueve un píxel, así que ni la cápsula
// ni la silueta del capturador de clics se descuadran. Lo único que crece la
// cápsula es desplegar/recoger el gestor (o abrir la previsualización del cuadro
// del día), y siempre lo mismo.
Rectangle {
  id: root

  implicitWidth: 500
  implicitHeight: Today.bandHeight
  radius: 16
  color: Qt.alpha(Settings.foreground, 0.05)
  border.color: Qt.alpha(Settings.foreground, 0.07)
  border.width: 1
  clip: true

  // Agenda del día elegido. Antes se atenúa mientras cargaba el mes, porque las
  // 6 semanas del rango llegaban por proceso; ahora Events lo tiene todo en
  // memoria de antemano y no hay nada que esperar.
  DayAgenda {
    id: agenda
    anchors.fill: parent
  }

  // ── Barra de "deshacer" (borrado) ─────────────────────────────────────────
  // En vez de un diálogo de confirmación, el borrado sale aquí con 5 segundos
  // para darlo atrás. Se autodestruye sola (Events.canUndo) y tapa solo la última
  // fila, que ya se está recargando.
  Item {
    id: toast
    x: 14
    y: parent.height - 10 - 26
    width: parent.width - 28
    height: 26
    visible: Events.canUndo && !Today.editorOpen
    opacity: Events.canUndo && !Today.editorOpen ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 160 } }

    Rectangle {
      anchors.fill: parent
      radius: 13
      color: Qt.alpha(Settings.background, 0.94)
      border.color: Qt.alpha(Settings.accent, 0.35)
      border.width: 1
    }

    Text {
      anchors.left: parent.left
      anchors.leftMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      text: Events.lastOp === "del" ? Lang.tr("cal.deleted") : Lang.tr("cal.ready")
      color: Settings.muted
      font.pixelSize: 10
      textFormat: Text.PlainText
    }

    Item {
      id: undoBtn
      anchors.right: parent.right
      anchors.rightMargin: 6
      anchors.verticalCenter: parent.verticalCenter
      width: 68
      height: 20
      Rectangle {
        anchors.fill: parent
        radius: 10
        color: Qt.alpha(Settings.accent, undoHover.hovered ? 0.24 : 0.14)
        Behavior on color { ColorAnimation { duration: 120 } }
      }
      Text {
        anchors.centerIn: parent
        text: Lang.tr("cal.undo")
        color: Settings.accent
        font.pixelSize: 10
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }
      HoverHandler {
        id: undoHover
        cursorShape: Qt.PointingHandCursor
      }
      TapHandler {
        onTapped: Events.undoRemove()
      }
    }
  }

  // ── Formulario de evento, ENCIMA de la agenda ─────────────────────────────
  // `active` a false DESTRUYE la hoja (no la esconde): así sus campos de texto
  // nacen limpios cada vez y nunca muestran lo que se escribió en el evento
  // anterior (con un `text` enlazado al modelo, la primera pulsación rompe el
  // binding en Qt y el campo se quedaría con el texto viejo).
  Loader {
    id: editor
    active: Today.editorOpen
    sourceComponent: Component { EventEditor {} }
    anchors.fill: parent
    z: 10
  }
}
