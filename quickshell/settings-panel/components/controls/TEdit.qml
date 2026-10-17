import QtQuick
import qs.services

// Campo de texto con el valor EN VIVO.
//
// ── Por qué no basta `TField` ────────────────────────────────────────────────
// `TField` avisa SOLO al terminar de editar (`committed`), que es justo lo que
// necesita una fila de ajustes: el valor se escribe cuando sueltas el campo. Pero
// en un formulario que se confirma con un botón —el editor de atajos— eso no
// vale: si tocas un campo y pulsas «Guardar» sin salir de él, el botón lee el
// valor ANTERIOR al último tecleo, y el cambio se pierde sin que nada lo diga.
//
// Aquí `text` es un alias de la propiedad del `TextInput`, así que es
// BIDIRECCIONAL: se lee en cualquier momento (al guardar) y se escribe desde
// fuera (al cargar un atajo). El aspecto es el mismo `TField` a propósito —mismo
// relleno, mismo indicador de foco de 2 px— para que un formulario y una fila
// del panel no parezcan de dos programas distintos.
Item {
  id: root

  // Un alias y no una copia: es lo que hace que leer `text` al guardar dé el
  // valor que hay AHORA en pantalla.
  property alias text: input.text
  property string placeholder: ""
  property bool mono: false
  signal accepted()

  height: 40
  width: 230

  Rectangle {
    anchors.fill: parent
    radius: Theme.radiusM
    color: input.activeFocus
      ? Theme.surface(Theme.sHigh) : Theme.surface(Theme.sBase)
    border.color: input.activeFocus
      ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: input.activeFocus ? 2 : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.width { NumberAnimation { duration: Theme.motionShort } }

    TextInput {
      id: input
      anchors.fill: parent
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      verticalAlignment: TextInput.AlignVCenter
      clip: true
      color: Theme.foreground
      selectionColor: Qt.alpha(Theme.accent, 0.4)
      selectedTextColor: Theme.foreground
      font.family: root.mono ? "monospace" : ""
      font.pixelSize: Theme.tBodyM
      selectByMouse: true
      onAccepted: root.accepted()

      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === "" && root.placeholder !== ""
        text: root.placeholder
        color: Qt.alpha(Theme.muted, 0.7)
        font.pixelSize: Theme.tBodyM
      }
    }
  }
}
