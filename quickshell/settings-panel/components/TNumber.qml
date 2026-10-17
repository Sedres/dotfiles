import QtQuick
import QtQuick.Controls
import qs.services

// El número del deslizador, editable: se pulsa y se escribe.
//
// Antes el valor era un `Text` de solo lectura al final de la fila, y para
// poner un número exacto había que buscar el píxel del deslizador y acertar con
// el ratón, o machacar la flecha del teclado. Con este control se teclea.
//
// En el rediseño este control pasa a ser la mitad del asunto: hay veinte
// ajustes numéricos que se quedan SOLO con él, sin pista delante (ver
// `ConfigPanel.clusters`), y los otros veintisiete lo tienen al lado. Es decir,
// el campo es el control de casi la mitad de las filas numéricas del panel, y
// por eso lleva el mismo peso visual que el interruptor y no el de una nota al
// pie de una fila.
//
// ── La piel ────────────────────────────────────────────────────────────────
// Un campo relleno de Material: superficie `surfaceContainerHighest` en
// reposo, píldora (radio = alto/2) porque es un valor corto, y el indicador de
// foco de 2 px del acento por encima del de 1 px del reposo — M3.reserve 3 px
// para el foco, y con 1 px no se distingue de un borde normal.
//
// ── Lo que trae, y por qué ──────────────────────────────────────────────────
//   · Enter escribe, Escape deja como estaba, y perder el foco también escribe
//     (si no, al clicar fuera se perdía lo tecleado sin avisar).
//   · La rueda sube y baja de uno en `step`. Es lo que se hace con un spinner,
//     pero sin las flechitas que hay que acertar.
//   · Acota a [min, max] y ajusta al `step` desde `from`, para que lo tecleado
//     sea siempre un valor que el deslizador pueda representar.
Item {
  id: root

  // Lo que se escribe y lo que sale. Se separan porque mientras se escribe puede
  // haber basura (un "-" suelto) que no es un número todavía.
  property real value: 0
  property real from: 0
  property real to: 1
  property real step: 1
  property int decimals: 0

  // La unidad va DENTRO del campo y no fuera, al lado. Antes era un `Text`
  // suelto a la izquierda del número, y al cambiar la unidad ("px" → "ms") el
  // ancho de la columna se movía y la pista del deslizador se alargaba o se
  // metía bajo el número. Dentro, el campo crece y la pista no se entera.
  property string unit: ""

  signal committed(real v)

  readonly property bool editing: input.activeFocus
  readonly property real clamped: Math.max(from, Math.min(to, value))

  readonly property int boxH: 40
  readonly property int padX: 14

  implicitHeight: boxH
  implicitWidth: box.width
  height: boxH
  width: box.width

  function format(n: real): string {
    var d = Math.pow(10, decimals)
    var r = Math.round(n * d) / d
    return decimals > 0 ? r.toFixed(decimals) : String(r)
  }

  // Lo tecleado → un número que el control puede representar.
  function sanitize(t: string): real {
    var n = Number(String(t).trim())
    if (isNaN(n)) return root.clamped
    n = Math.max(root.from, Math.min(root.to, n))
    if (root.step > 0) {
      // Al `step` respecto de `from`, no del 0: si el ajuste va de 0.2 a 0.9 de
      // 0.05 en 0.05, escribir 0.33 tiene que acabar en 0.35, no en 0.30 o 0.35
      // según por dónde se multiplicase.
      var k = Math.round((n - root.from) / root.step)
      n = root.from + k * root.step
      n = Math.max(root.from, Math.min(root.to, n))
    }
    var d = Math.pow(10, root.decimals)
    return Math.round(n * d) / d
  }

  function _commit(t: string): void {
    var n = root.sanitize(t)
    if (n !== root.clamped) root.committed(n)
  }

  function _nudge(dir: int): void {
    root.committed(root.sanitize(root.format(root.clamped + dir * root.step)))
  }

  // El ancho se ajusta al número: "0" ocupa mucho menos que "10000", y con un
  // ancho fijo el campo parecería más ancho de lo que es. Editando se ensancha
  // a un tamaño cómodo para teclear, que es lo que hace cualquier campo.
  readonly property int restW: txt.implicitWidth + unitTxt.implicitWidth
                            + (unitTxt.visible ? 5 : 0) + padX * 2
  readonly property int editW: 96 + (unitTxt.visible ? unitTxt.implicitWidth + 5 : 0)

  Rectangle {
    id: box
    width: root.editing ? root.editW : Math.max(48, root.restW)
    height: root.boxH
    radius: Theme.pill(height)
    anchors.verticalCenter: parent.verticalCenter
    color: root.editing
      ? Theme.surface(Theme.sHigh)
      : area.containsMouse ? Theme.surface(Theme.sBase + 0.03) : Theme.surface(Theme.sBase)
    // 2 px con el foco y 1 px en reposo: es la diferencia entre «el indicador de
    // foco de Material» y «un borde más». Con 1 px siempre no se veía cuál de
    // los dos era.
    border.color: root.editing
      ? Theme.accent
      : Qt.alpha(Theme.foreground, area.containsMouse ? Theme.outline : Theme.outlineVariant)
    border.width: root.editing ? 2 : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on width {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
    }

    Row {
      anchors.centerIn: parent
      spacing: 5

      Text {
        id: txt
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.editing
        text: root.format(root.clamped)
        color: Theme.foreground
        font.pixelSize: Theme.tLabelL
        font.weight: Font.DemiBold
        // Monoespaciado: las cifras de un ancho de píxeles se comparan entre sí
        // más de un vistazo con el 1 y el 7 de ancho fijo.
        font.family: "monospace"
      }

      Text {
        id: unitTxt
        anchors.verticalCenter: parent.verticalCenter
        visible: root.unit !== "" && !root.editing
        text: root.unit
        color: Qt.alpha(Theme.muted, 0.95)
        font.pixelSize: Theme.tLabelM
      }
    }

    // El campo de verdad. Nace con el texto ya seleccionado, que es lo que
    // hace útil esto: pulsar y escribir REEMPLAZA en vez de tener que borrar
    // antes. `selectAll()` en `onActiveFocusChanged`, y no en el arranque,
    // porque nace sin foco.
    TextField {
      id: input
      anchors.fill: parent
      anchors.leftMargin: root.padX - 2
      anchors.rightMargin: root.padX - 2
      visible: root.editing
      text: root.format(root.clamped)
      color: Theme.foreground
      selectionColor: Qt.alpha(Theme.accent, 0.4)
      selectedTextColor: Theme.foreground
      font.pixelSize: Theme.tLabelL
      font.family: "monospace"
      horizontalAlignment: TextInput.AlignRight
      selectByMouse: true
      verticalAlignment: TextInput.AlignVCenter
      background: null
      // `InputMethodHints` no hace falta: es solo ASCII.
      onAccepted: { root._commit(input.text); input.focus = false }
      Keys.onEscapePressed: {
        // Dejar como estaba: se corta la edición SIN escribir.
        input.text = root.format(root.clamped)
        input.focus = false
      }
      Keys.onUpPressed: { root._nudge(1); input.text = root.format(root.clamped) }
      Keys.onDownPressed: { root._nudge(-1); input.text = root.format(root.clamped) }
      onActiveFocusChanged: {
        if (!activeFocus && root.editing) root._commit(input.text)
        else if (activeFocus) selectAll()
      }
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.IBeamCursor
      // La rueda solo fuera de edición: escribiendo, la rueda la usa el
      // `TextField` para desplazarse, que es lo normal.
      enabled: !root.editing
      onClicked: input.forceActiveFocus()
      onWheel: (wheel) => {
        if (Math.abs(wheel.angleDelta.y) < 15) return
        root._nudge(wheel.angleDelta.y > 0 ? 1 : -1)
        wheel.accepted = true
      }
    }
  }
}
