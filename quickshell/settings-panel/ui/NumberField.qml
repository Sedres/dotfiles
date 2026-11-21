import QtQuick
import qs.services

// Número escrito a mano. Se confirma con Enter o al salir del campo; un valor
// fuera de rango se sujeta a los límites en vez de rechazarse.
Rectangle {
  id: root

  property real value: 0
  property real from: -Infinity
  property real to: Infinity
  property string unit: ""
  property int decimals: 0
  signal committed(real value)

  width: 140
  height: 40
  radius: height / 2
  color: Theme.surface(Theme.sBase)
  border.color: input.activeFocus ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
  border.width: input.activeFocus ? 2 : Theme.hairline

  function commit(): void {
    var n = Number(input.text.replace(",", "."))
    if (isNaN(n)) { input.text = root.value.toFixed(root.decimals); return }
    n = Math.max(root.from, Math.min(root.to, n))
    input.text = n.toFixed(root.decimals)
    root.committed(n)
  }

  TextInput {
    id: input
    anchors.left: parent.left
    anchors.leftMargin: 16
    anchors.right: unitTxt.left
    anchors.rightMargin: 6
    anchors.verticalCenter: parent.verticalCenter
    color: Theme.foreground
    selectionColor: Qt.alpha(Theme.accent, 0.4)
    selectedTextColor: Theme.foreground
    font.pixelSize: Theme.tBodyL
    clip: true
    text: root.value.toFixed(root.decimals)
    onEditingFinished: root.commit()
    Keys.onEscapePressed: { text = root.value.toFixed(root.decimals); focus = false }
  }

  Text {
    id: unitTxt
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    text: root.unit
    textFormat: Text.PlainText
    color: Qt.alpha(Theme.muted, 0.95)
    font.pixelSize: Theme.tLabelL
  }
}
