import QtQuick
import qs.services

// Fila de dato de las hojas de red: etiqueta a la izquierda, valor a la derecha.
// La usan las vistas "Red cableada" y "Ajustes IPv4" de QuickSettingsPanel.
Item {
  id: infoRow
  property string label: ""
  property string value: ""
  width: parent.width
  height: 40

  Text {
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.right: infoVal.left
    anchors.rightMargin: 12
    anchors.verticalCenter: parent.verticalCenter
    text: infoRow.label
    font.pixelSize: 12
    color: Settings.muted
    elide: Text.ElideRight
    textFormat: Text.PlainText
  }

  Text {
    id: infoVal
    anchors.right: parent.right
    anchors.rightMargin: 14
    anchors.verticalCenter: parent.verticalCenter
    text: infoRow.value
    font.pixelSize: 12
    font.weight: Font.DemiBold
    color: Settings.foreground
    elide: Text.ElideRight
    textFormat: Text.PlainText
  }
}
