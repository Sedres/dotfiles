import QtQuick
import QtQuick.Controls
import qs.services

// Campo de texto: rutas y comandos.
//
// Campo relleno de Material: superficie `surfaceContainerHighest`, radio de la
// escala (`radiusM` = 12, que es el que pide la ficha del campo de texto) y el
// indicador de foco de 2 px del acento. Antes era una píldora de radio 16 con
// el borde SIEMPRE de acento al 18%: un borde de acento en reposo hacía que
// cada campo de la lista pareciera el que tenías seleccionado, que es
// exactamente lo contrario de lo que dice el color.
Item {
  id: root

  property string text: ""
  property bool mono: false
  property string placeholder: ""
  signal committed(string text)
  // Cada tecla, sin esperar a salir del campo. Añade esto y no cambia nada de
  // lo demás: `committed` sigue mandando al final y al pulsar Intro, que es lo
  // que quieren los ajustes guardados uno a uno (si se escribiera en cada
  // tecla, guardarían en disco con cada pulsación). Lo necesita el formulario
  // de IP del panel grande: «Aplicar» clica sin que el campo pierda el foco
  // —los botones de aquí no se lo quitan—, y sin esto el borrador se quedaría
  // sin las últimas teclas escritas.
  signal edited(string text)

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
      // Sin esto el texto seleccionado sale en el negro por defecto de Qt sobre
      // un fondo oscuro, y se lee peor que sin seleccionar.
      selectedTextColor: Theme.foreground
      // Monoespaciado para rutas y comandos: un cero y una o se distinguen de un
      // vistazo, y en una ruta larga da igual dónde se parte.
      font.family: root.mono ? "monospace" : ""
      font.pixelSize: Theme.tBodyM
      selectByMouse: true
      text: root.text

      // Que se vea el PRINCIPIO del texto mientras no tenga el foco.
      //
      // Una ruta de capturas son 60 caracteres, unos 470 px, y el campo usable
      // son 292: no cabe, y va a sobrar por mucho que se ensanche. Un
      // `TextInput` desplaza la vista para que el cursor se vea, así que al
      // cargar el cursor queda al final y lo único que aparece es la cola
      // («…Screenshot from %Y-%m-%d…»), que es justo el trozo que menos dice:
      // de una ruta, lo que informa es DÓNDE está, no el nombre del archivo.
      //
      // Al tomar el foco deja de reforzar el cursor, y a partir de ahí manda
      // el del ratón: quien quiere ver el final, clica dentro y lo ve.
      onTextChanged: if (!activeFocus) cursorPosition = 0
      onActiveFocusChanged: if (!activeFocus) cursorPosition = 0

      Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: input.text === "" && root.placeholder !== ""
        text: root.placeholder
        color: Qt.alpha(Theme.muted, 0.7)
        font.pixelSize: Theme.tBodyM
      }

      onEditingFinished: root.committed(input.text)
      onAccepted: root.committed(input.text)
      onTextEdited: root.edited(input.text)
    }
  }
}
