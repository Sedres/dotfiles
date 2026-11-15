import QtQuick
import Quickshell
import Quickshell.Wayland

import qs.services
import qs.components.island

// Diálogo de contraseña de polkit, integrado en la shell.
//
// Es una capa Overlay a pantalla completa (una por monitor, aunque solo se pinta
// en el que tiene el foco) con:
//   - un velo oscuro que bloquea los clics de debajo mientras hay una petición;
//   - una tarjeta centrada con el mensaje de polkit, el usuario, el campo de
//     contraseña y el error (si el intento falló).
//
// La lógica de registro vive en `services/Polkit.qml`. Aquí solo se pinta
// `Polkit.flow` y se le manda la respuesta con `submit()`.
Scope {
  id: root

  // Estado del flujo actual, si lo hay.
  readonly property var f: Polkit.flow
  readonly property bool responseNeeded: root.f !== null && root.f.isResponseRequired
  readonly property bool waiting: root.f !== null && !root.f.isResponseRequired && !root.f.isCompleted

  // "Como <usuario>" si polkit ofrece una identidad con nombre.
  readonly property string identityText: {
    var flow = Polkit.flow
    if (flow === null) return ""
    var id = flow.selectedIdentity
    if (!id) return ""
    var n = String(id.displayName || id.string || "")
    return n === "" ? "" : Lang.trf("polkit.identity", { u: n })
  }

  // `submit()` NO puede vivir aquí: lo que envía está en el campo de la ventana
  // delegada, y un componente no ve los `id` de sus delegados. Cada ventana
  // tiene el suyo (ver `win.submit()`).
  function cancel(): void {
    var flow = Polkit.flow
    if (flow !== null) flow.cancelAuthenticationRequest()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData

      // Envía lo que haya en el campo y lo vacía en el acto (la contraseña no
      // se queda viva en la UI, ni siquiera mientras PAM verifica).
      function submit(): void {
        var flow = Polkit.flow
        if (flow === null || !flow.isResponseRequired) return
        var value = field.text
        field.text = ""
        flow.submit(value)
      }

      // Solo en el monitor con el foco (si niri no lo dijo, en todos: mejor
      // enseñarlo de más que quedarse sin diálogo).
      visible: Polkit.isActive && (Polkit.focusedOutput === ""
        || String(modelData.name) === Polkit.focusedOutput)

      color: "transparent"

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      exclusionMode: ExclusionMode.Ignore
      exclusiveZone: 0

      // Por encima del island y del resto de ventanas; el teclado es exclusivo
      // para que se pueda escribir la contraseña sin hacer clic antes.
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: win.visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      // Velo + bloqueo de clic. Al ser una ventana a pantalla completa no hace
      // falta máscara: mientras esté visible, nada de debajo recibe clics.
      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.03, 0.05, 0.58)

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.AllButtons
          // Traga el clic para que no llegue a la ventana de debajo.
          onClicked: {}
        }
      }

      // ── Tarjeta ────────────────────────────────────────────────────────────
      Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(460, parent.width - 48)
        height: content.implicitHeight + 52
        radius: 26
        color: Qt.rgba(0.055, 0.065, 0.085, 0.985)
        border.color: Qt.alpha(Settings.foreground, 0.15)
        border.width: 1

        // Entrada breve: nace un pelo encogida y translúcida.
        opacity: win.visible ? 1 : 0
        scale: win.visible ? 1 : 0.965
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

        // El teclado se queda aquí mientras no hay campo (esperando a PAM).
        focus: win.visible && !root.responseNeeded
        Keys.onEscapePressed: (e) => {
          e.accepted = true
          root.cancel()
        }

        Column {
          id: content
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 26
          spacing: 15

          // Cabecera: candado + título + mensaje de polkit.
          Item {
            width: parent.width
            height: Math.max(headerText.implicitHeight, 44)

            Rectangle {
              id: badge
              width: 44
              height: 44
              radius: 22
              color: Qt.alpha(Settings.accent, 0.16)
              border.color: Qt.alpha(Settings.accent, 0.45)
              border.width: 1

              Text {
                anchors.centerIn: parent
                text: String.fromCodePoint(0xF023)   // fa-lock
                font.family: Theme.fontSymbols
                font.pixelSize: 17
                color: Settings.accent
                textFormat: Text.PlainText
              }
            }

            Column {
              id: headerText
              anchors.left: badge.right
              anchors.leftMargin: 14
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: 3

              Text {
                width: parent.width
                text: Lang.tr("polkit.title")
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: Settings.foreground
                textFormat: Text.PlainText
              }

              Text {
                width: parent.width
                text: root.f !== null ? String(root.f.message) : ""
                font.pixelSize: 12
                color: Qt.alpha(Settings.muted, 0.95)
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
              }
            }
          }

          // Identidad con la que se autentica (normalmente el usuario).
          Text {
            width: parent.width
            visible: text !== ""
            text: root.identityText
            font.pixelSize: 12
            color: Qt.alpha(Settings.muted, 0.9)
            textFormat: Text.PlainText
          }

          // Etiqueta del campo: el prompt de polkit si lo hay.
          Text {
            width: parent.width
            visible: root.responseNeeded
            text: {
              var flow = Polkit.flow
              var p = flow !== null && flow.inputPrompt ? String(flow.inputPrompt) : ""
              return p !== "" ? p : Lang.tr("polkit.password")
            }
            font.pixelSize: 12
            color: Qt.alpha(Settings.muted, 0.9)
            textFormat: Text.PlainText
          }

          // Campo de contraseña (o de respuesta visible si polkit lo pide).
          Item {
            id: fieldRow
            width: parent.width
            height: 52
            visible: root.responseNeeded

            Rectangle {
              id: fieldBox
              anchors.fill: parent
              radius: Theme.pill(height)
              color: field.activeFocus
                ? Qt.alpha(Settings.accent, 0.15) : Qt.alpha(Settings.foreground, 0.07)
              border.color: field.activeFocus
                ? Qt.alpha(Settings.accent, 0.85) : Qt.alpha(Settings.foreground, 0.26)
              border.width: field.activeFocus ? 1.5 : 1
              Behavior on color { ColorAnimation { duration: 150 } }
              Behavior on border.color { ColorAnimation { duration: 140 } }
              Behavior on border.width { NumberAnimation { duration: 140 } }
            }

            TextInput {
              id: field
              anchors.left: parent.left
              anchors.leftMargin: 20
              anchors.right: sendBtn.left
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              echoMode: (Polkit.flow !== null && Polkit.flow.responseVisible)
                ? TextInput.Normal : TextInput.Password
              passwordCharacter: "•"
              passwordMaskDelay: 0
              font.pixelSize: 15
              color: Settings.foreground
              cursorVisible: activeFocus
              selectionColor: Qt.alpha(Settings.accent, 0.5)
              selectedTextColor: Settings.foreground
              selectByMouse: true
              clip: true
              // El foco es declarativo además del `forceActiveFocus` del Timer:
              // al pasar de «esperando» a «pide contraseña», el campo se
              // convierte en el item con foco de la ventana sin depender de que
              // el Timer llegue a tiempo.
              focus: win.visible && root.responseNeeded
              onAccepted: win.submit()
              onTextChanged: {
                // Ojo: no se cachea la contraseña en ningún sitio más que aquí.
                // Al enviar se vacía (ver win.submit()).
              }
            }

            // Placeholder.
            Text {
              anchors.left: field.left
              anchors.verticalCenter: parent.verticalCenter
              text: Lang.tr("polkit.passwordHint")
              font.pixelSize: 14
              color: Qt.alpha(Settings.muted, 0.55)
              visible: field.text === ""
              textFormat: Text.PlainText
            }

            // Botón de enviar (la acción principal; Enter hace lo mismo).
            Rectangle {
              id: sendBtn
              width: 38
              height: 38
              radius: 19
              anchors.right: parent.right
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              color: sendHover.containsMouse || sendHover.containsPress
                ? Qt.alpha(Settings.accent, 0.38) : Qt.alpha(Settings.accent, 0.20)
              border.color: Qt.alpha(Settings.accent, 0.5)
              border.width: 1
              Behavior on color { ColorAnimation { duration: 120 } }

              Text {
                anchors.centerIn: parent
                text: Glyphs.check
                font.family: Theme.fontPhosphor
                font.pixelSize: 16
                color: Settings.accent
                textFormat: Text.PlainText
              }

              MouseArea {
                id: sendHover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.submit()
              }
            }
          }

          // Mientras PAM prepara la conversación (sin campo todavía).
          Row {
            width: parent.width
            spacing: 8
            visible: root.waiting

            Text {
              text: "•••"
              font.pixelSize: 13
              color: Qt.alpha(Settings.accent, 0.8)
              textFormat: Text.PlainText
              // Solo mientras el diálogo está puesto y esperando: una animación
              // infinita sin condición mantiene el render de la shell activo
              // aunque la ventana esté oculta (ver QSG_RENDER_TIMING).
              SequentialAnimation on opacity {
                running: root.waiting && win.visible
                loops: Animation.Infinite
                NumberAnimation { to: 0.25; duration: 600 }
                NumberAnimation { to: 1.0; duration: 600 }
              }
            }

            Text {
              text: Lang.tr("polkit.waiting")
              font.pixelSize: 12
              color: Qt.alpha(Settings.muted, 0.9)
              textFormat: Text.PlainText
            }
          }

          // Error o información adicional que manda polkit. Si PAM no manda
          // texto (solo `failed`), se enseña el de siempre: «Contraseña
          // incorrecta». polkit conserva el mismo `flow` entre intentos, así
          // que el aviso sigue visible mientras se escribe el siguiente.
          Text {
            width: parent.width
            visible: text !== ""
            text: {
              var flow = Polkit.flow
              if (flow === null) return ""
              var m = String(flow.supplementaryMessage)
              if (m !== "") return m
              return flow.failed ? Lang.tr("lock.err.failed") : ""
            }
            font.pixelSize: 12
            color: (Polkit.flow !== null
                && (Polkit.flow.supplementaryIsError || Polkit.flow.failed))
              ? Theme.danger : Qt.alpha(Settings.muted, 0.9)
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
          }

          // Pie: cancelar (Esc también).
          Item {
            width: parent.width
            height: 30

            TextButton {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: Lang.tr("polkit.cancel")
              color: Qt.alpha(Settings.muted, 0.95)
              onClicked: root.cancel()
            }
          }
        }
      }

      // Foco de teclado del campo. La concesión de `keyboardFocus` es
      // asíncrona (niri activa la capa después), así que se reafirma hasta que
      // llega; sin esto el primer intento de escribir se perdería.
      Timer {
        interval: 80
        repeat: true
        running: win.visible
        onTriggered: {
          if (!win.visible) return
          if (root.responseNeeded) {
            if (!field.activeFocus) field.forceActiveFocus()
          } else if (!card.activeFocus) {
            card.forceActiveFocus()
          }
        }
      }

      // Cada vez que aparece un prompt nuevo (otro intento, otra petición), el
      // campo empieza limpio y con el foco.
      Connections {
        target: Polkit.flow
        ignoreUnknownSignals: true

        function onIsResponseRequiredChanged(): void {
          if (Polkit.flow !== null && Polkit.flow.isResponseRequired) {
            field.text = ""
            field.forceActiveFocus()
          }
        }
      }

      // Al cambiar de flujo (petición nueva o fin de la anterior) se vacía el
      // campo aunque el siguiente prompt no cambie `isResponseRequired` (p.
      // ej. si el usuario canceló con texto escrito y el nuevo flujo empieza
      // pidiendo contraseña): la contraseña vieja no debe sobrevivir.
      Connections {
        target: Polkit
        function onFlowChanged(): void { field.text = "" }
      }
    }
  }
}
