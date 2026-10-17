import QtQuick
import qs.services

// Botón de texto (píldora) para el panel de ajustes: borde y texto en el color
// pedido (accent para acciones activas, muted para secundarias) y resaltado
// con un relleno tenue al pasar el cursor. Sin icon-font.
Item {
  id: root

  signal clicked()
  property string text: ""
  property color color: Settings.accent

  implicitWidth: label.implicitWidth + 26
  implicitHeight: 28

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: Qt.alpha(Settings.foreground, area.containsMouse ? 0.08 : 0)
    border.color: Qt.alpha(root.color, area.containsMouse ? 0.65 : 0.38)
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
  }

  Text {
    id: label
    anchors.centerIn: parent
    text: root.text
    color: root.color
    font.pixelSize: 11
    font.weight: Font.DemiBold
    textFormat: Text.PlainText
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}