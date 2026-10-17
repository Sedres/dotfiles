import QtQuick
import qs.services

// Anillo circular de cuenta atrás para la notificación: se vacía desde las 12h
// en sentido horario según `progress` (1 = lleno, 0 = vacío).
//
// Implementado con Canvas 2D: `ctx.arc()` nativo con antialias suave. El intento
// previo con `QtQuick.Shapes` salía **pixelado** en esta build de Qt (y los
// `ShapePath`/`PathArc` no antialiasan el trazo); Canvas lo resuelve dibujando
// el arco con cobertura suave de píxeles.
Item {
  id: root

  // Progreso restante y color del trazo (acento / rojo crítica / tenue baja).
  property real progress: 1
  // Antes "#6fc2ff" literal aquí, que es el mismo valor que el acento por
  // defecto: dos fuentes para el mismo color. La única instancia del shell
  // (Island) lo sobrescribe con Notifications.stripeColor, así que aquel valor
  // nunca llegaba a verse.
  property color strokeColor: Settings.accent

  // Grosor del trazo; el radio de la línea central se deriva de la caja para
  // que el anillo quede siempre concéntrico: rr = min(w,h)/2 − trazo/2.
  property real strokeWidth: 3

  // Repinta al cambiar progreso, color o tamaño de la caja.
  onProgressChanged: ring.requestPaint()
  onStrokeColorChanged: ring.requestPaint()
  onWidthChanged: ring.requestPaint()
  onHeightChanged: ring.requestPaint()

  Canvas {
    id: ring
    anchors.fill: parent
    antialiasing: true

    readonly property real rr: (Math.min(ring.width, ring.height) - root.strokeWidth) / 2
    // Tapas redondas solo mientras hay depleción (lleno/vacío: planas).
    readonly property bool depleting: root.progress > 0.001 && root.progress < 0.999

    onPaint: {
      var ctx = ring.getContext("2d")
      ctx.clearRect(0, 0, ring.width, ring.height)
      if (root.progress <= 0.001 || ring.rr <= 0) return

      var cx = ring.width / 2
      var cy = ring.height / 2
      // Arco restante: desde la punta (12h + lo vaciado) en sentido horario
      // hasta las 12h; con progress=1 dibuja el círculo completo.
      var a0 = -Math.PI / 2 + (1 - root.progress) * 2 * Math.PI
      var a1 = -Math.PI / 2 + 2 * Math.PI

      ctx.beginPath()
      ctx.arc(cx, cy, ring.rr, a0, a1, false)
      ctx.lineWidth = root.strokeWidth
      ctx.lineCap = ring.depleting ? "round" : "butt"
      ctx.strokeStyle = root.strokeColor
      ctx.stroke()
    }
  }
}