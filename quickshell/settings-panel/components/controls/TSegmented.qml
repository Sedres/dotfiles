import QtQuick
import qs.services
import qs.components

// Botón segmentado de Material 3: para elegir UNA de pocas opciones, todas
// visibles a la vez.
//
// ── Por qué esto y no un desplegable ────────────────────────────────────────
// Antes cada `enum` era un desplegable: se abría una lista y había que leerla
// para saber qué opciones había. Con dos o tres opciones —y la mayoría de los
// `enum` del panel son de dos o tres: `adaptive`/`flat`, `always`/`never`,
// `on-overflow`— la lista es más larga que las opciones.
//
// M3 reserve el segmentado justo para eso, y el detalle que lo hace reconocible
// es que el indicador de la opción activa NO aparece y desaparece en su sitio:
// se DESPLAZA de un segmento al otro. Un `x` con muelle es lo que separa esto
// de una fila de botones normales, y es el movimiento con el que M3 Expressive
// marca que la elección es única.
//
// A partir de CUATRO opciones ya no: un segmentado con cinco trozos en una
// columna de 360 px deja cada trozo en 60 y el texto dentro no cabe. Para ese
// caso sigue el `TDropdown`, que es lo que se usa con `options.length > 3`.
//
// ══════════════════════════════════════════════════════════════════════════
// CÓMO SE DICE QUE UNA OPCIÓN ESTÁ ELEGIDA
// ══════════════════════════════════════════════════════════════════════════
//
// Antes solo lo decía el COLOR del texto, y con eso no se veía. La razón es
// que el color es el canal que peor aguanta: dosurfaces casi iguales con un
// texto encima se leen como la misma cosa hasta que te fijas, y el ojo va al
// gesto, no a lacomparación de tonos. Encima el movimiento de la píldora
// —un muelle de masa 0,55— se resolvía en unos 150 ms, y a esa velocidad el
// desplazamiento entero pasaba por el lado del campo visual sin que llegara a
// registrarse como movimiento.
//
// Ahora el estado se dice por CUATRO canales, y sólo uno es el color:
//
//   1. LA FORMA. La píldora es una pieza LEVANTADA: lleva sombra debajo, con
//      el desplazamiento y el difuminado del nivel 1 de la escala de sombras
//      de M3. Es el canal que más manda, porque una sombra se lee sin
//      comparar nada. Es la idea que se hasaufskastRectangularShadow de iNiR
//      (el panel de ajustes de snowarch/iNiR): allí el tramo activo es una
//      ficha clara con sombra sobre una pista apagada, y el color del texto
//      apenas cambia.
//   2. EL PESO. La etiqueta activa va en DemiBold y la otra en Normal. El peso
//      se lee sin enterarse del color, que es justo lo que se necesita aquí.
//   3. LA PULSACIÓN. Cada tramo echa la capa de estado de M3 al pasarle el
//      ratón y al pulsarlo (8 % y 10 %, las cifras de la especificación).
//      Antes no había NINGUNA: se pulsaba y no pasaba nada hasta que la píldora
//      se movía, así que el clic no se confirmaba en el sitio.
//   4. EL AVISO DE CAMBIO. Al elegir, la píldora se enciende con un aro que se
//      apaga solo en `Theme.changeFlash`. Es lo que responde a «no se sabe qué
//      ha cambiado»: durante medio segundo se ve DÓNDE está ahora la elección.
//      Y como se va solo, no deja nada encendido que ya no signifique nada.
//
// El aro es el único añadido que no está en la especificación, y se podría
// quitar sin que el control dejara de decir su estado: los otros tres bastan
// solos. Se queda porque el momento del cambio es justo el que se perdía.
//
// ── El ✓ de la especificación, y por qué no está ───────────────────────────
// La ficha de M3 pone un ✓ en el segmento elegido. Aquí no cabe: con dos
// opciones el tramo mide 176 px y el ✓ son 14 más 6 de separación, que es
// justo el margen que le queda al texto; y en «on-overflow» o
// «left-right-middle» lo que se acorta sería la palabra, no el glifo. Como la
// señal ya la llevan la sombra y el peso, el ✓ se quitó en vez de apretar la
// tipografía. En el `TDropdown`, donde la lista es tan ancha como el campo, el
// ✓ sí está.
Item {
  id: root

  property var options: []
  // Un rótulo por opción, en el MISMO orden, igual que en el `TDropdown`. Aquí
  // solo lo usan los segmentados de dos o tres opciones, que son los únicos que
  // caben: con cuatro o más el ancho no da y el ajuste pasa al desplegable. Es
  // también el sitio donde más falta hace, porque en dos o tres huecos el
  // rótulo tiene que caber en un tercio de la columna.
  property var labels: []
  property string value: ""
  signal selected(string value)

  // Una opción larga se acorta con puntos suspensivos en vez de ensanchar el
  // control: el segmentado tiene un anchofijo (lo que le da la columna) y si
  // respetase el texto entero, un valor como "left-middle-right" partía en dos
  // líneas y la fila crecía.
  readonly property int h: 40
  readonly property int seg: Math.max(1, options.length)
  // Aire entre la pista y el indicador. 4 px: lo justo para que el indicador se
  // lea como una pieza DENTRO de la pista y no como la pista misma encogida.
  readonly property int segPad: 4

  // El índice de la opción elegida, una sola vez. Lo comparten la píldora, el
  // aro y el estado de los tramos: antes cada uno recalculaba el mismo bucle
  // sobre las opciones, y si uno se quedaba con la cuenta desfasada el aro
  // marcaba un sitio y la píldora otro.
  readonly property int idx: {
    for (var i = 0; i < root.seg; i++)
      if (root.options[i] === root.value) return i
    return -1
  }
  readonly property bool hasValue: root.idx >= 0 && root.options.length > 1

  implicitHeight: h
  implicitWidth: 220

  // ── El aviso de cambio ───────────────────────────────────────────────────
  //
  // Se engancha a `onValueChanged` y no al clic del tramo, por dos razones.
  //
  // La primera es que así también avisa cuando el valor cambia SIN que se pase
  // por aquí —un atajo, el IPC del panel, un ajuste que se aplicó en cadena— y
  // el aviso es del control, no del puntero.
  //
  // La segunda es que el valor llega DOS veces por cada cambio tuyo: una
  // optimista, en cuanto se pulsa, y otra cuando niri recarga el `.kdl`. La
  // segunda no dispara nada porque el valor ya era ese —`onValueChanged` solo
  // salta si cambia de verdad—, así que no hay aviso doble. Lo que sí hay que
  // filtrar es la PRIMERA asignación, la de la carga: sin esto, al abrir el
  // panel se encendían todos los segmentados a la vez.
  property bool _settled: false
  property int flashSeq: 0

  onValueChanged: {
    if (!root._settled) { root._settled = true; return }
    if (root.value === "" || !root.hasValue) return
    root.flashSeq++
  }

  NumberAnimation {
    id: flash
    target: ring
    property: "opacity"
    from: 0.9
    to: 0
    duration: Theme.changeFlash
    easing.type: Easing.OutCubic
  }
  onFlashSeqChanged: if (flashSeq > 0) flash.restart()

  // ── La pista ────────────────────────────────────────────────────────────
  Rectangle {
    id: rail
    anchors.fill: parent
    radius: Theme.pill(height)
    color: Theme.surface(Theme.sLow)
    border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: Theme.hairline
  }

  // ── La sombra de la pieza activa ─────────────────────────────────────────
  //
  // Un degradado vertical, no un `MultiEffect`: en esta máquina no hay ninguna
  // sombra de Qt en uso —ni en la shell ni en el panel— y `Shape`, que sí está,
  // ya se vio que no traza bien en este Quickshell. El degradado da la misma
  // lectura de "esto está levantado" sin depender de que un efecto funcione.
  //
  // Se dibuja DEBAJO de la píldora y es un poco más alta que ella, para que la
  // sombra caiga por abajo y no se vea el borde superior contra la pista.
  Rectangle {
    id: shadow
    visible: root.hasValue
    y: pill.y + Theme.raiseOffset
    height: pill.height + Theme.raiseBlur
    width: pill.width
    x: pill.x
    radius: Theme.pill(height)
    gradient: Gradient {
      // Tres paradas para que el difuminado no se note a bandas: el ancho del
      // degradado son 6 px y con dos se vería el escalón.
      GradientStop { position: 0.0; color: Qt.alpha("#000000", 0) }
      GradientStop { position: 0.45; color: Qt.alpha("#000000", Theme.raiseAlpha * 0.55) }
      GradientStop { position: 1.0; color: Qt.alpha("#000000", Theme.raiseAlpha) }
    }
  }

  // ── El indicador, que se desliza ────────────────────────────────────────
  Rectangle {
    id: pill
    y: root.segPad
    height: rail.height - root.segPad * 2
    radius: Theme.pill(height)
    color: Theme.accent
    // El ancho y la posición salen del segmento activo. Con `seg` en el
    // denominador, un segmento de más reparte el ancho y NO parte el
    // indicador: así añadir una opción no descuadra los que ya estaban.
    readonly property real innerW: rail.width - root.segPad * 2
    width: innerW / root.seg
    // `idx` puede ser -1 si el valor aún no ha llegado; se queda en el primer
    // tramo en vez de saltar a un -1 que lo sacaría de la pista por la izquierda.
    x: root.segPad + width * Math.max(0, root.idx)
    visible: root.hasValue
    // Masa 0,8 y no 0,55. El 0,55 es el morph de FORMA —el interruptor que
    // crece, la manija que se ensancha— y aquí lo que hay que ver es un
    // desplazamiento: a 0,55 la píldora se colocaba en el tramo nuevo antes de
    // que el ojo dejara el antiguo, y el movimiento entero pasaba sin
    // registrarse. Con 0,8, y sin rebote porque el amortiguamiento sigue siendo
    // crítico, tarda lo justo en recorrer la pista.
    // 300 ms —el token `medium2` de M3— con su curva estándar. Es el
    // desplazamiento más grande del control (176 px entre los dos extremos de
    // un tramo) y el que tiene que verse: con 200 se recorría antes de que el
    // ojo saliera del tramo viejo. Y por eso va con la curva de la
    // especificación y no con `OutCubic`, que a mitad de camino ya iba por el
    // 87% y lo convertía en un salto.
    Behavior on x {
      NumberAnimation { duration: Theme.durMedium2; easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curveStandard }
    }
    Behavior on width {
      NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic }
    }
  }

  // ── El aro del aviso de cambio ──────────────────────────────────────────
  // Y un poco MÁS ANCHO que la píldora, para que sea un halo y no un contorno
  // encima: un aro del tamaño exacto se mezcla con el borde de la pieza y se
  // lee como una sombra más. Con 3 px de aire se ve la luz alrededor, que es
  // justo lo que dice "esto acaba de pasar aquí".
  Rectangle {
    id: ring
    visible: root.hasValue
    y: pill.y - 3
    height: pill.height + 6
    width: pill.width + 6
    x: pill.x - 3
    radius: Theme.pill(height)
    color: "transparent"
    border.color: Qt.alpha(Theme.accent, 0.95)
    border.width: 2
    opacity: 0
    Behavior on x { NumberAnimation { duration: Theme.durMedium2; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.curveStandard } }
    Behavior on width { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }
  }

  // ── Los tramos ──────────────────────────────────────────────────────────
  Row {
    id: row
    anchors.fill: parent
    anchors.leftMargin: root.segPad
    anchors.rightMargin: root.segPad

    Repeater {
      model: root.options

      delegate: Item {
        id: seg
        required property var modelData
        required property int index
        // El rótulo, con `index` ya declarado arriba: se lee de los rótulos si los
        // hay y cae al valor si no, que es el caso de casi todos.
        readonly property string label: {
          if (root.labels.length > 0 && seg.index >= 0 && seg.index < root.labels.length
              && String(root.labels[seg.index]) !== "") return String(root.labels[seg.index])
          return String(seg.modelData)
        }
        width: row.width / root.seg
        height: row.height
        // En la cadena de tabulación. Sin esto el segmentado no se podía usar con
        // el teclado, y un control que solo se maneja con el ratón se queda
        // sin la mitad de las señales que ya tiene la vista.
        activeFocusOnTab: true
        Accessible.role: Accessible.RadioButton
        Accessible.name: seg.label
        Accessible.checked: seg.active

        readonly property bool active: seg.index === root.idx

        // La pulsación vive aquí y no en el `MouseArea` porque `pressed` es una
        // propiedad de SOLO LECTURA del `MouseArea`: asignarla ahí no compila.
        // Es el mismo patrón que lleva el interruptor en `root.held`.
        property bool held: false

        // Elegir esta opción. Va en una función y no en el `onClicked` porque
        // el teclado tiene que llegar al mismo sitio: `Keys` no puede invocar
        // el `clicked` de un `MouseArea` (es una señal con un parámetro de
        // evento de puntero que no se puede fabricar desde aquí).
        function pick(): void {
          if (seg.active) return
          root.value = String(seg.modelData)
          root.selected(root.value)
        }

        // La capa de estado. Debajo del texto y encima de la pista, con el
        // radio de la píldora para que el velo no se salga del tramo. En el
        // tramo activo NO se pinta: ahí ya hay una pieza levantada y añadirle
        // un velo apagaría justo el color que dice cuál es.
        Rectangle {
          anchors.fill: parent
          radius: Theme.pill(height)
          color: seg.held ? Qt.alpha(Theme.foreground, Theme.statePressed)
               : (segArea.containsMouse ? Qt.alpha(Theme.foreground, Theme.stateHover) : "transparent")
          visible: !seg.active
          Behavior on color { ColorAnimation { duration: Theme.motionShort } }
        }

        // El aro de foco. Es el mismo 10 % de la capa de estado, pero con
        // borde, porque el foco hay que poder ver aunque el tramo esté
        // elegido —y por eso no lleva velo—.
        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Theme.pill(height)
          color: "transparent"
          border.color: Qt.alpha(Theme.accent, 0.9)
          border.width: 2
          visible: seg.activeFocus
        }

        Text {
          anchors.centerIn: parent
          width: parent.width - 12
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          text: seg.label
          // El color es el CUARTO canal, y el menos importante: se queda en el
          // acento para el tramo activo y en el texto normal para el resto, sin
          // bajar a un gris que se comiera la diferencia con la píldora.
          color: seg.active ? Theme.onAccent : Qt.alpha(Theme.foreground, 0.88)
          font.pixelSize: Theme.tLabelL
          // El peso es el canal que se lee sin mirar el color. En reposo
          // estaba ya, pero solo se notaba al fijar la vista en el texto; con la
          // sombra de la píldora pasa a ser la segunda señal.
          font.weight: seg.active ? Font.DemiBold : Font.Normal
          Behavior on color { ColorAnimation { duration: Theme.motionShort } }
        }

        MouseArea {
          id: segArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onPressed: seg.held = true
          onReleased: seg.held = false
          onCanceled: seg.held = false
          // Saliendo con el botón apretado se cancela la pulsación, no se
          // queda encendida: el mismo `onExited` que lleva el interruptor.
          onExited: if (!pressed) seg.held = false
          onClicked: seg.pick()
        }

        Keys.onSpacePressed: seg.pick()
        Keys.onReturnPressed: seg.pick()
      }
    }
  }
}
