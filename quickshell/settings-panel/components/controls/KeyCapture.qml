import QtQuick
import qs.services

// Campo que CAPTURA una combinación de teclas y la escribe con el nombre que
// entiende niri (`Mod+Shift+Slash`, `XF86AudioRaiseVolume`, `Print`…).
//
// ── Por qué hay que traducir el nombre ───────────────────────────────────────
// Qt entrega un código numérico (`event.key`) y niri espera el nombre de
// libxkbcommon (`Slash`, `Prior`, `BackSpace`). No coinciden en casi nada, así
// que la traducción es obligatoria; sin ella habría que pedirle al usuario que
// escriba «Slash» a mano, que es justo lo que este control viene a quitar.
//
// ── Sobre `Mod` ───────────────────────────────────────────────────────────────
// La tecla Windows/Super se escribe «Super» o «Mod» indistintamente: niri trae
// `Mod` definido como Super. Aquí se emite «Mod», que es como está escrito casi
// todo keybinds.kdl, para que las combinaciones nuevas no canten al lado de las
// viejas. Un bind que ya dijera «Super» no se toca mientras no se recapture.
//
// ── Escape ────────────────────────────────────────────────────────────────────
// Escape SIN modificadores cancela la captura en vez de asignarse: es la salida
// natural del gesto y, sin esto, capturar Escape cerraría además el panel (hay
// un `Shortcut` de ventana). CON modificadores —`Mod+Escape`— sí es una tecla
// normal.
Item {
  id: root

  property string value: ""
  property bool listening: false
  signal captured(string combo)

  height: 40

  Rectangle {
    anchors.fill: parent
    radius: Theme.radiusM
    color: root.listening ? Theme.surface(Theme.sHigh) : Theme.surface(Theme.sBase)
    border.color: root.listening
      ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: root.listening ? 2 : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.width { NumberAnimation { duration: Theme.motionShort } }

    Text {
      anchors.fill: parent
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      text: root.listening ? Lang.tr("key.press")
                           : (root.value !== "" ? root.value : Lang.tr("key.unassigned"))
      color: (root.listening || root.value !== "")
        ? Theme.foreground : Qt.alpha(Theme.muted, 0.8)
      font.pixelSize: Theme.tBodyM
      font.family: root.value !== "" && !root.listening ? "monospace" : ""
    }

    MouseArea {
      anchors.fill: parent
      onClicked: { root.listening = true; catcher.forceActiveFocus() }
      onWheel: (w) => root._wheel(w)
    }

    Component.onCompleted: root._buildNamedKeys()

    // El que recibe las teclas. Tiene que ser un `Item` con foco para que
    // `Keys.onPressed` llegue; con el ratón solo, no habría teclado que leer.
    Item {
      id: catcher
      anchors.fill: parent
      focus: false
      Keys.onPressed: (e) => root._key(e)
    }
  }

  function _mods(m: int): string {
    var out = []
    if (m & Qt.MetaModifier) out.push("Mod")
    if (m & Qt.ControlModifier) out.push("Ctrl")
    if (m & Qt.AltModifier) out.push("Alt")
    if (m & Qt.ShiftModifier) out.push("Shift")
    return out.join("+")
  }

  function _isModifier(k: int): bool {
    return k === Qt.Key_Control || k === Qt.Key_Shift
        || k === Qt.Key_Alt || k === Qt.Key_AltGr || k === Qt.Key_Meta
  }

  function _keyName(k: int, text: string): string {
    // Letras y dígitos: el código de Qt ES el ASCII en mayúscula, así que no
    // hace falta tabla.
    if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k)
    if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k)
    if (k >= Qt.Key_F1 && k <= Qt.Key_F35) return "F" + (k - Qt.Key_F1 + 1)
    // El mapa por dentro, con asignaciones por índice: en un literal de objeto
    // `Qt.Key_Space: "Space"` sería un ERROR (un nombre con punto no es una
    // clave válida), así que las claves se montan fuera.
    var named = root._namedKeys
    if (named[k] !== undefined) return named[k]
    // Último recurso: la letra que Qt diga, en mayúscula. Cubre teclados que no
    // están en la tabla sin dejar la captura muda.
    var t = (text || "").toUpperCase()
    return t.length === 1 ? t : ""
  }

  // La tabla se monta UNA vez. Es un `property var`, no constante, porque hay
  // que llenarla con asignaciones; las constantes de QML no se pueden tocar.
  property var _namedKeys: ({})
  function _buildNamedKeys(): void {
    if (Object.keys(root._namedKeys).length > 0) return
    var m = root._namedKeys
    m[Qt.Key_Space] = "Space"
    m[Qt.Key_Return] = "Return"
    m[Qt.Key_Enter] = "Return"
    m[Qt.Key_Tab] = "Tab"
    m[Qt.Key_Backspace] = "BackSpace"
    m[Qt.Key_Escape] = "Escape"
    m[Qt.Key_Delete] = "Delete"
    m[Qt.Key_Insert] = "Insert"
    m[Qt.Key_Home] = "Home"
    m[Qt.Key_End] = "End"
    m[Qt.Key_PageUp] = "Prior"
    m[Qt.Key_PageDown] = "Next"
    m[Qt.Key_Left] = "Left"
    m[Qt.Key_Right] = "Right"
    m[Qt.Key_Up] = "Up"
    m[Qt.Key_Down] = "Down"
    m[Qt.Key_Print] = "Print"
    m[Qt.Key_Menu] = "Menu"
    m[Qt.Key_CapsLock] = "Caps_Lock"
    m[Qt.Key_ScrollLock] = "Scroll_Lock"
    m[Qt.Key_Pause] = "Pause"
    m[Qt.Key_SysReq] = "Sys_Req"
    m[Qt.Key_NumLock] = "Num_Lock"
    m[Qt.Key_Slash] = "Slash"
    m[Qt.Key_Period] = "Period"
    m[Qt.Key_Comma] = "Comma"
    m[Qt.Key_Semicolon] = "Semicolon"
    m[Qt.Key_Apostrophe] = "Apostrophe"
    m[Qt.Key_BracketLeft] = "BracketLeft"
    m[Qt.Key_BracketRight] = "BracketRight"
    m[Qt.Key_Backslash] = "Backslash"
    m[Qt.Key_Minus] = "Minus"
    m[Qt.Key_Equal] = "Equal"
    m[Qt.Key_QuoteLeft] = "Grave"
    // Teclas multimedia y de brillo. Ojo: en Qt 6 los nombres viejos de Qt 5
    // (`Key_AudioRaiseVolume`, `Key_AudioMute`…) NO existen — en el QML de esta
    // build valen `undefined`, y asignarlos escribiría todos en un mismo hueco
    // «undefined» machacándose uno a otro. Se usan los de Qt 6, que son los que
    // llegan de verdad en `event.key` cuando se pulsa la tecla física:
    //   Key_VolumeUp      = XF86AudioRaiseVolume
    //   Key_VolumeDown    = XF86AudioLowerVolume
    //   Key_VolumeMute    = XF86AudioMute
    //   Key_MediaPlay     = XF86AudioPlay
    //   Key_MediaStop     = XF86AudioStop
    //   Key_MediaPrevious = XF86AudioPrev
    //   Key_MediaNext     = XF86AudioNext
    //   Key_MediaPause    = XF86AudioPause
    //   Key_MicMute       = XF86AudioMicMute
    // y se emite el nombre de xkb porque es el que espera niri.
    m[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume"
    m[Qt.Key_VolumeDown] = "XF86AudioLowerVolume"
    m[Qt.Key_VolumeMute] = "XF86AudioMute"
    m[Qt.Key_MediaPlay] = "XF86AudioPlay"
    m[Qt.Key_MediaStop] = "XF86AudioStop"
    m[Qt.Key_MediaPrevious] = "XF86AudioPrev"
    m[Qt.Key_MediaNext] = "XF86AudioNext"
    m[Qt.Key_MediaPause] = "XF86AudioPause"
    m[Qt.Key_MicMute] = "XF86AudioMicMute"
    m[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp"
    m[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown"
    m[Qt.Key_HomePage] = "XF86HomePage"
    m[Qt.Key_Search] = "XF86Search"
    m[Qt.Key_Calculator] = "XF86Calculator"
    m[Qt.Key_LaunchMail] = "XF86Mail"
    m[Qt.Key_Standby] = "XF86Standby"
    m[Qt.Key_Sleep] = "XF86Sleep"
    m[Qt.Key_WakeUp] = "XF86WakeUp"
    m[Qt.Key_PowerOff] = "XF86PowerOff"
    m[Qt.Key_Hibernate] = "XF86Hibernate"
    m[Qt.Key_Back] = "XF86Back"
    m[Qt.Key_Forward] = "XF86Forward"
    m[Qt.Key_Refresh] = "XF86Refresh"
    m[Qt.Key_Stop] = "XF86Stop"
  }

  function _key(e): void {
    if (!root.listening) return
    e.accepted = true
    if (root._isModifier(e.key)) return
    var mods = e.modifiers
    var hasStrong = (mods & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) !== 0
    if (e.key === Qt.Key_Escape && !hasStrong) { root.listening = false; return }
    var name = root._keyName(e.key, e.text)
    if (name === "") return
    var prefix = root._mods(mods)
    root.value = prefix !== "" ? prefix + "+" + name : name
    root.listening = false
    root.captured(root.value)
  }

  function _wheel(w): void {
    if (!root.listening) return
    w.accepted = true
    var dir = ""
    if (w.angleDelta.y > 0) dir = "WheelScrollUp"
    else if (w.angleDelta.y < 0) dir = "WheelScrollDown"
    else if (w.angleDelta.x > 0) dir = "WheelScrollRight"
    else if (w.angleDelta.x < 0) dir = "WheelScrollLeft"
    if (dir === "") return
    var prefix = root._mods(w.modifiers)
    root.value = prefix !== "" ? prefix + "+" + dir : dir
    root.listening = false
    root.captured(root.value)
  }
}
