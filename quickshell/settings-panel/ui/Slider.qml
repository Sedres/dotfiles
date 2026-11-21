import QtQuick
import qs.services

// Deslizador al estilo Android 17 (el mismo que los ajustes rápidos de la isla,
// `LevelBar`): pista de 16 con los extremos redondeados, esquinas de 2 px hacia
// la manija y una manija fina de 4×44 que flota con 6 px de hueco a cada lado.
// Clic salta al punto; arrastrar mueve. La lectura numérica va a la derecha
// como texto, sin píldora.
//
// `moved` avisa al SOLTAR (no en cada píxel), para no escribir el archivo a
// cada movimiento. Mientras llega la confirmación, la manija se queda en el
// valor pedido y no vuelve atrás.
Item {
  id: root

  property real from: 0
  property real to: 100
  property real step: 1
  property real value: 0
  property string unit: ""
  property int decimals: 0
  signal moved(real value)

  width: 360
  height: 52

  property bool dragging: false
  property bool settling: false
  property real dragValue: 0

  readonly property real shownValue: (root.dragging || root.settling) ? root.dragValue : root.value
  readonly property real frac: root.to > root.from
    ? Math.max(0, Math.min(1, (root.shownValue - root.from) / (root.to - root.from))) : 0

  readonly property real pad: Theme.sliderThumbW / 2 + Theme.sliderGap
  readonly property real travel: Math.max(1, track.width - root.pad * 2)

  function valueFromX(x: real): real {
    var t = Math.max(0, Math.min(1, (x - root.pad) / root.travel))
    var raw = root.from + t * (root.to - root.from)
    var s = root.step > 0 ? root.from + Math.round((raw - root.from) / root.step) * root.step : raw
    s = Math.max(root.from, Math.min(root.to, s))
    var p = Math.pow(10, root.decimals)
    return Math.round(s * p) / p
  }

  Timer {
    id: settleTimer
    interval: 400
    onTriggered: root.settling = false
  }
  onValueChanged: {
    if (!root.dragging && root.settling && root.value === root.dragValue) {
      root.settling = false
      settleTimer.stop()
    }
  }

  Item {
    id: track
    anchors.left: parent.left
    anchors.right: readout.left
    anchors.rightMargin: 14
    anchors.top: parent.top
    anchors.bottom: parent.bottom

    Canvas {
      id: canvas
      anchors.fill: parent
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()

      Connections {
        target: root
        function onFracChanged() { canvas.requestPaint() }
      }
      Connections {
        target: Theme
        function onAccentChanged() { canvas.requestPaint() }
        function onForegroundChanged() { canvas.requestPaint() }
      }

      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()

        var w = width
        var h = Theme.sliderTrackH
        var y = (height - h) / 2
        var r = h / 2
        var ri = Theme.sliderInside
        var thumbX = root.pad + root.frac * root.travel - Theme.sliderThumbW / 2
        var active = thumbX - Theme.sliderGap
        var rest = thumbX + Theme.sliderThumbW + Theme.sliderGap

        function trackPath(x0, x1) {
          var rl = (x0 <= 0) ? r : ri
          var rr = (x1 >= w) ? r : ri
          ctx.beginPath()
          ctx.moveTo(x0 + rl, y)
          ctx.lineTo(x1 - rr, y)
          ctx.quadraticCurveTo(x1, y, x1, y + rr)
          ctx.lineTo(x1, y + h - rr)
          ctx.quadraticCurveTo(x1, y + h, x1 - rr, y + h)
          ctx.lineTo(x0 + rl, y + h)
          ctx.quadraticCurveTo(x0, y + h, x0, y + h - rl)
          ctx.lineTo(x0, y + rl)
          ctx.quadraticCurveTo(x0, y, x0 + rl, y)
          ctx.closePath()
        }

        if (rest < w - 0.5) {
          trackPath(rest, w)
          ctx.fillStyle = Qt.alpha(Theme.foreground, 0.16)
          ctx.fill()
        }
        if (active > 0.5) {
          trackPath(0, active)
          ctx.fillStyle = Theme.accent
          ctx.fill()
        }
      }
    }

    // La manija: una barra fina y alta. Se ensancha un poco al agarrarla.
    Item {
      id: thumb
      height: Theme.sliderThumbH
      anchors.verticalCenter: parent.verticalCenter
      width: root.dragging ? Theme.sliderThumbW + 2 : Theme.sliderThumbW
      x: root.pad + root.frac * root.travel - width / 2

      Behavior on width {
        NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline
                          easing.bezierCurve: Theme.curveStandard }
      }
      Behavior on x {
        enabled: !root.dragging
        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
      }

      // Halo de arrastre: el eco de la elevación, solo mientras se arrastra.
      Rectangle {
        anchors.centerIn: parent
        width: parent.width + Theme.sliderGap * 2 + 8
        height: parent.height
        radius: Theme.pill(height)
        color: Qt.alpha(Theme.accent, 0.22)
        opacity: root.dragging ? 1 : 0
        scale: root.dragging ? 1 : 0.75
        Behavior on opacity { NumberAnimation { duration: Theme.durShort2 } }
        Behavior on scale {
          NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline
                            easing.bezierCurve: Theme.curveStandard }
        }
      }

      Rectangle {
        anchors.fill: parent
        radius: Theme.pill(width)
        color: Theme.accent
      }
    }

    MouseArea {
      id: dragArea
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onPressed: (m) => {
        root.dragging = true
        root.settling = false
        settleTimer.stop()
        root.dragValue = root.valueFromX(m.x)
      }
      onPositionChanged: (m) => {
        if (!root.dragging) return
        root.dragValue = root.valueFromX(m.x)
      }
      onReleased: {
        root.dragging = false
        root.settling = true
        settleTimer.restart()
        root.moved(root.dragValue)
      }
      onCanceled: {
        root.dragging = false
        root.settling = false
        settleTimer.stop()
      }
    }
  }

  Text {
    id: readout
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: 72
    horizontalAlignment: Text.AlignRight
    text: root.shownValue.toFixed(root.decimals) + (root.unit !== "" ? " " + root.unit : "")
    textFormat: Text.PlainText
    color: Theme.foreground
    font.pixelSize: Theme.tLabelL
    font.weight: Font.DemiBold
  }
}
