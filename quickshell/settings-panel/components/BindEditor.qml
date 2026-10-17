import QtQuick
import qs.services
import qs.components
import qs.components.controls

// El editor de UN atajo, EN LA PROPIA FILA.
//
// ── De tarjeta debajo, a la fila misma ──────────────────────────────────────
// Antes esto era una tarjeta con su propio borde que se abría DEBAJO de la fila:
// quedaban dos recuadros anidados —la tarjeta de la categoría y esta— y una
// lista de diez filas de «rótulo + explicación + control», una tras otra, que
// llevaban la categoría de 132 px a ~700. La fila se quedaba arriba, intacta, y
// el formulario crecía a su aire.
//
// Ahora la fila MISMA se vuelve editable y este componente es solo lo de dentro:
// la pastilla de la combinación pasa a ser el campo de captura, el resumen de la
// acción pasa a ser el campo donde se escribe, y ✎ 🗑 pasan a ✓ ✗ 🗑. Ninguna
// de las dos cosas necesita rótulo, porque la fila ya las estaba enseñando con
// su nombre de siempre. El tipo de acción va en una línea aparte, y las
// opciones —que sí son de más— detrás de «Avanzado».
//
// Sin fondo ni borde propios: la superficie la pinta la fila de arriba
// (`BindsEditor`), que es la misma pieza. Aquí solo se reparte lo de dentro.
//
// No escribe nada por su cuenta: junta lo que hay en pantalla y emite `saved`.
// Quien borra y quien añade es el editor de arriba (`BindsEditor`), que es el que
// habla con `BindsConfig`.
Item {
  id: root

  // Para encontrarlo desde fuera (prueba/auto-test): una marca estable.
  objectName: "bindEditor"

  // El atajo que se edita. Se lee para conocer su categoría y sus acciones de
  // más (un bind puede tener varias; aquí solo se edita la primera y el resto se
  // conserva tal cual al guardar).
  property var bind: null

  signal saved(var payload)
  signal cancelled()
  signal removed()

  // ── Estado del editor ─────────────────────────────────────────────────────
  property string keyText: ""
  property bool allowWhenLocked: false
  property bool allowInhibiting: true
  property bool repeat: true
  property string cooldownText: ""
  property string overlayMode: "auto"
  property string overlayText: ""
  property string kind: "niri"
  // La acción, en UN solo campo para los tres tipos: `focus-column-left`,
  // `kitty --ozone-platform=wayland`, `wpctl set-volume …`. Antes el `spawn`
  // partía la orden en «Programa» y «Argumentos» y el `spawn-sh` en «Script»;
  // en una fila de una sola línea no caben dos campos con su rótulo, y la orden
  // entera es justo lo que la fila ya resumía («Lanza: kitty --foo»).
  property string actionText: ""
  // Lo de más: las opciones. Empieza cerrado y se abre solo si el atajo ya trae
  // alguna que se salga de lo normal, para no esconder lo que sí cambia.
  property bool advanced: false

  property var _origActions: []

  readonly property bool valid: root.keyText.trim() !== ""

  readonly property string actionPlaceholder: root.kind === "spawn"
      ? "kitty --ozone-platform=wayland"
      : root.kind === "spawn-sh"
        ? "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.02+"
        : "focus-column-left"

  // El aire de dentro. 12 es el margen al que ya está la pastilla de la
  // combinación en la fila en reposo, así que al abrir el editor los campos no
  // se mueven de sitio; los 10 de arriba y abajo dejan la línea de controles
  // (40) a la misma altura que la tenía centrada la fila de 56.
  readonly property int padX: 12
  readonly property int padY: 10

  // El alto se publica como `implicitHeight` y NO como `height`. Quien mide el
  // editor desde fuera es un `Loader`, y el `Loader` —al colocar el ítem— le
  // escribe su propio alto en `height`: con la binding ahí, se caía, y el editor
  // se quedaba clavado en el alto que tuviera al abrirse (medido: 135 px con
  // «Avanzado» abierto y cerrado). A `implicitHeight` no lo toca nadie.
  implicitHeight: col.implicitHeight + root.padY * 2

  // Carga un atajo en el editor. IMPERATIVO a propósito: los controles guardan
  // su valor en sus propias propiedades, y una `binding` desde aquí se rompería
  // en cuanto el usuario teclea una vez (el control escribe en su propiedad y la
  // binding se cae). Asignando aquí y leyendo al guardar, cada control manda
  // sobre lo suyo y no hay dos verdades.
  function load(b): void {
    root.bind = b
    root._origActions = (b.actions ? b.actions.slice() : [])
    root.keyText = b.key || ""
    var f = b.flags || {}
    root.allowWhenLocked = !!f.allowWhenLocked
    root.allowInhibiting = f.allowInhibiting === undefined ? true : !!f.allowInhibiting
    root.repeat = f.repeat === undefined ? true : !!f.repeat
    root.cooldownText = (f.cooldownMs === null || f.cooldownMs === undefined)
      ? "" : String(f.cooldownMs)
    root.overlayMode = f.overlayMode || "auto"
    root.overlayText = f.overlayText || ""

    var a = root._origActions.length > 0
      ? root._origActions[0] : { kind: "niri", command: "", args: [] }
    root.kind = a.kind || "niri"
    root.actionText = ""
    if (root.kind === "spawn") {
      var prog = (a.args && a.args[0]) || ""
      // El resto de argumentos se muestran REENTRE-COMILLADOS: un argumento con
      // espacios (`hola mundo`) tiene que volver al archivo como UNA pieza, y si
      // el campo enseñara `hola mundo` sin comillas, al guardar se partiría en
      // dos. Lo que se ve es lo que se vuelve a leer.
      var extra = root._joinArgs((a.args || []).slice(1))
      root.actionText = (prog + " " + extra).trim()
    } else if (root.kind === "spawn-sh") {
      root.actionText = (a.args && a.args[0]) || ""
    } else {
      root.actionText = ((a.command || "") + " " + (a.args || []).join(" ")).trim()
    }

    // ¿Hay algo fuera de lo normal? Entonces las opciones se abren solas: si se
    // quedaran cerradas, el atajo enseñaría en la fila una pista («con el
    // bloqueo») que el editor no dejaría ver.
    root.advanced = !!(f.allowWhenLocked
      || f.repeat === false
      || f.allowInhibiting === false
      || (f.cooldownMs !== null && f.cooldownMs !== undefined)
      || (f.overlayMode !== undefined && f.overlayMode !== null && f.overlayMode !== "auto"))

    // Los campos se rellenan a mano por la misma razón que arriba.
    keyCapture.value = root.keyText
    actionField.text = root.actionText
    cooldownField.text = root.cooldownText
    overlayField.text = root.overlayText
  }

  function _splitArgs(s): var {
    var out = []
    // Aparte de los argumentos desnudos, un fragmento entre comillas puede
    // llevar comillas escapadas (`"a\"b"`) gracias a _joinArgs; se deshace el
    // escape al devolverlo.
    var re = /"((?:[^"\\]|\\.)*)"|(\S+)/g
    var m
    while ((m = re.exec(s)) !== null)
      out.push(m[1] !== undefined ? m[1].replace(/\\"/g, '"').replace(/\\\\/g, "\\") : m[2])
    return out
  }

  // Lo inverso de _splitArgs: reentrecomilla un argumento cuando hace falta.
  // Solo se envuelve el que tenga espacios o comillas (o vacío); el resto se
  // deja al desnudo. Así `hola mundo` vuelve a ser UNA pieza al guardarse.
  function _joinArgs(parts): var {
    var out = []
    for (var i = 0; i < parts.length; i++) {
      var s = parts[i]
      if (s === "" || /[\s"]/.test(s))
        out.push('"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"')
      else out.push(s)
    }
    return out.join(" ")
  }

  function payload(): var {
    var actions = []
    if (root.kind === "spawn-sh") {
      // El script va ENTERO y tal cual: `spawn-sh` recibe una sola cadena.
      actions.push({ command: "spawn-sh", args: [actionField.text], kind: "spawn-sh" })
    } else if (root.kind === "spawn") {
      var parts = root._splitArgs(actionField.text.trim())
      actions.push({ command: "spawn", args: parts, kind: "spawn" })
    } else {
      var toks = actionField.text.trim().split(/\s+/)
      if (toks.length === 0 || toks[0] === "") toks = ["focus-column-left"]
      actions.push({ command: toks[0], args: toks.slice(1), kind: "niri" })
    }
    // Las acciones de MÁS se conservan: este editor edita la primera, pero
    // borrar las otras sería perder algo que el usuario escribió en el archivo.
    if (root._origActions.length > 1)
      actions = actions.concat(root._origActions.slice(1))

    var cm = parseInt(cooldownField.text.trim())
    return {
      key: keyCapture.value.trim(),
      flags: {
        allowWhenLocked: root.allowWhenLocked,
        allowInhibiting: root.allowInhibiting,
        repeat: root.repeat,
        cooldownMs: cooldownField.text.trim() === "" || isNaN(cm) ? null : cm,
        overlayMode: root.overlayMode,
        overlayText: overlayField.text
      },
      actions: actions,
      category: root.bind && root.bind.category ? root.bind.category : ""
    }
  }

  Column {
    id: col
    x: root.padX
    y: root.padY
    width: root.width - root.padX * 2
    spacing: 10

    readonly property int gap: 12
    // Los tres botones (✓ ✗ 🗑) más su aire. Se reserva SIEMPRE el ancho de los
    // tres, aunque el borrar no se pinte: así ✓ y ✗ no se mueven de sitio entre
    // un atajo nuevo y uno que ya existe.
    readonly property int btnW: 3 * 36 + 2 * 2
    // La combinación, con el mismo criterio que la pastilla en reposo: sigue a
    // su contenido pero con un tope, para no comerse el campo de la acción.
    readonly property int keyW: Math.max(96, Math.min(180, Math.round(col.width * 0.3)))

    // ── Línea 1: la combinación y la acción, ya editables ──────────────────
    // Esto es la fila de antes, con los dos textos convertidos en sus campos.
    Item {
      width: parent.width
      height: Math.max(Theme.touchTarget, keyCapture.height)

      KeyCapture {
        id: keyCapture
        objectName: "keyCapture"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: col.keyW
        onCaptured: (combo) => { root.keyText = combo }
      }

      TEdit {
        id: actionField
        objectName: "actionField"
        anchors.left: keyCapture.right
        anchors.leftMargin: col.gap
        anchors.right: editorBtns.left
        anchors.rightMargin: col.gap
        anchors.verticalCenter: parent.verticalCenter
        mono: true
        placeholder: root.actionPlaceholder
      }

      Item {
        id: editorBtns
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: col.btnW
        height: Theme.touchTarget

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 2

          BindIconButton {
            kind: "floppy-disk"
            color: root.valid ? Theme.accent : Theme.muted
            enabled: root.valid
            onClicked: root.saved(root.payload())
          }
          BindIconButton {
            kind: "x"
            onClicked: root.cancelled()
          }
          BindIconButton {
            kind: "trash-simple"
            color: Theme.danger
            // Solo se puede borrar un atajo que ya existe: uno nuevo se descarta
            // con ✗.
            visible: root.bind !== null && root.bind.line > 0
            onClicked: root.removed()
          }
        }
      }
    }

    // ── Línea 2: de qué tipo es la acción, y lo de más ─────────────────────
    // «Niri / Programa / Shell» dice cómo se lee el campo de arriba: una orden
    // de niri, un programa con sus argumentos o un script de shell.
    Item {
      width: parent.width
      height: Math.max(Theme.touchTarget, kindSeg.height)

      TSegmented {
        id: kindSeg
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(300, Math.max(180, parent.width - advToggle.width - col.gap))
        options: ["niri", "spawn", "spawn-sh"]
        labels: [Lang.tr("binds.kind.o0"), Lang.tr("binds.kind.o1"), Lang.tr("binds.kind.o2")]
        value: root.kind
        onSelected: (v) => { root.kind = v }
      }

      // «Avanzado»: abre y cierra las opciones. Un galón que apunta a su lado
      // cuando están cerradas, como el de una sección de la barra lateral.
      Item {
        id: advToggle
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: advInner.width + 24
        height: Theme.touchTarget

        Rectangle {
          anchors.fill: parent
          radius: Theme.pill(height)
          color: advArea.containsMouse ? Theme.surface(Theme.sHigh) : "transparent"
          Behavior on color { ColorAnimation { duration: Theme.motionShort } }
        }

        Item {
          id: advInner
          anchors.centerIn: parent
          width: advIcon.width + 6 + advText.width
          height: Math.max(advIcon.height, advText.height)

          Icon {
            id: advIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            kind: root.advanced ? "caret-down" : "caret-right"
            size: 14
            color: Qt.alpha(Theme.muted, 0.95)
          }
          Text {
            id: advText
            anchors.left: advIcon.right
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: Lang.tr("binds.advanced")
            color: Qt.alpha(Theme.muted, 0.95)
            font.pixelSize: Theme.tLabelL
          }
        }

        MouseArea {
          id: advArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.advanced = !root.advanced
        }
      }
    }

    // ── Las opciones, detrás de «Avanzado» ─────────────────────────────────
    // Un `Column` que aparece y desaparece: no ocupa sitio mientras está
    // escondido, porque un `Column` no coloca a los hijos que no se ven.
    Column {
      id: advBlock
      width: parent.width
      spacing: 10
      visible: root.advanced

      // El ancho de los controles de aquí, con el mismo criterio que una fila
      // del panel: se estrechan para reservar un mínimo legible al rótulo.
      readonly property int ctrlW:
        Math.max(140, Math.min(280, advBlock.width - Theme.labelMinWidth - col.gap))

      // Un filete para separar lo de arriba —la tecla y la acción, que son el
      // atajo— de las opciones, que son de más.
      Rectangle {
        width: parent.width
        height: Theme.hairline
        color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
      }

      AdvRow {
        width: parent.width
        label: Lang.tr("adv.lock")

        TSwitch {
          checked: root.allowWhenLocked
          onToggled: (v) => { root.allowWhenLocked = v }
        }
      }

      AdvRow {
        width: parent.width
        label: Lang.tr("adv.repeat")

        TSwitch {
          checked: root.repeat
          onToggled: (v) => { root.repeat = v }
        }
      }

      AdvRow {
        width: parent.width
        label: Lang.tr("adv.inhibit")

        TSwitch {
          checked: root.allowInhibiting
          onToggled: (v) => { root.allowInhibiting = v }
        }
      }

      AdvRow {
        width: parent.width
        label: Lang.tr("adv.cooldown")

        TEdit {
          id: cooldownField
          objectName: "cooldownField"
          width: Math.min(advBlock.ctrlW, 140)
          mono: true
          placeholder: Lang.tr("binds.noLimit")
        }
      }

      AdvRow {
        width: parent.width
        label: Lang.tr("adv.ovTitle")

        TSegmented {
          id: overlaySeg
          width: advBlock.ctrlW
          options: ["auto", "custom", "hidden"]
          labels: [Lang.tr("binds.overlay.o0"), Lang.tr("binds.overlay.o1"), Lang.tr("binds.overlay.o2")]
          value: root.overlayMode
          onSelected: (v) => { root.overlayMode = v }
        }
      }

      AdvRow {
        width: parent.width
        visible: root.overlayMode === "custom"
        label: Lang.tr("adv.title")

        TEdit {
          id: overlayField
          objectName: "overlayField"
          width: advBlock.ctrlW
          placeholder: Lang.tr("binds.exampleAction")
        }
      }
    }

    // El aviso de que falta lo único obligatorio. Va al final, como el error de
    // un formulario: no empuja lo de arriba al aparecer.
    Text {
      width: parent.width
      visible: !root.valid
      text: Lang.tr("binds.needKey")
      color: Theme.danger
      font.pixelSize: Theme.tLabelM
      wrapMode: Text.WordWrap
    }
  }
}
