import QtQuick
import QtQuick.Controls
import qs.services
import qs.components.controls

// Selector de color de verdad: cuadrado de saturación/valor, barra de tono y
// campo hex. Antes había que TECLEAR "#rrggbb" en un campo, y un dígito mal
// hace que niri se trague el valor entero sin decir nada — el borde se quedaba
// del color anterior y no había forma de saber si el ajuste se había aplicado.
//
// El cuadrado está en un Canvas y no con dos gradientes superpuestos porque en
// esta build de Qt los `Shape`/`ShapePath` no trazan bien (es el mismo motivo por
// el que NotifRing y la máscara del icono de las notificaciones usan Canvas).
//
// Acepta 6 dígitos (#rrggbb) y 8 (#rrggbbaa), que es lo que escribe niri. El
// alfa se conserva si venía: al mover el tono no se pierde, porque el Canvas
// pinta en opaco y el alfa se guarda aparte para volver a aplicarlo.
Item {
  id: root

  property string value: ""            // "#rrggbb" o "#rrggbbaa"
  property bool mono: true
  signal committed(string value)

  implicitWidth: 240
  implicitHeight: 40

  // ── Estado de trabajo ───────────────────────────────────────────────────
  // Se separa del `value` de fuera: al abrir el popup se empieza desde el color
  // que hay, y mientras se mueve el cursor el valor de la fila NO se toca. Solo
  // al cerrar (o al pulsar Intro) se emite. Sin eso, cada píxel de arrastre
  // escribía en el .kdl.
  property bool editing: false
  property real h: 0                   // tono 0..360
  property real s: 1                   // saturación 0..1
  property real v: 1                   // valor 0..1
  property real a: 1                   // alfa 0..1
  property bool hasAlpha: false

  // ══════════════════════════════════════════════════════════════════════════
  // PARA QUÉ SE USA EL COLOR
  // ══════════════════════════════════════════════════════════════════════════
  //
  //   "texto"  4.5:1, el mínimo de WCAG para texto normal
  //   "borde"  3.0:1, el mínimo de Material para bordes, iconos y rellenos
  //   "fondo"  ninguno: es el color sobre el que se mide todo lo demás, así que
  //            compararlo consigo mismo daría siempre 1:1 y un veredicto de
  //            «no se lee» sobre el color que hace de fondo sería mentira
  //
  // Lo pone la fila, no se deduce aquí. Adivinarlo por el nombre del ajuste
  // («Fondo» es el único que es fondo) es la forma de que se quede sin poner
  // justo el que más lo necesita.
  property string uso: "texto"

  // La fila de la izquierda es el botón que abre el popup.
  // El disparador es el MISMO campo relleno que el `TField`, el `TNumber` y el
  // `TDropdown`: los cuatro son «el valor actual, editable o elegible» y si
  // cada uno tuviera su propia forma la columna de control parecería hecha de
  // cuatro materiales distintos. Con el popup abierto el borde pasa a 2 px del
  // acento, que es el indicador de foco de Material.
  Rectangle {
    id: trigger
    anchors.fill: parent
    radius: Theme.radiusM
    color: area.containsMouse ? Theme.surface(Theme.sBase + 0.03)
                              : Theme.surface(Theme.sBase)
    border.color: root.editing
      ? Theme.accent
      : Qt.alpha(Theme.foreground, area.containsMouse ? Theme.outline : Theme.outlineVariant)
    border.width: root.editing ? 2 : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.width { NumberAnimation { duration: Theme.motionShort } }

    // Muestra del color: dos círculos concéntricos. El de dentro es el color y
    // el de fuera el anillo de foreground (como el resto de iconos de la
    // shell), para que un color igual al fondo siga siendo visible.
    Item {
      id: chip
      anchors.left: parent.left
      anchors.leftMargin: 6
      anchors.verticalCenter: parent.verticalCenter
      width: 28
      height: 28

      // El anillo por fuera y un fondo opaco debajo del color. El anillo solo
      // no bastaba: con `#000000` sobre un fondo `#000000` el círculo entero se
      // volvía negro y se perdía el borde. Con el del fondo detrás, el color se
      // ve como una pieza dentro de un aro, que es lo que dice el nombre.
      Rectangle {
        anchors.fill: parent
        radius: Theme.pill(width)
        color: Theme.background
      }
      Rectangle {
        anchors.fill: parent
        radius: Theme.pill(width)
        color: "transparent"
        border.color: Qt.alpha(Theme.foreground, Theme.outline)
        border.width: Theme.hairline
      }
      Rectangle {
        anchors.centerIn: parent
        width: parent.width - 8
        height: parent.height - 8
        radius: Theme.pill(width)
        // qtColor y no Qt.color, por el mismo motivo que en la maqueta: los
        // colores de niri son #RRGGBBAA. Con Qt.color() el cuadrado de
        // "#ff8fa3b3" (rojo al 70%) salia gris azulado opaco.
        color: root.value !== "" ? ConfigPanel.qtColor(root.value, "#00000000")
                                 : "transparent"
      }
    }

    Text {
      anchors.left: chip.right
      anchors.leftMargin: 8
      anchors.right: chev.left
      anchors.rightMargin: 4
      anchors.verticalCenter: parent.verticalCenter
      text: root.value === "" ? "—" : root.value
      color: root.value === "" ? Qt.alpha(Theme.muted, 0.9) : Theme.foreground
      font.family: "monospace"
      font.pixelSize: Theme.tBodyM
      elide: Text.ElideRight
    }

    // Galón hacia abajo. Estaba dibujado "no glifo, ver Chevron de la shell";
    // la shell dibuja el suyo porque no trae la fuente, el panel sí.
    Item {
      id: chev
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      width: 14
      height: 14
      rotation: pop.opened ? 180 : 0
      Behavior on rotation {
        NumberAnimation { duration: Theme.durShort4; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard }
      }
      Icon {
        anchors.centerIn: parent
        kind: "caret-down"
        size: 13
        color: Qt.alpha(Theme.muted, 0.95)
      }
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggle()
    }
  }

  // ── Abrir / cerrar ──────────────────────────────────────────────────────
  function toggle(): void {
    if (root.editing) { root.close(); return }
    root._parse(root.value)
    // Colocar ANTES de abrir: al abrir, el popup ya se dibuja en su sitio, y
    // colocarlo después se ve como un salto en el primer fotograma.
    root._colocar()
    pop.open()
    root.editing = true
  }

  function close(): void {
    // Al cerrar se confirma: lo que se haya movido pasa a valer.
    if (root.editing) {
      if (hex) hex.sync(root._hex())
      root.committed(root._hex())
    }
    root.editing = false
    pop.close()
  }

  // El Canvas está DENTRO del Popup, y el contenido de un Popup no se crea
  // hasta que se abre: llamar a `sv.requestPaint()` antes de eso es llamar a un
  // undefined y revienta con "Cannot call method 'requestPaint' of undefined".
  // Como el tono puede cambiar sin que el popup esté abierto (al escribir el hex
  // con el popup cerrado no, pero al parsear el valor inicial sí), el repintado
  // pasa por aquí y se salta si aún no existe.
  // El popup mide lo que miden sus hijos, y la fila del contraste no cambia de
  // alto… pero SÍ de ancho si el veredicto aparece o desaparece, y un `Row` que
  // cambia de ancho dentro de un `Column` sin `width` se desplaza. Por eso la
  // fila lleva `width: root.contentW` fijo y no se recalcula nada.
  function _repaint(): void {
    if (sv) sv.requestPaint()
  }

  function _parse(str: string): void {
    var t = String(str || "").trim()
    root.hasAlpha = false
    root.a = 1
    if (t.indexOf("#") === 0) t = t.substring(1)
    if (t.length === 8) root.hasAlpha = true
    if (t.length !== 6 && t.length !== 8) return
    var r = parseInt(t.substring(0, 2), 16) / 255
    var g = parseInt(t.substring(2, 4), 16) / 255
    var b = parseInt(t.substring(4, 6), 16) / 255
    if (t.length === 8) root.a = parseInt(t.substring(6, 8), 16) / 255

    var mx = Math.max(r, g, b)
    var mn = Math.min(r, g, b)
    var d = mx - mn
    root.v = mx
    root.s = mx === 0 ? 0 : d / mx

    // Tono con la fórmula que usa la diferencia máx-mín, y NO con la que
    // divide por (v - s). Con la segunda, un color PURO (rojo #ff0000:
    // v = 1 y s = 1) dividía por cero y el tono salía NaN, que se llevaba por
    // delante el hex entero y pintaba "#ff00NaN" en el campo. Aquí el único
    // caso degenerado es el gris (d = 0), que se trata aparte.
    if (d === 0) {
      root.h = 0
    } else if (mx === r) {
      root.h = 60 * (((g - b) / d) % 6)
    } else if (mx === g) {
      root.h = 60 * ((b - r) / d + 2)
    } else {
      root.h = 60 * ((r - g) / d + 4)
    }
    if (root.h < 0) root.h += 360
    if (root.h >= 360) root.h -= 360

    root._repaint()
  }

  // ══════════════════════════════════════════════════════════════════════════
  // DÓNDE SE ABRE
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Se mide contra la VENTANA y no contra el padre: el padre es la fila de 80 px,
  // así que medir contra él daría siempre «no cabe». Y se decide al ABRIR, no con
  // un binding, por lo mismo que en el `TDropdown`: `mapToItem` es una llamada y no
  // una dependencia, así que un binding se quedaría con la posición del primer
  // render, que es cuando la lista todavía no se ha desplazado.
  //
  // Abajo si cabe, arriba si no, y si no cabe en ninguno de los dos se recorta al
  // lado con más sitio. Ese tercer caso es el de una ventana baja con la fila
  // en medio: sin él, el popup se salía por un borde o por el otro.
  function _colocar(): void {
    var ventana = root.Window.window
    var alto = pop.implicitHeight > 0 ? pop.implicitHeight : 300
    if (!ventana || !ventana.contentItem) {
      pop.y = root.height + 6
      return
    }
    var y0 = root.mapToItem(ventana.contentItem, 0, 0).y
    var huecoAbajo = ventana.height - 8 - (y0 + root.height + 6)
    var huecoArriba = y0 - 8

    if (alto <= huecoAbajo) { pop.y = root.height + 6; return }
    if (alto <= huecoArriba) { pop.y = -alto - 6; return }
    if (huecoArriba >= huecoAbajo) {
      pop.y = -Math.max(huecoArriba, 120) - 6
    } else {
      pop.y = root.height + 6
    }
  }

  // ── El contraste ──────────────────────────────────────────────────────────
  //
  // Luminancia relativa de WCAG, con los coeficientes de la norma (0.2126, 0.7152,
  // 0.0722) y no los de HSL. La razón: HSL no es perceptual y da errores grandes
  // en colores oscuros, que es justo donde está todo el trabajo —un acento o un
  // texto sobre negro—. Con la fórmula buena, dos colores que se ven igual de
  // claros dan el mismo número, que es lo que hace que el número sirva.
  //
  // El alfa se COMPONE contra el fondo antes de medir. Sin esto, un borde al 50 %
  // se midió como si fuera opaco y salía mejor de lo que se ve: el contraste de
  // un color transparente depende del fondo, y el fondo aquí es el del panel.
  function _lin(c: real): real {
    return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)
  }

  function _canales(t: string): var {
    var s = String(t).replace("#", "")
    if (s.length < 6) return null
    return [parseInt(s.substring(0, 2), 16) / 255,
            parseInt(s.substring(2, 4), 16) / 255,
            parseInt(s.substring(4, 6), 16) / 255,
            s.length >= 8 ? parseInt(s.substring(6, 8), 16) / 255 : 1]
  }

  // El color tal y como se ve: el que se ha compuesto con el fondo del panel.
  readonly property color colorShown: {
    if (root.editing) return ConfigPanel.qtColor(root._hex(), "#00000000")
    return ConfigPanel.qtColor(root.value, "#00000000")
  }

  readonly property real contraste: {
    var c = root._canales(root.editing ? root._hex() : root.value)
    if (c === null) return 0
    var fondo = Theme.background
    // Composición del alfa sobre el fondo, canal a canal.
    var fr = _lin((fondo.r * 255) / 255)
    var fg = _lin((fondo.g * 255) / 255)
    var fb = _lin((fondo.b * 255) / 255)
    var r = _lin(c[0] * c[3] + (1 - c[3]) * (fondo.r))
    var g = _lin(c[1] * c[3] + (1 - c[3]) * (fondo.g))
    var b = _lin(c[2] * c[3] + (1 - c[3]) * (fondo.b))
    var l1 = 0.2126 * r + 0.7152 * g + 0.0722 * b
    var l0 = 0.2126 * fr + 0.7152 * fg + 0.0722 * fb
    var hi = Math.max(l1, l0)
    var lo = Math.min(l1, l0)
    return (hi + 0.05) / (lo + 0.05)
  }

  // El mínimo que le toca, y si hay veredicto. El fondo no tiene: se mediría
  // contra sí mismo.
  readonly property real umbralMinimo: root.uso === "borde" ? 3.0 : 4.5
  readonly property bool conVeredicto: root.uso !== "fondo"

  readonly property string veredicto: {
    if (!root.conVeredicto) return ""
    if (root.contraste >= root.umbralMinimo) return Lang.tr("color.reads")
    // Entre la mitad del mínimo y el mínimo no es un «no» rotundo: se ve, pero
    // justísimo. Separar los tres casos es lo que hace útil el número, porque un
    // 3.2:1 en un borde está bien y en un texto no.
    if (root.contraste >= root.umbralMinimo * 0.75) return Lang.tr("color.tight")
    return Lang.tr("color.noRead")
  }

  function _hex(): string {
    function part(x: real): string {
      var n = Math.max(0, Math.min(255, Math.round(x * 255)))
      return (n < 16 ? "0" : "") + n.toString(16)
    }
    // HSV → RGB
    var c = root.v * root.s
    var hp = (root.h % 360) / 60
    var xx = c * (1 - Math.abs((hp % 2) - 1))
    var r1 = 0, g1 = 0, b1 = 0
    if (hp < 1)      { r1 = c; g1 = xx; b1 = 0 }
    else if (hp < 2) { r1 = xx; g1 = c;  b1 = 0 }
    else if (hp < 3) { r1 = 0; g1 = c;  b1 = xx }
    else if (hp < 4) { r1 = 0; g1 = xx; b1 = c }
    else if (hp < 5) { r1 = xx; g1 = 0;  b1 = c }
    else             { r1 = c; g1 = 0;  b1 = xx }
    var m = root.v - c
    var out = "#" + part(r1 + m) + part(g1 + m) + part(b1 + m)
    // El alfa solo se escribe si venía en el original: si el usuario nunca ha
    // puesto alfa, no se lo metemos de surprise.
    if (root.hasAlpha) out += part(root.a)
    return out
  }

  // ── Popup ───────────────────────────────────────────────────────────────
  // El ancho del contenido del popup, y el del popup: el segundo son 16 de
  // padding a cada lado del primero. Todas las filas de abajo se miden contra
  // `contentW` en vez de escribir 240 a mano, que es como se colaron los
  // desbordes: dos filas sumaban más de lo que ocupaban.
  readonly property int contentW: 240
  readonly property int popW: contentW + 32

  Popup {
    id: pop
    parent: root
    // Ni `x` ni `y` tienen binding: los pone `root._colocar()` al abrir, igual que
    // en el `TDropdown`. Aquí el problema era peor, porque el popup es mucho más
    // alto —el cuadrado, la barra de tono, el hex y el alfa— y `y` estaba escrito
    // a pelo en `root.height + 6`: siempre hacia abajo. Con la fila de color
    // cerca del final de la lista, el popup se salía por debajo de la ventana y
    // se veían cortados el hex y los botones, que son justo los dos que hacen
    // falta para aceptar el color.
    // Alineado con el BORDE DERECHO del campo, no con su izquierda. El popup es
    // 32 px más ancho que el campo, así que pegado a la izquierda se salía por
    // la derecha: 12 px fuera de la tarjeta a cualquier ancho. Pegado a la
    // derecha se sale 32 por la izquierda, que es territorio de la propia tarjeta
    // y siempre está libre (el campo está pegado a su derecha).
    x: root.width - root.popW
    width: root.popW
    padding: 16
    closePolicy: Popup.NoAutoClose     // el cierre lo manda root.close()

    // Mismo fondo de menú que el `TDropdown`: `surfaceContainer` opaco, radio
    // `radiusXxl` (es un diálogo grande, no un menú) y borde de `outline`. Es la
    // única pieza que flota por encima de una tarjeta, así que es la única que
    // necesita un contorno de verdad y no el pelo habitual.
    background: Rectangle {
      radius: Theme.radiusXxl
      color: Theme.background
      border.color: Theme.outlineColor(Theme.outline)
      border.width: Theme.hairline
      layer.enabled: true
    }

    contentItem: Column {
      spacing: 12

      // ── Cuadrado saturación × valor ──
      Item {
        id: square
        width: root.contentW
        height: 140

        Canvas {
          id: sv
          anchors.fill: parent
          antialiasing: true
          onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            // horizontal: blanco → tono puro
            var g1 = ctx.createLinearGradient(0, 0, width, 0)
            g1.addColorStop(0, "#ffffff")
            g1.addColorStop(1, Qt.hsla(root.h / 360, 1, 0.5, 1))
            ctx.fillStyle = g1
            ctx.fillRect(0, 0, width, height)
            // vertical: transparente → negro
            var g2 = ctx.createLinearGradient(0, 0, 0, height)
            g2.addColorStop(0, "rgba(0,0,0,0)")
            g2.addColorStop(1, "rgba(0,0,0,1)")
            ctx.fillStyle = g2
            ctx.fillRect(0, 0, width, height)
          }
        }

        // Un Canvas solo repinta cuando se le pide, y su `onPaint` lee
        // `root.h`. Va en `Connections` porque `h` es del componente padre: un
        // `onHChanged` dentro del propio Canvas no existe (ahí no hay tal
        // propiedad) y escribirlo ahí no compila.
        Connections {
          target: root
          function onHChanged() { root._repaint() }
        }

        // ── Cursor del punto elegido ────────────────────────────────────────
        //
        // Dos aros concéntricos, y los dos por lo mismo: un aro de un solo color
        // desaparece cuando el cuadrado tiene ese color. Con el tono puro —que es
        // lo que había— en la esquina superior derecha el cuadrado ES el tono
        // puro, así que el aro se fundía con él y no se veía dónde estabas. Con
        // uno claro por fuera y uno oscuro por dentro siempre se ve la frontera,
        // porque al menos uno de los dos contrasta contra lo que haya debajo.
        Rectangle {
          width: 16
          height: 16
          radius: 8
          color: "transparent"
          border.color: "#ffffff"
          border.width: 3
          // El CENTRO del cursor va sobre el punto elegido, no el borde. Con el
          // borde (`s * (ancho - 16)`) el recorrido del cursor es 16 px más corto
          // que el del clic, así que el centro se quedaba siempre 8 px dentro del
          // punto y las esquinas no se podían alcanzar: se podía elegir el blanco
          // y el negro puros, pero el círculo no llegaba a la esquina, que es
          // exactamente lo que hace dudar de si el clic ha entrado.
          x: root.s * square.width - width / 2
          y: (1 - root.v) * square.height - height / 2
        }

        Rectangle {
          width: 10
          height: 10
          radius: 5
          color: "transparent"
          // Negro con algo de transparencia y no negro puro: sobre el fondo negro
          // del popup, un aro negro se leería como un agujero.
          border.color: Qt.rgba(0, 0, 0, 0.55)
          border.width: 2
          x: root.s * square.width - width / 2
          y: (1 - root.v) * square.height - height / 2
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.CrossCursor
          onPressed: (m) => root._pickSV(m.x, m.y)
          onPositionChanged: (m) => { if (pressed) root._pickSV(m.x, m.y) }
        }
      }

      // ── Tono ──
      //
      // `pintarPista: false` es lo importante de este bloque. El arcoíris de abajo
      // es una escala, no un valor, así que la pista del deslizador —que pinta la
      // parte de la manija hacia la izquierda en el color del acento del panel— no
      // tenía que estar: tapaba el espectro entero y lo que se veía era un bloque
      // de color con un trocito de arcoíris al final, que es justo lo contrario de
      // para qué sirve una barra de tono.
      TSlider {
        id: hueBar
        width: root.contentW
        from: 0
        to: 360
        step: 1
        value: root.h
        pintarPista: false
        onCommitted: (v) => { root.h = v; root._repaint() }
        onLive: (v) => { root.h = v; root._repaint() }

        // El track de la barra de tono va teñido con el ARCOÍRIS, no gris: es la
        // única forma de saber qué tono hay sin mirar el número.
        Canvas {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          height: 6
          z: -1
          antialiasing: true
          onPaint: {
            var ctx = getContext("2d")
            var g = ctx.createLinearGradient(0, 0, width, 0)
            for (var i = 0; i <= 6; i++) {
              g.addColorStop(i / 6, Qt.hsva(i / 6, 1, 1, 1))
            }
            ctx.fillStyle = g
            ctx.fillRect(0, 0, width, height)
          }
        }
      }

      // ── Vista previa + hex editable ──
      Row {
        width: root.contentW
        spacing: 8

        Rectangle {
          id: prev
          width: 36
          height: 36
          radius: Theme.pill(width)
          // El fondo del panel detrás, para que un color igual al fondo siga
          // siendo un círculo con aro y no un agujero del mismo negro.
          color: Theme.background
          border.color: Theme.outlineColor(Theme.outline)
          border.width: Theme.hairline

          Rectangle {
            anchors.centerIn: parent
            width: parent.width - 8
            height: parent.height - 8
            radius: Theme.pill(width)
            // `qtColor` y NO el hex crudo, que es lo que había aquí. Es la misma
            // trampa que avisa el comentario del chip del disparador, veinte
            // líneas más arriba, y que ya se había pagado una vez en la maqueta:
            // Qt lee "#rrggbbaa" como "#aarrggbb", porque su formato nativo lleva el
            // alfa DELANTE. Así que `#ff8fa3b3` —rojo al 70 %— se pintaba como
            // `#8fa3b3` opaco, un gris azulado que no es el color de nadie.
            //
            // Medido en pantalla: el chip daba srgb(143,163,179) cuando el color
            // compuesto sobre el fondo del panel es #b66775. Y esto no era un
            // detalle de un color suelto: LOS SEIS colores de niri son
            // `#rrggbbaa`, así que el círculo de la vista previa teachaba
            // cualquier otro color en las seis filas, que son todas las de
            // «Bordes de ventana».
            color: ConfigPanel.qtColor(root._hex(), "#00000000")
          }
        }

        // Campo hexEditable. NO es el TField de las filas a propósito: aquí el
        // texto se escribe a cada tecla y el binding `text: root._hex()` de un
        // TField se pelearía con lo que teclea el usuario (QML rompe el binding
        // en cuanto el TextInput escribe, y el campo se quedaría con medio
        // color viejo pegado). Un TextInput a pelo, cuyo texto se rellena al
        // abrir y al confirmar, no tiene ese problema.
        Rectangle {
          // Lo que queda tras la muestra y el aire, y no un 200 escrito a mano:
          // 36 + 8 + 200 son 244 en una fila de 240, y el campo se salía 4 px
          // por la derecha. Ahora, si la fila cambia de ancho, el campo la sigue.
          width: Math.max(0, root.contentW - prev.width - parent.spacing)
          height: 36
          radius: Theme.radiusM
          color: hex.activeFocus ? Theme.surface(Theme.sHigh) : Theme.surface(Theme.sBase)
          border.color: hex.activeFocus
            ? Theme.accent
            : Qt.alpha(Theme.foreground, Theme.outlineVariant)
          border.width: hex.activeFocus ? 2 : Theme.hairline
          Behavior on color { ColorAnimation { duration: Theme.motionShort } }
          Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }

          TextInput {
            id: hex
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            verticalAlignment: Text.AlignVCenter
            clip: true
            color: Theme.foreground
            selectionColor: Qt.alpha(Theme.accent, 0.4)
            selectedTextColor: Theme.foreground
            font.family: "monospace"
            font.pixelSize: 12
            selectByMouse: true

            // Al abrir el popup el campo se rellena con el color actual; al
            // aceptar, con el nuevo. Entre medias manda lo que se teclee.
            function sync(t: string): void {
              var was = text
              text = t
              if (was !== t) cursorPosition = t.length
            }
            Component.onCompleted: sync(root._hex())
            onAccepted: root._applyHex(text)
            onEditingFinished: root._applyHex(text)
          }
        }

        // Sin MouseArea alrededor a propósito: un `anchors.fill` declarado
        // después del TextInput se pinta encima, se traga los clics y ya no
        // deja colocar el cursor donde se quiere. El TextInput coge el foco
        // solo al hacer clic, así que no hace falta nada encima.
      }

      // ── El contraste ────────────────────────────────────────────────────
      //
      // Es lo que le faltaba y lo que más se echa de menos: el selector Deja
      // elegir cualquier color de los dieciséis millones y no dice NADA de si
      // ese color se va a leer. Se llega a poner un texto a 2:1 sobre el fondo y
      // se entero de que no se lee cuando ya está puesto, y para entonces el
      // valor está en el `.kdl` o en el `settings.json`.
      //
      // Tres cosas y ninguna más: una muestra con el color de TEXTO sobre el
      // fondo real —que se entiende sin saber qué es un ratio—, el número, y el
      // veredicto. El número va en monoespaciada porque cambia de ancho al
      // cambiar el último dígito y en una fuente proporcional el resto de la
      // fila baila.
      Item {
        id: contrasteFila
        width: root.contentW
        height: 34

        // La muestra. El anillo por fuera y el fondo del panel detrás, como el
        // chip del disparador: un color igual al fondo se vería como un rectángulo
        // vacío y no se sabría si no pinta o si está mal.
        Rectangle {
          id: muestraFondo
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          width: 34
          height: 34
          radius: Theme.radiusM
          color: Theme.background
          border.color: Qt.alpha(Theme.foreground, Theme.outline)
          border.width: Theme.hairline

          Text {
            anchors.centerIn: parent
            text: "Aa"
            color: root.colorShown
            font.pixelSize: 15
            font.weight: Font.DemiBold
          }
        }

        Text {
          id: ratioTxt
          anchors.left: muestraFondo.right
          anchors.leftMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          text: root.contraste > 0 ? root.contraste.toFixed(1) + ":1" : "—"
          color: Theme.foreground
          font.family: "monospace"
          font.pixelSize: Theme.tBodyM
        }

        Text {
          anchors.left: ratioTxt.right
          anchors.leftMargin: 10
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.conVeredicto
          // El veredicto en el acento cuando pasa y en `danger` cuando no. El
          // `danger` es un literal del tema, no un color calculated: es una
          // alarma, y las alarmas no se tiñen con el fondo.
          text: root.veredicto
          color: root.contraste >= root.umbralMinimo ? Theme.accent : Theme.danger
          font.pixelSize: Theme.tLabelM
          elide: Text.ElideRight
        }
      }

      // ── Alfa, solo si el color original lo traía ──
      Row {
        width: root.contentW
        spacing: 8
        visible: root.hasAlpha

        Text {
          id: alfaLabel
          width: 34
          text: Lang.tr("color.alpha")
          color: Qt.alpha(Theme.muted, 0.9)
          font.pixelSize: 11
          anchors.verticalCenter: parent.verticalCenter
        }

        TSlider {
          width: Math.max(0, root.contentW - alfaLabel.width - parent.spacing)
          from: 0
          to: 100
          step: 1
          value: Math.round(root.a * 100)
          onCommitted: (v) => root.a = v / 100
          onLive: (v) => root.a = v / 100
        }
      }

      // ── Botones ──
      //
      // Sin la línea de hex que había aquí abajo. Repetía el valor que ya está
      // en el campo de arriba —que además es editable— y con los dos botones al
      // lado solo le quedaban 52 px: se veía «#0000…», que no dice nada. Con
      // los botones solos, la fila es la de un diálogo de Material: los dos a
      // la derecha, el de confirmar en acento.
      //
      // La fila NO lleva `width`: un `Row` sin ancho mide lo que ocupan sus
      // hijos, y anclado a la derecha acaba donde toca. Con un 240 escrito a
      // mano, los hijos se colocaban desde la izquierda y «Aceptar» se salía.
      Row {
        id: acciones
        spacing: 8
        anchors.right: parent.right

        TextButton {
          id: cancelar
          text: Lang.tr("color.cancel")
          color: Qt.alpha(Theme.muted, 0.95)
          onClicked: {
            root._parse(root.value)
            if (hex) hex.sync(root.value)
            root.editing = false
            pop.close()
          }
        }

        TextButton {
          id: aceptar
          text: Lang.tr("color.accept")
          color: Theme.accent
          onClicked: root.close()
        }
      }
    }
  }

  function _pickSV(mx: real, my: real): void {
    root.s = Math.max(0, Math.min(1, mx / square.width))
    root.v = Math.max(0, Math.min(1, 1 - my / square.height))
  }

  // Hex tecleado a mano. Acepta con o sin "#", y 6 u 8 dígitos. Si no es un
  // color válido NO se emite nada: se vuelve al color que había y el campo se
  // reescribe con él, que es la diferencia entre "tu color no existe" y "tu
  // ajuste se quedó en negro sin que se entere nadie".
  function _applyHex(raw: string): void {
    var c = String(raw || "").trim()
    if (!/^#?[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(c)) {
      root._parse(root.value)
      root._repaint()
      if (hex) hex.sync(root._hex())
      return
    }
    if (c.indexOf("#") !== 0) c = "#" + c
    root._parse(c)
    root._repaint()
    root.hasAlpha = c.length === 9
    root.committed(c)
  }

  // Escape cancela (como en el panel), Intro confirma.
  Keys.onEscapePressed: {
    if (root.editing) { root._parse(root.value); root.editing = false; pop.close() }
  }
  Keys.onReturnPressed: if (root.editing) root.close()
}
