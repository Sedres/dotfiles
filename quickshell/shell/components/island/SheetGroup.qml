import QtQuick
import qs.services

// Grupo de filas de una hoja: una sola superficie redondeada con un rótulo
// pequeño encima. Las filas que se le pasan van apiladas dentro, sin hueco
// entre ellas; cada `SheetRow` dibuja su propia línea salvo la última.
Item {
  id: root

  property string label: ""
  default property alias content: col.data

  width: parent ? parent.width : 0
  implicitHeight: (labelTxt.visible ? labelTxt.height + 6 : 0) + surface.height
  height: implicitHeight

  Text {
    id: labelTxt
    visible: root.label !== ""
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.top: parent.top
    text: root.label
    font.pixelSize: 11
    font.weight: Font.DemiBold
    color: Qt.alpha(Settings.muted, 0.9)
    textFormat: Text.PlainText
  }

  Rectangle {
    id: surface
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: labelTxt.visible ? labelTxt.bottom : parent.top
    anchors.topMargin: labelTxt.visible ? 6 : 0
    height: col.implicitHeight
    radius: 18
    color: Qt.alpha(Settings.foreground, 0.06)
    clip: true

    Column {
      id: col
      width: parent.width
    }
  }
}
