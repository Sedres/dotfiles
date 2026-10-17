import QtQuick
import qs.services

// Fila-píldora de las hojas de red: glifo + texto + "›", y emite activated().
// La usan las vistas "Red cableada" y "Ajustes IPv4" para saltar a otra hoja.
Item {
  id: linkRow
  property string glyph: ""
  property string glyphFont: Theme.fontSymbols
  property string label: ""
  signal activated()
  width: parent.width
  height: 46

  Rectangle {
    anchors.fill: parent
    radius: 18
    color: Qt.alpha(Settings.foreground, linkArea.containsMouse ? 0.12 : 0.07)
    Behavior on color { ColorAnimation { duration: 130 } }
  }

  Text {
    id: linkGlyph
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    text: linkRow.glyph
    font.family: linkRow.glyphFont
    font.pixelSize: 15
    color: Settings.foreground
    textFormat: Text.PlainText
  }

  Text {
    anchors.left: linkGlyph.right
    anchors.leftMargin: 12
    anchors.right: linkChevron.left
    anchors.rightMargin: 8
    anchors.verticalCenter: parent.verticalCenter
    text: linkRow.label
    font.pixelSize: 13
    font.weight: Font.DemiBold
    color: Settings.foreground
    elide: Text.ElideRight
    textFormat: Text.PlainText
  }

  Text {
    id: linkChevron
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    text: "›"
    font.pixelSize: 14
    color: Qt.alpha(Settings.muted, 0.75)
    textFormat: Text.PlainText
  }

  MouseArea {
    id: linkArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: linkRow.activated()
  }
}
