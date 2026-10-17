import QtQuick
import qs.services

// Encabezado de las vistas de ajustes del panel: título centrado con botón de
// volver (‹) a la izquierda y opcionalmente cerrar (✕) a la derecha
// (showClose=false lo oculta; p. ej. en las hojas de Wi‑Fi/Bluetooth el
// volver basta: se cierra también con clic fuera o Escape).
//  - El dueño DEBE anclar el ancho (anchors.left/right) o el panel colapsa:
//    es un Item sin ancho implícito (el contenido se ancla a sus bordes).
//  - Los botones son áreas táctiles redondas de 36 px con hover; el glifo de
//    volver es ph-caret-left (Phosphor-Bold).
Item {
  id: root

  property string title: ""
  property bool showClose: true      // ✕ de cerrar (opcional)
  signal back()
  signal close()

  implicitHeight: 52

  // ── Volver (‹) ──────────────────────────────────────────────────────────────
  Item {
    id: backBtn
    width: 36
    height: 36
    anchors.left: parent.left
    anchors.leftMargin: 8
    anchors.verticalCenter: parent.verticalCenter

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: Qt.alpha(Settings.foreground, backHover.containsMouse ? 0.10 : 0)
      Behavior on color { ColorAnimation { duration: 130 } }
    }

    Text {
      anchors.centerIn: parent
      text: String.fromCodePoint(0xE138) // ph-caret-left
      font.family: Theme.fontPhosphor
      font.pixelSize: 18
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    MouseArea {
      id: backHover
      anchors.fill: parent
      // Sin esto, `containsMouse` de abajo es SIEMPRE false y el hover no se ve:
      // el MouseArea no sigue el ratón salvo que se pida explícitamente.
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.back()
    }
  }

  // ── Título ──────────────────────────────────────────────────────────────────
  Text {
    anchors.centerIn: parent
    text: root.title
    font.pixelSize: 15
    font.weight: Font.DemiBold
    color: Settings.foreground
    textFormat: Text.PlainText
  }

  // ── Cerrar (✕) ─────────────────────────────────────────────────────────────
  Item {
    id: closeBtn
    visible: root.showClose
    width: 36
    height: 36
    anchors.right: parent.right
    anchors.rightMargin: 8
    anchors.verticalCenter: parent.verticalCenter

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: Qt.alpha(Settings.foreground, closeHover.containsMouse ? 0.10 : 0)
      Behavior on color { ColorAnimation { duration: 130 } }
    }

    Text {
      anchors.centerIn: parent
      text: "✕"
      font.pixelSize: 13
      color: closeHover.containsMouse ? Settings.foreground : Settings.muted
      textFormat: Text.PlainText
    }

    MouseArea {
      id: closeHover
      anchors.fill: parent
      // Ídem con el de "volver": sin esto el ✕ nunca pasa de `muted` a
      // `foreground` ni aparece el fondo circular.
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.close()
    }
  }
}