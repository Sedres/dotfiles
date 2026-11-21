import QtQuick
import qs.services

// Campo de texto de una línea. Se confirma con Enter o al salir del campo.
Rectangle {
  id: root

  property string value: ""
  property string placeholder: ""
  property bool enabled: true
  signal committed(string value)
  // En cada cambio, para quien necesita el texto antes de salir del campo.
  signal edited(string value)

  implicitWidth: 280
  implicitHeight: 40
  width: implicitWidth
  height: implicitHeight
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
    font.pixelSize: Theme.tBodyL
    clip: true
    text: root.value
    readOnly: !root.enabled
    opacity: root.enabled ? 1 : 0.5
    onEditingFinished: root.committed(text)
    onTextEdited: root.edited(text)
    Keys.onEscapePressed: { text = root.value; focus = false }
  }

  Text {
    anchors.left: input.left
    anchors.verticalCenter: parent.verticalCenter
    visible: input.text === "" && !input.activeFocus
    text: root.placeholder
    textFormat: Text.PlainText
    color: Qt.alpha(Theme.muted, 0.8)
    font.pixelSize: Theme.tBodyL
  }
}
