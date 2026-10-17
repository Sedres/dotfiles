import QtQuick
import qs.services

// Deslizador de Material 3 Expressive.
//
// ── La geometría, y de dónde sale ───────────────────────────────────────────
// Defaults del componente, de su documentación oficial
// (material-components-android/docs/components/Slider.md):
//
//   pista          16 dp de alto, radio = alto/2 → extremos de semicírculo
//   manija          4 dp de ANCHO × 44 dp de alto
//   hueco           6 dp entre la manija y la pista
//   esquinas        2 dp en las esquinas de la pista que miran a la manija
//   marcas          4 dp
//   elevación       2 dp
//
// La manija NO toca la pista: vuela con 6 px de aire a los lados, y por eso es
// una barra vertical de 4 px y no el botón redondo de un slider clásico. Es el
// detalle que hace el componente reconocible, y es también lo que hace que la
// fila necesite 44 px de alto aunque la pista mida 16.
//
// La pista se dibuja con un `Canvas` y no con dos `Rectangle` porque las
// esquinas de 2 dp van SÓLO en el extremo que mira a la manija, y `Rectangle`
// tiene un único `radius`: los cuatro. Con dos rectángulos redondos encajados
// habría que tapar con parches opacos, que sobre una tarjeta translúcida dejan
// un rectángulo visible. El Canvas pinta el contorno entero de una vez, así que
// no hay parche que tapar.
//
// `Shape`/`ShapePath` haría lo mismo con menos código, pero en este Quickshell
// no traza bien (ver la nota del `Shape` que había en Preview.qml).
//
// ── Por qué pinta el valor que se está arrastrando y no el del archivo ──────
// niri recorta algunos valores (un `duration-ms` fuera de rango, un hueco
// gigante) y al soltar la manija daría un tirón hacia atrás si volviera de
// golpe. Aquí se queda quieta y solo cae al valor real cuando la config lo
// confirma, o al vencerse el temporizador si la confirmación nunca llega.
Item {
  id: root

  // ── API ─────────────────────────────────────────────────────────────────
  property real from: 0
  property real to: 1
  property real step: 1
  property real value: 0

  // `committed` al SOLTAR, no en cada píxel: el .kdl se escribe una vez.
  signal committed(real value)
  // `live` en cada paso, para que el número de al lado vaya con la manija.
  signal live(real value)

  // Si el rango tiene topes que Drew numbers, se dibujan. Con menos de 24
  // topes caben; con más, un campo de 4 px cada 2 px es ruido, y se apagan.
  readonly property bool hasStops: root.step > 0 && (root.to - root.from) / root.step <= 24

  // ══════════════════════════════════════════════════════════════════════════
  // PINTAR LA PISTA, O DEJAR QUE LA PINTE OTRO
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Por defecto este deslizador pinta su pista: la parte de la manija hacia la
  // izquierda en acento, y la de hacia la derecha en una superficie alta. Es lo
  // que corresponde a un valor —«cuánto»— y por eso es lo normal.
  //
  // Pero hay deslizadores donde la pista NO es un valor sino un ESCALA: la barra
  // de tono del selector de color. Ahí el relleno no solo sobra, sino que
  // ESTORBA: pinta encima del arcoíris un bloque del color del acento del
  // panel, que es un color que no tiene nada que ver con lo que hay debajo. La
  // barra se veía como un rectángulo de color con un trocito de arcoíris al
  // final, y el propósito de una barra de tono es justamente ver el espectro.
  //
  // Con esto en `false` la pista no se pinta y se ve lo que haya debajo —el
  // arcoíris, en un `Canvas` con `z: -1`—, pero la manija, el arrastre, los
  // topes y las señales siguen siendo los de siempre. No es un deslizador
  // distinto: es el mismo sin la parte que en ese sitio no debe existir.
  property bool pintarPista: true

  implicitWidth: 200
  implicitHeight: Theme.sliderH

  // ── Estado de interacción ───────────────────────────────────────────────
  property bool dragging: false
  property bool pressed: false
  property bool dragMoved: false
  property bool released: false
  property real dragValue: 0

  readonly property real display: (root.dragging || root.released) ? root.dragValue
                                                                  : root.value

  // ── Geometría ───────────────────────────────────────────────────────────
  // El margen que la manija no puede usar: media manija más el hueco. La manija
  // viaja entre `pad` y `width - pad`, que es lo que hace que en los extremos
  // sobre 6 px de pista y no se salga nunca.
  readonly property real pad: Theme.sliderThumbW / 2 + Theme.sliderGap
  readonly property real travel: Math.max(1, width - pad * 2)
  readonly property real frac: {
    var span = root.to - root.from
    if (span === 0) return 0
    return Math.max(0, Math.min(1, (root.display - root.from) / span))
  }

  // Borde izquierdo de la manija, y por tanto donde acaba la pista activa.
  readonly property real thumbX: root.pad + root.frac * root.travel - Theme.sliderThumbW / 2

  Timer {
    id: settleTimer
    interval: 400
    onTriggered: root.released = false
  }
  onValueChanged: {
    if (!root.dragging && root.released &&
        Math.abs(root.value - root.dragValue) < 0.0001) {
      root.released = false
      settleTimer.stop()
    }
  }

  // ── La pista ────────────────────────────────────────────────────────────
  Canvas {
    id: track
    anchors.fill: parent
    // `requestPaint()` explícito: un Canvas no se repinta solo.
    //
    // Y OJO con el atajo `onXChanged`: en QML solo funciona para las
    // propiedades del PROPIO objeto. `frac` y `hasStops` son del `root`, así
    // que `onFracChanged` aquí no existía y QML rechazaba el archivo entero al
    // cargar. Para reaccionar a otro objeto hace falta `Connections`.
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    Connections {
      target: root
      function onFracChanged() { track.requestPaint() }
      function onHasStopsChanged() { track.requestPaint() }
    }

    // ══════════════════════════════════════════════════════════════════════
    // Y CUANDO CAMBIA LA PALETA, que es lo que faltaba
    // ══════════════════════════════════════════════════════════════════════
    //
    // La pista y las marcas de los topes se PINTAN aquí, con `fillStyle`, así
    // que su color no es un binding: son bytes en un búfer. Sin pedir el
    // repintado al cambiar de color, el deslizador se quedaba con la paleta
    // anterior dibujada mientras la manija —esa sí un binding— ya iba con la
    // nueva. Se veía la pista de un color y la manija de otro.
    //
    // Los tres que se pintan son `Theme.accent`, `Theme.muted` y
    // `Theme.foreground` (la pista inactiva sale de `Theme.surface()`, que es el
    // `foreground` con alfa), y los tres se mueven al cambiar de paleta. Van en
    // un bloque aparte del de `root` porque un `Connections` no admite hijos: los
    // dos_targets se declaran en dos objetos, uno al lado del otro.
    Connections {
      target: Theme
      ignoreUnknownSignals: true
      function onAccentChanged() { track.requestPaint() }
      function onMutedChanged() { track.requestPaint() }
      function onForegroundChanged() { track.requestPaint() }
    }

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()

      var w = width
      var h = Theme.sliderTrackH
      var y = (height - h) / 2
      var r = h / 2                                  // extremos de semicírculo
      var ri = Theme.sliderInside                     // 2 px hacia la manija
      var active = root.thumbX - Theme.sliderGap      // acaba 6 px antes
      var rest = root.thumbX + Theme.sliderThumbW + Theme.sliderGap

      // Un camino de rectángulo con el radio distinto en cada extremo:
      // `round` hacia fuera, `inner` hacia la manija.
      function trackPath(x0, x1, outerLeft, outerRight) {
        var rl = (x0 === 0) ? r : ri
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

      // Inactiva primero, para que la activa se monte encima en el solape.
      //
      // Y las dos dentro de `pintarPista`: con la pista apagada —la barra de tono,
      // que pinta su propio arcoíris detrás— rellenar aquí lo tapaba entero. Los
      // topes de abajo se siguen pintando, que son puntos de referencia del RANGO
      // y no un relleno.
      if (root.pintarPista) {
        if (rest < w - 0.5) {
          trackPath(rest, w, false, true)
          ctx.fillStyle = Theme.surface(Theme.sHighest)
          ctx.fill()
        }
        if (active > 0.5) {
          trackPath(0, active, true, false)
          ctx.fillStyle = Theme.accent
          ctx.fill()
        }
      }

      // Marcas de los topes. Debajo de la pista activa, que es donde se leen
      // en M3, y solo en la parte inactiva: un `step` de 1 sobre 0..48 pinta 49
      // rayitas y lo que se ve es una raya gris continua.
      if (root.hasStops) {
        var d = Theme.sliderStop
        var steps = Math.round((root.to - root.from) / root.step)
        for (var i = 0; i <= steps; i++) {
          var f = i / steps
          var cx = root.pad + f * root.travel
          if (cx < rest - 1 || cx > w - 1) continue
          var on = cx <= active
          ctx.beginPath()
          ctx.arc(cx, y + h / 2, d / 2, 0, Math.PI * 2)
          ctx.fillStyle = on ? Theme.accent : Theme.muted
          ctx.fill()
        }
      }
    }
  }

  // ── La manija ───────────────────────────────────────────────────────────
  Item {
    id: thumb
    // La manija expresiva se ensancha al pulsarla: 4 → 6 px. Es un MORPH DE
    // FORMA, y para eso M3 Expressive pide un movimiento con muelle.
    //
    // Aquí no hay muelle porque en este build no hay muelle: `SpringAnimation`
    // se queda clavada en el valor de partida sin mover ni `x`, ni `width`, ni
    // `rotation`, ni `scale`, ni `opacity` —comprobado con un `ShellRoot` de
    // prueba—, así que la manija no crecía nunca al pulsarla. Lo que se ve
    // ahora es la curva estándar de M3 con su token de 200 ms, que es lo más
    // parecido a un muelle crítico que se puede pedir aquí. Está medido y
    // escrito en `Theme`, que es donde se decide.
    height: Theme.sliderThumbH
    y: (parent.height - height) / 2

    readonly property real restW: Theme.sliderThumbW
    readonly property real heldW: Theme.sliderThumbW + 2
    width: root.pressed || root.dragging ? thumb.heldW : thumb.restW
    // El `x` va sobre la media manija, no sobre `thumbX`: al ensancharse, el
    // centro es lo que tiene que seguir a la posición. Con el borde izquierdo
    // clavado, la manija se desplazaba 1 px al pulsarla.
    x: root.pad + root.frac * root.travel - width / 2

    Behavior on width {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
    }
    // La POSICIÓN, en cambio, no lleva muelle a propósito. Un muelle aquí haría
    // que la manija pase de largo el valor y vuelva, y al soltar se leería como
    // que el ajuste no se clava donde se dejó. M3 usa aquí la curva "emphasized
    // decelerate": unos 300 ms de frenada.
    Behavior on x {
      enabled: !root.dragging
      NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic }
    }

    // Halo: el eco de la elevación de 2 dp. Solo al interactuar —en reposo la
    // elevación no se ve— y es lo que le dice al dedo dónde está la manija
    // sin necesidad de un borde.
    Rectangle {
      anchors.centerIn: parent
      width: parent.width + Theme.sliderGap * 2 + 8
      height: parent.height
      radius: Theme.pill(height)
      color: Qt.alpha(Theme.accent, 0.22)
      opacity: root.dragging && root.dragMoved ? 1 : 0
      scale: root.dragging && root.dragMoved ? 1 : 0.75
      Behavior on opacity { NumberAnimation { duration: Theme.motionShort } }
      Behavior on scale {
        NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
      }
    }

    Rectangle {
      anchors.fill: parent
      radius: Theme.pill(width)
      color: Theme.accent
      // La manija se separa de la pista por aire, no por un borde, así que el
      // único relieve que tiene es el halo de detrás. Aun así, un pelo del
      // color de fondo la despega cuando la pista activa pasa por debajo.
      border.color: Qt.alpha(Theme.background, 0.35)
      border.width: 1
    }
  }

  // ── Interacción ─────────────────────────────────────────────────────────
  // El blanco es toda la altura del control (44 px), no solo la pista: 16 px de
  // pista son otros 16 px de acertar el puntero a la primera.
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: (mouse) => {
      root.pressed = true
      root.dragging = true
      root.dragMoved = false
      root.released = false
      settleTimer.stop()
      root.dragValue = root._snap(root._fromX(mouse.x))
      root.live(root.dragValue)
    }
    onPositionChanged: (mouse) => {
      if (!root.dragging) return
      var v = root._snap(root._fromX(mouse.x))
      if (v === root.dragValue) return
      root.dragMoved = true
      root.dragValue = v
      root.live(v)
    }
    onReleased: {
      root.pressed = false
      root.dragging = false
      root.dragMoved = false
      root.released = true
      settleTimer.restart()
      root.committed(root.dragValue)
    }
    onCanceled: {
      root.pressed = false
      root.dragging = false
      root.dragMoved = false
      root.released = false
      settleTimer.stop()
    }
    // El brillo de hover del móvil no aplica: aquí el puntero no tapa la pista.
    onExited: root.pressed = false
  }

  // Un clic en la pista salta a ese punto y ya está escrito: es lo que se espera
  // de un deslizador, y con `step` el salto cae en el tope más cercano.
  function _fromX(x: real): real {
    return root.from + Math.max(0, Math.min(1, (x - root.pad) / root.travel))
                  * (root.to - root.from)
  }

  function _snap(raw: real): real {
    var v = Math.max(root.from, Math.min(root.to, raw))
    if (root.step <= 0) return v
    // El step se cuenta DESDE `from`, no desde cero. En las tarjetas nuevas hay
    // rangos como el selector de fondos (480..1000, de 20 en 20): redondear
    // `v / 20` daba valores que no pertenecían a ese rango (p. ej. 700 es
    // válido, pero un cambio cercano podía saltar a 680 en vez de 700).
    var snapped = root.from + Math.round((v - root.from) / root.step) * root.step
    // Redondear a la precisión del `step` y del origen evita 0.30000000000000004
    // en los float, que al escribirlo sale como un decimal largo.
    var stepText = String(root.step)
    var fromText = String(root.from)
    var decimals = Math.max(
      stepText.indexOf(".") >= 0 ? stepText.split(".")[1].length : 0,
      fromText.indexOf(".") >= 0 ? fromText.split(".")[1].length : 0)
    snapped = Math.round(snapped * Math.pow(10, decimals)) / Math.pow(10, decimals)
    return Math.max(root.from, Math.min(root.to, snapped))
  }
}
