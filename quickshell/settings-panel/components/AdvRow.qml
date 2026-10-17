import QtQuick
import qs.services

// Fila de opción del editor de atajos: rótulo a la izquierda, control a la
// derecha. Las cuatro opciones de «Avanzado» (y las que vengan) son la misma
// pieza: un texto que envuelve y un control a 40 px. El control lo pone quien
// instancia (default property); la fila solo reparte el sitio.
Item {
  id: root

  required property string label
  default property alias content: holder.data

  width: parent.width
  height: Math.max(Theme.touchTarget, labelText.height)

  Text {
    id: labelText
    anchors.left: parent.left
    anchors.right: holder.left
    anchors.rightMargin: 12
    anchors.verticalCenter: parent.verticalCenter
    text: root.label
    color: Qt.alpha(Theme.muted, 0.95)
    font.pixelSize: Theme.tLabelL
    wrapMode: Text.WordWrap
  }

  Item {
    id: holder
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: childrenRect.width
    height: Math.max(childrenRect.height, 0)
  }
}
