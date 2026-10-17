import QtQuick
import qs.services

// Campo de texto con etiqueta encima, para la IP y sus datos (vista "Ajustes
// IPv4" de QuickSettingsPanel). Raíz `Item` con un `Column` interno: así el
// consumidor fija `width: parent.width` y el alto sale del contenido.
Item {
  id: field
  property string label: ""
  property string placeholder: ""
  // El texto se lee/escribe por ALIAS y no por una binding: con `text:
  // field.value` la primera pulsación rompería la binding de TextInput y el
  // relleno posterior (al releer el perfil) ya no llegaría. Así el dueño fija
  // el valor al abrir y lo lee al aplicar.
  property alias inputText: fieldInput.text
  implicitHeight: fieldCol.implicitHeight

  Column {
    id: fieldCol
    width: parent.width
    spacing: 6

    Text {
      text: field.label
      font.pixelSize: 11
      color: Settings.muted
      textFormat: Text.PlainText
    }

    Rectangle {
      width: parent.width
      height: 38
      radius: 12
      color: Qt.alpha(Settings.foreground, fieldInput.activeFocus ? 0.09 : 0.05)
      border.color: Qt.alpha(Settings.accent, fieldInput.activeFocus ? 0.55 : 0.18)
      border.width: 1
      Behavior on border.color { ColorAnimation { duration: 120 } }

      Text {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: field.placeholder
        font.pixelSize: 12
        color: Qt.alpha(Settings.muted, 0.7)
        visible: fieldInput.text === ""
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }

      TextInput {
        id: fieldInput
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        color: Settings.foreground
        selectionColor: Qt.alpha(Settings.accent, 0.4)
        selectedTextColor: Settings.foreground
        font.pixelSize: 12
        clip: true
      }
    }
  }
}
