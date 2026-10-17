import QtQuick
import qs.services

// Anillo de progreso de la burbuja de medios (espejo de BatteryArc pero para
// el tiempo de reproducción): pista circular tenue completa y relleno accent
// que avanza EN SENTIDO HORARIO desde el cénit (12 h) según `fraction` (0..1),
// con extremos redondeados y un punto terminal en el borde vivo del relleno.
// Repinta al cambiar fraction (viene de Media.progress, que avanza en vivo).
Item {
  id: root

  property real fraction: 0
  property bool present: true
  property color fillColor: Settings.accent

  readonly property color trackColor: Qt.alpha(Settings.foreground, 0.16)

  Canvas {
    id: c
    anchors.fill: parent
    visible: root.present

    onPaint: {
      var ctx = c.getContext("2d")
      var s = Math.min(c.width, c.height)
      var cx = c.width / 2
      var cy = c.height / 2
      ctx.reset()

      var r = s * 0.38                    // radio del anillo
      var lw = Math.max(2.4, s * 0.075)   // grosor del anillo
      var start = -Math.PI / 2            // cénit (12 h)
      var frac = Math.max(0, Math.min(1, root.fraction || 0))

      // Pista (círculo completo, tenue).
      ctx.strokeStyle = root.trackColor
      ctx.lineWidth = lw
      ctx.lineCap = "round"
      ctx.beginPath()
      ctx.arc(cx, cy, r, 0, Math.PI * 2, false)
      ctx.stroke()

      // Relleno: avanza en sentido horario desde el cénit.
      if (frac > 0.004) {
        ctx.strokeStyle = root.fillColor
        ctx.lineWidth = lw
        ctx.lineCap = "round"
        ctx.beginPath()
        ctx.arc(cx, cy, r, start, start + Math.PI * 2 * frac, false)
        ctx.stroke()

        // Terminal: punto en el borde vivo del relleno.
        var a = start + Math.PI * 2 * frac
        var tr = Math.max(1.2, lw * 0.55)
        ctx.fillStyle = root.fillColor
        ctx.beginPath()
        ctx.arc(cx + Math.cos(a) * r, cy + Math.sin(a) * r, tr, 0, Math.PI * 2)
        ctx.fill()
      }
    }

    Connections {
      target: root
      function onFractionChanged() { c.requestPaint() }
      function onPresentChanged() { c.requestPaint() }
      function onFillColorChanged() { c.requestPaint() }
    }
  }
}