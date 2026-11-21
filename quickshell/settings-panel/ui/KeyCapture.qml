import QtQuick
import qs.services

// Campo de combinación: se hace clic y se pulsa la tecla. Escribe la
// combinación en el formato de niri (Mod+Ctrl+Shift+Key), así que no hace
// falta acertar el nombre de cada tecla. Esc sin modificadores cancela.
Rectangle {
  id: root

  property string value: ""
  property string placeholder: ""
  signal captured(string value)

  implicitWidth: 280
  implicitHeight: 40
  width: implicitWidth
  height: implicitHeight
  radius: height / 2
  color: Theme.surface(Theme.sBase)
  border.color: root.activeFocus ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
  border.width: root.activeFocus ? 2 : Theme.hairline

  readonly property var named: ({
    [Qt.Key_Space]: "Space", [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return",
    [Qt.Key_Tab]: "Tab", [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete",
    [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home", [Qt.Key_End]: "End",
    [Qt.Key_PageUp]: "Page_Up", [Qt.Key_PageDown]: "Page_Down",
    [Qt.Key_Left]: "Left", [Qt.Key_Right]: "Right", [Qt.Key_Up]: "Up", [Qt.Key_Down]: "Down",
    [Qt.Key_Print]: "Print", [Qt.Key_Pause]: "Pause",
    [Qt.Key_Comma]: "Comma", [Qt.Key_Less]: "Comma",
    [Qt.Key_Period]: "Period", [Qt.Key_Greater]: "Period",
    [Qt.Key_Minus]: "Minus", [Qt.Key_Equal]: "Equal",
    [Qt.Key_Semicolon]: "Semicolon", [Qt.Key_Apostrophe]: "Apostrophe",
    [Qt.Key_Slash]: "Slash", [Qt.Key_Backslash]: "Backslash",
    [Qt.Key_BracketLeft]: "BracketLeft", [Qt.Key_BracketRight]: "BracketRight",
    [Qt.Key_QuoteLeft]: "Grave"
  })

  // Con Shift, Qt entrega el símbolo y no la tecla: se devuelve la tecla base.
  readonly property var shifted: ({
    [Qt.Key_Exclam]: "1", [Qt.Key_At]: "2", [Qt.Key_NumberSign]: "3",
    [Qt.Key_Dollar]: "4", [Qt.Key_Percent]: "5", [Qt.Key_AsciiCircum]: "6",
    [Qt.Key_Ampersand]: "7", [Qt.Key_Asterisk]: "8", [Qt.Key_ParenLeft]: "9",
    [Qt.Key_ParenRight]: "0"
  })

  function keyName(k: int): string {
    if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(65 + k - Qt.Key_A)
    if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(48 + k - Qt.Key_0)
    if (k >= Qt.Key_F1 && k <= Qt.Key_F35) return "F" + (k - Qt.Key_F1 + 1)
    if (root.shifted[k] !== undefined) return root.shifted[k]
    if (root.named[k] !== undefined) return root.named[k]
    return ""
  }

  function comboOf(event): string {
    var base = root.keyName(event.key)
    if (base === "") return ""
    var m = event.modifiers
    var parts = []
    if (m & Qt.MetaModifier) parts.push("Mod")
    if (m & Qt.ControlModifier) parts.push("Ctrl")
    if (m & Qt.ShiftModifier || root.shifted[event.key] !== undefined) parts.push("Shift")
    if (m & Qt.AltModifier) parts.push("Alt")
    parts.push(base)
    return parts.join("+")
  }

  Text {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: 16
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    elide: Text.ElideRight
    text: root.activeFocus ? Lang.tr("bind.capture")
        : (root.value !== "" ? root.value : root.placeholder)
    textFormat: Text.PlainText
    color: root.value !== "" || root.activeFocus ? Theme.foreground : Qt.alpha(Theme.muted, 0.8)
    font.family: "monospace"
    font.pixelSize: Theme.tBodyL
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: root.forceActiveFocus()
  }

  Keys.onPressed: (event) => {
    event.accepted = true
    if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) {
      root.focus = false
      return
    }
    var combo = root.comboOf(event)
    if (combo === "") return
    root.captured(combo)
    root.focus = false
  }
}
