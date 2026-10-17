import QtQuick
import qs.services

// Glifo de Bluetooth real de Phosphor (ph-bluetooth U+E0DA), el mismo que el
// tile del panel (coherencia). `connected` usa ph-bluetooth-connected (U+E0DC)
// y sube la saturación al accent para indicar dispositivo activo.
Item {
  id: root

  property color color: Settings.foreground
  property bool connected: false

  readonly property color effective: root.connected ? Settings.accent : root.color

  Text {
    anchors.centerIn: parent
    text: String.fromCodePoint(root.connected ? 0xE0DC : 0xE0DA)
    font.family: Theme.fontPhosphor
    font.pixelSize: Math.min(parent.width, parent.height)
    color: root.effective
    textFormat: Text.PlainText
  }
}