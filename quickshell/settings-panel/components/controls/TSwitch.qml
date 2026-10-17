import QtQuick
import qs.services
// `Icon` vive un nivel arriba (components/Icon.qml) y desde aquí no se ve sin
// importar el módulo: los archivos del mismo directorio se ven entre sí, los
// de los directorios hermanos no.
import qs.components

// Interruptor de Material 3.
//
// ── Los colores, de la documentación del componente ──────────────────────────
// (material-components/android/docs/components/Switch.md)
//
//   manija    colorOutline  apagada  →  colorOnPrimary  encendida
//   pista     surfaceContainerHighest  apagada  →  colorPrimary  encendida
//   contorno  colorOutline  apagada  →  TRANSPARENTE encendida
//   glifo     (ninguno)     apagada  →  16 dp, sobre la manija
//
// Ese "el contorno de la pista desaparece al encender" es lo que hace que el
// estado apagado se lea como una casilla vacía y el encendido como una de
// color lleno, en vez de dos píldoras del mismo peso. Antes la pista apagada
// era un gris plano sin borde: con un tema claro se fundía con la tarjeta.
//
// ── El detalle expresivo ────────────────────────────────────────────────────
// La manija CRECE al pulsarla, de 24 a 28 dp, y lo hace con muelle. No es un
// adorno: es lo que dice el gesto de "voy a mover esto" antes de que se mueva,
// y es el movimiento con el que M3 Expressive diferencia un control de otro.
Item {
  id: root

  property bool checked: false
  signal toggled(bool value)

  // El blanco de pulsación es más alto que lo que se ve. 48 px es el mínimo de
  // celda de Material, y aunque la pieza mida 32 de alto, tener que apuntar a
  // 32 px en mitad de una fila de 68 es empezar mal el gesto.
  implicitWidth: Theme.switchTrackW
  implicitHeight: Theme.switchTrackW > Theme.touchTarget ? Theme.touchTarget
                                                          : Theme.switchTrackW
  width: Theme.switchTrackW
  height: Theme.switchTrackH

  property bool held: false

  // ── La pista ────────────────────────────────────────────────────────────
  Rectangle {
    id: track
    width: Theme.switchTrackW
    height: Theme.switchTrackH
    radius: Theme.pill(height)
    anchors.verticalCenter: parent.verticalCenter
    color: root.checked ? Theme.accent : Theme.surface(Theme.sHighest)
    Behavior on color { ColorAnimation { duration: Theme.motionMed } }

    // El contorno. Encendido se va porque la pista ya es de color y el borde
    // solo añadiría un anillo del mismo tono; apagado es lo que la separa de la
    // tarjeta cuando el tema es claro.
    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      color: "transparent"
      border.color: root.checked ? "transparent" : Theme.outlineColor(Theme.outline)
      border.width: Theme.hairline
      Behavior on border.color { ColorAnimation { duration: Theme.motionMed } }
    }
  }

  // ── La manija ───────────────────────────────────────────────────────────
  // `Rectangle` y no `Item`: lleva `color` —el estado del interruptor vive en
  // su relleno— y `Item` no tiene esa propiedad, así que QML rechazaba el
  // archivo entero al cargar.
  Rectangle {
    id: knob
    readonly property real size: root.held ? Theme.switchKnobPressed : Theme.switchKnob
    width: size
    height: size
    radius: Theme.pill(size)
    // El hueco entre manija y borde es `switchPad` de cada lado, y la manija
    // se para en `trackW - pad - size`. Al crecer, se para en `trackW - pad -
    // size` también: lo que crece se come aire por los dos lados y no se sale.
    x: root.checked
      ? Theme.switchTrackW - Theme.switchPad - width
      : Theme.switchPad
    y: (Theme.switchTrackH - height) / 2
    color: root.checked ? Theme.onAccent : Theme.outlineColor(Theme.outline)
    Behavior on x {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
    }
    Behavior on width {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
    }
    Behavior on height {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionMed } }

    // El glifo de estado: un ✓ del color de la pista, que al estar sobre la
    // manija se lee como un agujero. Con el glifo encima, el estado encendido ya
    // no depende solo del color —que es justo el problema de un interruptor en
    // una pantalla con daltonismo— y el salto de estado se ve de un vistazo.
    Icon {
      anchors.centerIn: parent
      kind: "check"
      size: Theme.switchIcon
      color: Theme.accent
      opacity: root.checked ? 1 : 0
      scale: root.checked ? 1 : 0.5
      Behavior on opacity { NumberAnimation { duration: Theme.motionShort } }
      Behavior on scale {
        NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
      }
    }
  }

  // ── Interacción ─────────────────────────────────────────────────────────
  MouseArea {
    id: area
    // Más ancho que la pieza y algo más alto: el blanco de pulsación tiene que
    // ser cómodo sin salirse de la fila.
    width: Math.max(parent.width, 48)
    height: Math.max(parent.height, Theme.touchTarget)
    anchors.centerIn: parent
    hoverEnabled: true
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onPressed: root.held = true
    onReleased: {
      root.held = false
      if (containsMouse) root.toggle()
    }
    onCanceled: root.held = false
    onExited: root.held = false
  }

  function toggle(): void {
    if (!root.enabled) return
    root.checked = !root.checked
    root.toggled(root.checked)
  }
}
