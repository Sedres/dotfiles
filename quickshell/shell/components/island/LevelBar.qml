import QtQuick
import qs.services

// Barra de nivel de Material 3 Expressive, COMPARTIDA por todo el sistema: el
// OSD del pill (volumen/brillo), los sliders del panel de ajustes rápido
// (brillo, volumen, luz nocturna) y las barras de progreso de medios y del
// temporizador. Que sea UNA es lo que hace que el mismo gesto se vea igual en
// todas partes.
//
// ── La figura ───────────────────────────────────────────────────────────────
// Las medidas salen de `Theme` y son las de la ficha oficial del componente
// (pista de 16 con los extremos de semicírculo, manija de 4×44, 6 px de hueco,
// 2 px de radio en las esquinas que miran a la manija). Antes esta barra era
// otra cosa: pista de 6 y manija de 8×22, que es un trazo con un botón, no el
// deslizador de Material. La diferencia se nota en que la manija no TOCCA la
// pista: vuela con 6 px de aire a los lados, y por eso es una barra vertical de
// 4 px.
//
// ── Una figura, las alturas que haga falta ─────────────────────────────────
// No hay dos versiones de esta barra ni una medida fija: hay una, y se estira
// al hueco que le dan. La figura —extremos de semicírculo, esquinas interiores
// de 2, hueco de 6, manija fina de 4 px, halo— es idéntica en todos los sitios,
// y lo único que cambia es cuánto asoma la manija. Por eso ningún sitio escribe
// un alto: lo da el contenedor, y aquí solo se recorta al 44 de la ficha.
//
// ── La API no ha cambiado ───────────────────────────────────────────────────
// Los seis sitios que la usan (`LevelSlider`, `QuickSettingsPanel`, `Island`,
// `MediaPanel`, `ChronoOptions`) siguen hablando el mismo idioma: `value` de 0
// a 100, `changed(int)` en vivo, `interactive` para volverla barra de lectura y
// `snap` para que salte sin animar. `trackColor` y `handleColor` siguen ahí, y
// ahora la manija sale de `barColor` por defecto en vez de del foreground, que
// es lo que hace que en el OSD de un aviso en rojo la manija no se quede azul.
Item {
  id: root

  // ── API ───────────────────────────────────────────────────────────────────
  property int value: 0                        // 0..100 (lo liga el dueño)
  property color barColor: Settings.accent
  property color trackColor: Qt.alpha(Settings.foreground, 0.16)
  // El mismo color que el relleno, y no el foreground: en el panel la manija y
  // la pista activa son del mismo tono, y aquí también. Nadie fijaba esta
  // propiedad, así que el cambio no toca a ningún sitio.
  property color handleColor: barColor
  property bool interactive: true
  property bool snap: false

  signal changed(int amount)

  implicitWidth: 120
  implicitHeight: Theme.sliderThumbH

  // ── Estado de interacción ──────────────────────────────────────────────────
  property bool pressed: false
  property bool dragging: false
  property bool dragMoved: false    // hubo movimiento real (clic ≠ arrastre)
  property bool released: false     // esperando confirmación del servicio
  property int dragValue: 0

  // Ancla del press en coordenadas de ESCENA (ventana). El valor del arrastre
  // se mide contra la posición REAL del puntero, no contra la coordenada
  // local: si el layout se mueve debajo del dedo (una card que se
  // redimensiona, la hoja que scrollea), la coordenada local cambiaría y el
  // slider saltaría de valor; anclado a escena, el gesto sigue al dedo.
  property real _pressSceneX: 0
  property real _pressLocalX: 0

  readonly property int display: (root.dragging || root.released) ? root.dragValue
                                                                  : root.value
  readonly property real frac: Math.max(0, Math.min(1, root.display / 100))

  // ── Geometría ─────────────────────────────────────────────────────────────
  // El margen que la manija no puede usar: media manija más el hueco. La manija
  // viaja entre `pad` y `width - pad`, que es lo que hace que en los extremos
  // sobren 6 px de pista y no se salga nunca.
  readonly property real pad: Theme.sliderThumbW / 2 + Theme.sliderGap
  readonly property real travel: Math.max(1, width - pad * 2)
  // ── Cómo se adapta al espacio que le den ──────────────────────────────────
  //
  // Este componente NO lleva un alto propio: usa el que le da el sitio, y de
  // ahí sale la medida de la manija. La regla es una sola, y es la de la ficha
  // con un tope: la manija mide lo que hay, hasta 44.
  //
  // Lo que NO se adapta es la pista: 16, siempre. Es lo que hace reconocible la
  // figura —media luna, esquinas de 2 hacia la manija, manija de 4 px
  // flotando con 6 de hueco— y por eso todos los sitios parecen la MISMA barra
  // aunque les dé sitio de sobra o de sobra poco. Lo único que cambia de uno a
  // otro es cuánto asoma la manija: 14 px por lado en el panel, en los ajustes
  // rápidos y en el panel de medios, 6 en el aviso, 2 en el temporizador.
  //
  // Por eso ningún sitio escribe un alto: lo escribe el contenedor, y aquí solo
  // se recorta al tope de la ficha. Los números que había escritos a mano
  // (44, 28, 20) eran el mismo sitio dicho tres veces, y además convertían cada
  // ajuste de tamaño del escritorio en un cambio de código.
  readonly property real thumbH: Math.min(Theme.sliderThumbH, height)
  readonly property real thumbX: root.pad + root.frac * root.travel
                                 - Theme.sliderThumbW / 2

  // Al soltar, la manija se queda en el último valor pedido hasta que el
  // servicio confirma: así no rebota ni se anima sobre el recorte del hardware.
  Timer {
    id: settleTimer
    interval: 400
    onTriggered: root.released = false
  }
  onValueChanged: {
    if (!root.dragging && root.released && root.value === root.dragValue) {
      root.released = false
      settleTimer.stop()
    }
  }

  // ── La pista ──────────────────────────────────────────────────────────────
  // Se dibuja con un `Canvas` y no con dos `Rectangle` porque el radio de 2 px
  // va SOLO en las esquinas que miran a la manija, y `Rectangle` tiene un único
  // `radius`: los cuatro. Con dos rectángulos redondos encajados habría que
  // tapar el solape con parches opacos, que sobre una superficie translúcida
  // dejan un rectángulo visible. El Canvas pinta el contorno entero de una vez.
  Canvas {
    id: track
    anchors.fill: parent
    // `requestPaint()` explícito: un Canvas no se repinta solo. Y OJO con el
    // atajo `onXChanged`: en QML solo existe para las propiedades del PROPIO
    // objeto, y `frac` es del `root`, así que para escucharla hace falta
    // `Connections`.
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Connections {
      target: root
      function onFracChanged() { track.requestPaint() }
      // ══════════════════════════════════════════════════════════════════════
      // Y CUANDO CAMBIA EL COLOR, que es lo que faltaba
      // ══════════════════════════════════════════════════════════════════════
      //
      // El relleno y la pista se PINTAN aquí, dentro del `onPaint`, así que el
      // color no es un binding: son unos bytes en un búfer. Sin un repintado al
      // cambiar de color, la barra se queda con el acento que tenía antes
      // dibujado, mientras la manija —esa sí un `Rectangle` de verdad— sí
      // cambiaba. Se veía la barra en un tono y la manija en otro, y no había
      // forma de saber por qué: el valor era el correcto y el color, el viejo.
      //
      // Salía al cambiar de paleta, o sea al coger los colores del fondo. Ahora
      // las dos piezas van siempre del mismo color porque el repintado lo manda
      // el mismo cambio de color que las pinta.
      function onBarColorChanged() { track.requestPaint() }
      function onTrackColorChanged() { track.requestPaint() }
    }

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()

      var w = width
      var h = Theme.sliderTrackH
      var y = (height - h) / 2
      var r = h / 2                                  // extremos de semicírculo
      var ri = Theme.sliderInside                    // 2 px hacia la manija
      // La pista activa acaba 6 px ANTES de la manija, y la inactiva empieza 6
      // px después: el aire de la ficha, y no un detalle de programación.
      var active = root.thumbX - Theme.sliderGap
      var rest = root.thumbX + Theme.sliderThumbW + Theme.sliderGap

      // Un camino de rectángulo con el radio distinto en cada extremo:
      // `round` hacia fuera, `inner` hacia la manija.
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

      // Inactiva primero, para que la activa se monte encima en el solape.
      if (rest < w - 0.5) {
        trackPath(rest, w)
        ctx.fillStyle = root.trackColor
        ctx.fill()
      }
      if (active > 0.5) {
        trackPath(0, active)
        ctx.fillStyle = root.barColor
        ctx.fill()
      }
    }
  }

  // ── La manija ─────────────────────────────────────────────────────────────
  Item {
    id: thumb
    // La manija expresiva se ensancha al pulsarla: 4 → 6 px. Es un MORPH DE
    // FORMA, y para eso M3 Expressive pide un movimiento con muelle. Aquí no hay
    // muelle porque en esta máquina `SpringAnimation` no anima nada, así que va
    // con la curva estándar de la especificación y su token de 200 ms.
    height: root.thumbH
    y: (parent.height - height) / 2

    readonly property real restW: Theme.sliderThumbW
    readonly property real heldW: Theme.sliderThumbW + 2
    width: root.pressed || root.dragging ? thumb.heldW : thumb.restW
    // El `x` va sobre la media manija, no sobre `thumbX`: al ensancharse, el
    // centro es lo que tiene que seguir a la posición. Con el borde izquierdo
    // clavado, la manija se desplazaba 1 px al pulsarla.
    x: root.pad + root.frac * root.travel - width / 2

    Behavior on width {
      NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard }
    }
    // La POSICIÓN no lleva muelle a propósito: un muelle aquí haría que la
    // manija pase de largo el nivel y vuelva, y al soltar se leería como que el
    // volumen no se clava donde se dejó. Con `snap` tampoco: al alternar entre
    // audio y brillo el nivel tiene que saltar a su sitio, no viajar.
    //
    // Y la duración es CORTA a propósito. La de un cambio de estado normal
    // (durMedium1, 250 ms) era aquí más larga que el intervalo entre pasos de
    // volumen: con la tecla de volumen mantenida llega un paso cada 40 ms, así
    // que la manija reiniciaba su viaje una y otra vez y se quedaba unos seis
    // pasos por detrás del nivel real — el aviso se veía "ir a destajo". A 90 ms
    // la animación termina antes de que llegue el siguiente paso, así que la
    // barra va pegada al valor sin dar saltos.
    Behavior on x {
      enabled: !root.snap && !root.dragging
      NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
    }

    // Halo: el eco de la elevación. Solo al interactuar —en reposo la elevación
    // no se ve— y es lo que le dice al dedo dónde está la manija sin necesitar
    // un borde. La barra del OSD es de lectura y no lo lleva.
    Rectangle {
      anchors.centerIn: parent
      width: parent.width + Theme.sliderGap * 2 + 8
      height: parent.height
      radius: Theme.pill(height)
      color: Qt.alpha(root.barColor, 0.22)
      opacity: root.dragging && root.dragMoved ? 1 : 0
      scale: root.dragging && root.dragMoved ? 1 : 0.75
      visible: root.interactive
      Behavior on opacity { NumberAnimation { duration: Theme.durShort2 } }
      Behavior on scale {
        NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline
                          easing.bezierCurve: Theme.curveStandard }
      }
    }

    Rectangle {
      anchors.fill: parent
      radius: Theme.pill(width)
      color: root.handleColor
      // La manija se separa de la pista por aire, no por un borde, así que el
      // único relieve que tiene es el halo de detrás. Aun así, un pelo del color
      // de fondo la despega cuando la pista activa pasa por debajo.
      border.color: Theme.silhouette(Settings.background, 0.35)
      border.width: 1
    }
  }

  // ── Interacción: clic salta al punto, arrastre mueve ──────────────────────
  // Sin `hoverEnabled`: aquí no hay realce de hover por diseño —a diferencia de
  // BatteryArc, MediaArc o RoundToggle, que sí lo tienen—, y pedirlo solo
  // añade coste de seguimiento del ratón.
  MouseArea {
    id: dragArea
    anchors.fill: parent
    cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    enabled: root.interactive
    onPressed: mouse => {
      root.pressed = true
      root.dragging = true
      root.dragMoved = false
      root.released = false
      settleTimer.stop()
      root._pressSceneX = dragArea.mapToItem(null, mouse.x, mouse.y).x
      root._pressLocalX = mouse.x
      root.dragValue = root.valueFromX(mouse.x)
      root.changed(root.dragValue)
    }
    onPositionChanged: mouse => {
      if (!root.dragging) return
      // Equivalente local del puntero MEDIDO CONTRA EL ANCLA del press: si la
      // barra se movió debajo del dedo, `mouse.x` solo reflejaría el cambio de
      // layout; la diferencia contra la escena del press aísla el movimiento
      // real del dedo.
      var sceneX = dragArea.mapToItem(null, mouse.x, mouse.y).x
      var v = root.valueFromX(root._pressLocalX + (sceneX - root._pressSceneX))
      if (v === root.dragValue) return
      root.dragMoved = true
      root.dragValue = v
      root.changed(v)
    }
    onReleased: {
      root.pressed = false
      root.dragging = false
      root.dragMoved = false
      root.released = true
      settleTimer.restart()
    }
    onCanceled: {
      root.pressed = false
      root.dragging = false
      root.dragMoved = false
      root.released = false
      settleTimer.stop()
    }
  }

  function valueFromX(x: real): int {
    if (root.travel <= 0) return 0
    var t = Math.max(0, Math.min(1, (x - root.pad) / root.travel))
    return Math.max(0, Math.min(100, Math.round(t * 100)))
  }
}
