import QtQuick
import qs.services

// Fila de una hoja dentro de un `SheetGroup`: icono opcional, rótulo, valor a
// la derecha y, si lleva acción, un chevron. Solo es pulsable con `chevron` o
// `clickable`, así que una fila de dato nunca parece un botón.
Item {
  id: root

  property string glyph: ""
  property string glyphFont: Theme.fontSymbols
  property string label: ""
  property string value: ""
  property bool chevron: false
  // Pulsable sin chevron (p. ej. una fila que conecta o desconecta).
  property bool clickable: false
  readonly property bool pressable: root.chevron || root.clickable
  property bool divider: true
  signal activated()

  width: parent ? parent.width : 0
  height: 50

  Rectangle {
    anchors.fill: parent
    color: area.containsMouse && root.pressable ? Qt.alpha(Settings.foreground, 0.05) : "transparent"
    Behavior on color { ColorAnimation { duration: 120 } }
  }

  Text {
    id: glyphTxt
    visible: root.glyph !== ""
    anchors.left: parent.left
    anchors.leftMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    text: root.glyph
    font.family: root.glyphFont
    font.pixelSize: 15
    color: Settings.foreground
    textFormat: Text.PlainText
  }

  Text {
    id: labelTxt
    anchors.left: parent.left
    anchors.leftMargin: root.glyph !== "" ? 44 : 16
    anchors.right: valueTxt.visible ? valueTxt.left : chev.left
    anchors.rightMargin: 10
    anchors.verticalCenter: parent.verticalCenter
    text: root.label
    font.pixelSize: 13
    color: Settings.foreground
    elide: Text.ElideRight
    textFormat: Text.PlainText
  }

  Text {
    id: valueTxt
    visible: root.value !== ""
    anchors.right: chev.visible ? chev.left : parent.right
    anchors.rightMargin: chev.visible ? 8 : 16
    anchors.verticalCenter: parent.verticalCenter
    width: Math.min(implicitWidth, root.width * 0.55)
    text: root.value
    font.pixelSize: 12
    font.weight: Font.DemiBold
    color: Settings.muted
    elide: Text.ElideLeft
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
  }

  Text {
    id: chev
    visible: root.chevron
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    text: "›"
    font.pixelSize: 16
    color: Qt.alpha(Settings.muted, 0.8)
    textFormat: Text.PlainText
  }

  Rectangle {
    visible: root.divider
    anchors.left: parent.left
    anchors.leftMargin: 16
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.bottom: parent.bottom
    height: 1
    color: Qt.alpha(Settings.foreground, 0.08)
  }

  MouseArea {
    id: area
    anchors.fill: parent
    enabled: root.pressable
    hoverEnabled: true
    cursorShape: root.pressable ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.activated()
  }
}
