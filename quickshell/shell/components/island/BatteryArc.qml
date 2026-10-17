import QtQuick
import qs.services

// Batería como anillo alrededor del icono central (estilo "status circle" del
// Duo): el relleno SUBE desde el hueco inferior (6 h) hacia el cénit por ambos
// lados a la vez (0 % = nada, 100 % = anillo completo salvo el hueco inferior,
// que queda libre para el rayo). Como una batería: al cargar el trazo sube y al
// descargar baja, y los dos lados arrancan en el hueco y se juntan arriba. El
// nivel se lee como un medidor simétrico; un pequeño punto en el hueco
// inferior, justo donde arrancan los dos lados, actúa de terminal. Ese hueco es
// una muesca fina en reposo y se ABRE cuando asoma el rayo de carga, para
// dejarle sitio (el rayo lo dibuja StatusBubble encima, z:3, CENTRADO en el
// hueco). El color del relleno cambia según el nivel: verde (>60 %), accent
// (31-60 %), ámbar (16-30 %) y rojo (≤15 %, crítico), con transición suave al
// cruzar los umbrales.
//
// SOBREMESA (sin batería): no hay nivel que leer, pero el aro es la identidad
// del círculo de estado, así que se dibuja LLENO al 100 %. No es una lectura
// falsa: no hay batería a la que mentir, solo el marco de siempre alrededor del
// icono de red. Ver `shownLevel`.
Item {
  id: root

  property int level: Battery.level
  property bool charging: Battery.charging
  property bool present: Battery.present

  // Nivel EFECTIVO que se pinta. Con batería, el suyo; sin batería (sobremesa),
  // 100 %: el anillo queda completo. El hueco del terminal y los comportamientos
  // se resuelven igual que una batería llena; el COLOR no (ver `targetFill`).
  readonly property int shownLevel: root.present ? root.level : 100

  readonly property color trackColor: Qt.alpha(Settings.foreground, 0.16)

  // El color lo decide `Theme.batteryColor`, el mismo que usa el aviso de
  // batería de los ajustes rápidos. SIN batería (sobremesa) no hay nivel que
  // coloree y el anillo es decorativo: va con el acento del tema. Aquí solo se
  // mueve despacio.
  readonly property color targetFill: root.present
    ? Theme.batteryColor(root.shownLevel) : Settings.accent
  property color fillColor: root.targetFill

  // Hueco inferior del anillo, en radianes: una muesca fina en reposo (marca
  // dónde arranca el medidor) y ABIERTO de par en par mientras asoma el rayo
  // de carga (enchufe puesto o cargando, la misma condición que usa
  // StatusBubble). Es la PISTA la que se abre para dejarle sitio; el rayo se
  // coloca dentro, CENTRADO (ver StatusBubble). La animación del Behavior hace
  // que el anillo se abra a la vez que el rayo entra, sin un salto seco.
  readonly property real gapClosed: Math.PI / 36   // muesca ~5°
  readonly property real gapOpen: 1.25             // ~72°, hueco amplio para el rayo
  property real gapAngle: (Battery.acOnline || Battery.charging) ? root.gapOpen : root.gapClosed
  Behavior on gapAngle { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

  Canvas {
    id: c
    anchors.fill: parent
    // Siempre pintado: en un sobremesa enseña el anillo lleno (ver shownLevel).
    visible: true

    onPaint: {
      var ctx = c.getContext("2d")
      var s = Math.min(c.width, c.height)
      var cx = c.width / 2
      var cy = c.height / 2

      ctx.reset()

      var r = s * 0.38                    // radio del anillo
      var lw = Math.max(2.6, s * 0.082)   // grosor del anillo
      var gap = root.gapAngle             // hueco inferior (muesca o abierto, ver arriba)
      var bottom = Math.PI / 2            // punto inferior del círculo (6 h)
      var frac = Math.max(0, Math.min(1, root.shownLevel / 100 || 0))
      var half = Math.PI - gap / 2        // del borde del hueco al cénit
      var sweep = half * frac

      // Pista (círculo completo, tenue, con el hueco del terminal abajo).
      // Extremos a tope ("butt"): con remates redondos la pista asomaba unos
      // píxeles grises dentro del hueco abierto, junto al rayo.
      ctx.strokeStyle = root.trackColor
      ctx.lineWidth = lw
      ctx.lineCap = "butt"
      ctx.beginPath()
      ctx.arc(cx, cy, r, bottom + gap / 2, bottom + gap / 2 + Math.PI * 2 - gap, false)
      ctx.stroke()

      // Relleno: SUBE desde los bordes del hueco inferior (6 h) hacia el cénit
      // (12 h) por ambos lados a la vez. Al cargar el trazo sube; al descargar
      // baja. A cada lado le toca media vuelta menos medio hueco (π − gap/2),
      // así que al 100 % acaba justo en los bordes y el hueco de abajo queda
      // libre para el rayo.
      if (frac > 0.015) {
        ctx.strokeStyle = root.fillColor
        ctx.lineWidth = lw
        ctx.lineCap = "round"
        // Un lado (el derecho): sube del borde del hueco hacia el cénit.
        ctx.beginPath()
        ctx.arc(cx, cy, r, bottom - gap / 2, bottom - gap / 2 - sweep, true)
        ctx.stroke()
        // El otro lado (el izquierdo): sube del borde del hueco hacia el cénit.
        ctx.beginPath()
        ctx.arc(cx, cy, r, bottom + gap / 2, bottom + gap / 2 + sweep, false)
        ctx.stroke()
      }

      // Terminal: punto en el hueco inferior, donde arrancan ambos lados. Con
      // el hueco abierto (rayo) se desvanece solo —ese sitio pasa a ser del
      // rayo—, así que no hay corte seco: se va a la vez que el anillo se abre.
      var open = Math.max(0, Math.min(1,
        (gap - root.gapClosed) / (root.gapOpen - root.gapClosed)))
      var tr = Math.max(1.4, lw * 0.55)
      ctx.fillStyle = Qt.alpha(Settings.foreground, 0.3 * (1 - open))
      ctx.beginPath()
      ctx.arc(cx, cy + r, tr, 0, Math.PI * 2)
      ctx.fill()
    }

    Connections {
      target: root
      function onLevelChanged() { c.requestPaint() }
      function onChargingChanged() { c.requestPaint() }
      function onPresentChanged() { c.requestPaint() }
      function onFillColorChanged() { c.requestPaint() }
      function onGapAngleChanged() { c.requestPaint() }
    }
  }

  // Transición suave del color de relleno al cruzar los umbrales de nivel.
  Behavior on fillColor { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }

  Behavior on opacity { NumberAnimation { duration: 200 } }
}