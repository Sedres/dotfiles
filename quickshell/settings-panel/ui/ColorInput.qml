import QtQuick
import qs.services

// Color como muestra y campo hex. Acepta con o sin «#» y 6 u 8 dígitos. Un hex
// que no es válido no se guarda: se vuelve al color anterior.
Item {
  id: root

  property string value: "#000000"
  signal committed(string value)

  implicitWidth: 240
  implicitHeight: 40
  width: implicitWidth
  height: implicitHeight

  readonly property string shownHex: /^#?[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(root.value)
    ? (root.value.indexOf("#") === 0 ? root.value : "#" + root.value) : "#000000"

  function apply(raw: string): void {
    var c = String(raw || "").trim()
    if (!/^#?[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(c)) {
      input.text = root.shownHex
      return
    }
    if (c.indexOf("#") !== 0) c = "#" + c
    input.text = c
    root.committed(c)
  }

  Rectangle {
    id: swatch
    width: 40
    height: 40
    radius: 20
    anchors.left: parent.left
    color: root.shownHex
    border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: Theme.hairline
  }

  Rectangle {
    anchors.left: swatch.right
    anchors.leftMargin: 10
    anchors.right: parent.right
    height: 40
    radius: height / 2
    color: Theme.surface(Theme.sBase)
    border.color: input.activeFocus ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: input.activeFocus ? 2 : Theme.hairline

    TextInput {
      id: input
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      color: Theme.foreground
      selectionColor: Qt.alpha(Theme.accent, 0.4)
      selectedTextColor: Theme.foreground
      font.family: "monospace"
      font.pixelSize: Theme.tBodyM
      clip: true
      text: root.shownHex
      onEditingFinished: root.apply(text)
      Keys.onEscapePressed: { text = root.shownHex; focus = false }
    }
  }
}
