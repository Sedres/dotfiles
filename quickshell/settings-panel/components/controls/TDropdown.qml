import QtQuick
import QtQuick.Controls
import qs.services
// Para el `Icon` del galón y el ✓. `qs.components` incluye ESTA carpeta, así que
// desde aquí Icon se ve sin ciclo: solo Icon.qml lo importa al revés.
import qs.components

// Selector de una opción entre VARIAS.
//
// Con dos o tres opciones esto NO se usa: es el `TSegmented`, que las muestra
// todas a la vez. A partir de cuatro, un segmentado en una columna de 360 px
// deja 60 px por trozo y el texto no cabe, y entonces la lista es la opción
// buena. `SettingRow` elige entre los dos por el número de opciones.
//
// Un ajuste puede pedirlo igualmente con `control: "dropdown"` aunque tenga dos
// o tres: es para las listas que CRECEN —el idioma, hoy dos y mañana los que
// sean—, donde el segmentado se quedaría sin sitio en cuanto llegara un idioma
// más. Aquí no se mira ese campo: lo decide `ConfigPanel.usesSegment`.
Item {
  id: root

  property var options: []
  // Un rótulo por opción, en el MISMO orden. Opcional a propósito: casi todos
  // los desplegables enseñan el valor tal cual (`pulse`, `screen`, `md`) y para
  // esos no hace falta. Lo que no se hace es guardar el rótulo: el valor que se
  // escribe es el de matugen o el del ajuste, y el rótulo es solo de la pantalla.
  // Así el `settings.json` sigue siendo legible y grep-able, y nadie tiene que
  // traducir un fichero de configuración.
  property var labels: []
  property string value: ""
  signal selected(string value)

  // El rótulo de la opción `i`, o el propio valor si no hay etiquetas o si el
  // rótulo no existe para esa posición. El `||` en vez de un `if` porque un
  // rótulo vacío no es un rótulo: se cae al valor, que es lo legible.
  function labelDe(i: int): string {
    if (i < 0 || i >= labels.length) return String(options[i] !== undefined ? options[i] : "")
    var l = String(labels[i])
    return l !== "" ? l : String(options[i])
  }

  // El rótulo del valor PUESTo, para el botón. Sin esto el botón enseñaría
  // «vibrant» mientras el menú dice «Vivo», que es la forma más rápida de que
  // alguien piense que hay dos ajustes distintos.
  readonly property string valueLabel: {
    var i = options.indexOf(value)
    return i >= 0 ? labelDe(i) : String(value)
  }

  height: 40
  width: btn.width

  // El ancho sale de lo que mide el valor MÁS largo, no del actual: si no,
  // cambiar de "never" a "on-overflow" ensanchaba el botón y la columna de
  // control se movía de sitio. El máximo de 260 es el del umbral a partir del
  // cual la etiqueta de la fila empieza a partirse en dos líneas.
  readonly property int maxW: 260
  readonly property int minW: 120
  readonly property int wantW: {
    var w = minW
    for (var i = 0; i < options.length; i++)
      w = Math.max(w, root.labelDe(i).length * 7 + 62)
    return Math.min(maxW, w)
  }

  // ── El aviso de cambio ───────────────────────────────────────────────────
  //
  // El desplegable tiene el mismo problema que el segmentado y por la misma
  // razón: al elegir, lo único que se movía era el texto del botón, y un texto
  // que cambia de palabra no se ve. Aquí el aviso es un aro alrededor del
  // botón, con la misma pieza de `TSegmented` para que los dos selectores
  // confirmen el cambio igual.
  //
  // Va en `onValueChanged` y no en la opción elegida, por lo mismo que en el
  // segmentado: el aviso es del control y no depende de dónde venga el valor,
  // y la recarga del `.kdl` que confirma lo que acabas de escribir no vuelve a
  // disparar nada porque el valor ya era ese. Lo único que se filtra es la
  // primera asignación, la de la carga, para que no se enciendan todos los
  // desplegables al abrir el panel.
  property bool _settled: false
  property int flashSeq: 0

  onValueChanged: {
    if (!root._settled) { root._settled = true; return }
    if (root.value === "") return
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

  // La opción que está marcada con el teclado. Es un índice y no un "bool por
  // opción" para que no haya que guardar el estado de la lista entera.
  property int cursor: -1
  readonly property int cursorIndex: {
    for (var i = 0; i < options.length; i++)
      if (options[i] === value) return i
    return 0
  }

  // Abrir con el teclado pone el cursor en la opción que ya está elegida, que
  // es donde espera estar cualquiera: cambiar sin leer la lista entera.
  function _openFromKey(): void {
    root.cursor = root.cursorIndex
    root._colocar()
    pop.open()
  }

  // ══════════════════════════════════════════════════════════════════════════
  // DÓNDE SE ABRE
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Un `Popup` no da la vuelta solo, y no cabe en cualquier sitio. Se decide al
  // ABRIR —no con un binding— por lo que se cuenta en el `y` de la lista, y se
  // mide contra la VENTANA y no contra el padre: el padre del desplegable es la
  // columna de control, de 44 px, así que medir contra él daría siempre «no
  // cabe» y el menú se abriría siempre hacia arriba.
  //
  // Hay tres casos y el tercero es el que faltaba:
  //
  //   1. Cabe abajo. Se abre abajo, que es lo de siempre.
  //   2. No cabe abajo pero sí arriba. Se abre ARRIBA, con su alto entero.
  //   3. No cabe en ninguno de los dos. Se abre hacia donde hay más sitio y se
  //      RECORTA a ese sitio. Antes no había tercer caso: el menú se salía de la
  //      ventana por abajo, y con la última fila del panel —justo donde se
  //      quejaba— se veía cortado.
  //
  // El mínimo del recorte son dos filas: por debajo de eso el menú deja de ser
  // una lista y es un papel, y dar la opción de cerrar ya lo hace el botón.
  function _colocar(): void {
    var alto = Math.min(root._altoNatural() + 8, Theme.dropdownMaxHeight)
    var ventana = root.Window.window
    if (alto <= 0) alto = 40
    if (!ventana || !ventana.contentItem) {
      pop.implicitHeight = alto
      pop.y = btn.height + 4
      return
    }
    var y0 = btn.mapToItem(ventana.contentItem, 0, 0).y
    var huecoAbajo = ventana.height - 8 - (y0 + btn.height + 4)
    var huecoArriba = y0 - 8

    if (alto <= huecoAbajo) {
      pop.implicitHeight = alto
      pop.y = btn.height + 4
      return
    }
    if (alto <= huecoArriba) {
      pop.implicitHeight = alto
      pop.y = -alto - 4
      return
    }
    if (huecoArriba >= huecoAbajo) {
      pop.implicitHeight = Math.max(huecoArriba, 2 * 40 + 2 + 8)
      pop.y = -pop.implicitHeight - 4
    } else {
      pop.implicitHeight = Math.max(huecoAbajo, 2 * 40 + 2 + 8)
      pop.y = btn.height + 4
    }
  }

  // El alto que querría la lista, sin preguntárselo. Se le pregunta primero al
  // `ListView` y, si todavía no ha medido nada, se calcula con el número de
  // opciones: en la PRIMERA apertura el contenido puede estar sin layoutearse y
  // saldría un menú de cero de alto, que es un fallo que solo se ve la primera
  // vez que se abre un desplegable.
  function _altoNatural(): int {
    var c = lista.contentHeight
    if (c > 0) return c
    var n = options.length
    return n > 0 ? n * 40 + (n - 1) * 2 : 0
  }

  function _move(delta: int): void {
    if (options.length === 0) return
    var n = options.length
    root.cursor = ((root.cursor + delta) % n + n) % n
  }

  function _pickCursor(): void {
    if (root.cursor < 0 || root.cursor >= options.length) return
    _pick(root.options[root.cursor])
  }

  function _pick(choice: var): void {
    root.value = String(choice)
    root.selected(String(choice))
    pop.close()
    // El foco vuelve al botón al cerrarse: si se quedaba en la lista, que ya
    // no existe, el siguiente Espacio no llegaría a nada.
    btnArea.forceActiveFocus()
  }

  // ── El botón ────────────────────────────────────────────────────────────
  // Campo relleno de Material, el mismo que el `TField` y el mismo que el
  // `TNumber`: los tres son "el valor actual, editable o elegible" y tienen que
  // verse igual, o la columna de control parece hecha de tres materiales.
  Item {
    id: btn
    height: 40
    width: root.wantW
    activeFocusOnTab: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: root.valueLabel

    Rectangle {
      anchors.fill: parent
      radius: Theme.radiusM
      color: btnArea.pressed ? Theme.surface(Theme.sBase + 0.06)
             : (btnArea.containsMouse ? Theme.surface(Theme.sBase + 0.03)
                                      : Theme.surface(Theme.sBase))
      border.color: btn.activeFocus ? Theme.accent
                   : Qt.alpha(Theme.foreground,
                              btnArea.containsMouse ? Theme.outline : Theme.outlineVariant)
      border.width: btn.activeFocus ? 2 : Theme.hairline
      Behavior on color { ColorAnimation { duration: Theme.motionShort } }
      Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
    }

    Text {
      id: lbl
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.right: chev.left
      anchors.rightMargin: 4
      anchors.verticalCenter: parent.verticalCenter
      text: root.value === "" ? "—" : root.valueLabel
      color: root.value === "" ? Qt.alpha(Theme.muted, 0.9) : Theme.foreground
      font.pixelSize: Theme.tBodyM
      font.weight: Font.DemiBold
      elide: Text.ElideRight
    }

    Item {
      id: chev
      anchors.right: parent.right
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      width: 14
      height: 14
      // El galón gira al abrirse. Es el gesto que dice "esto se despliega" sin
      // necesitar una animación de la lista entera.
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

    // El aro del aviso de cambio. Tres px más ancho que el botón, como el del
    // segmentado: tiene que verse la luz ALREDEDOR del campo, no encima de su
    // borde, que es justo lo que no se distingue del color del texto.
    Rectangle {
      id: ring
      anchors.fill: parent
      anchors.margins: -3
      radius: Theme.radiusM + 3
      color: "transparent"
      border.color: Qt.alpha(Theme.accent, 0.95)
      border.width: 2
      opacity: 0
    }

    MouseArea {
      id: btnArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pop.opened ? pop.close() : root._openFromKey()
    }

    // El desplegable sí se maneja con teclado, y antes no: con el ratón
    // abierto no se podía elegir sin volver a apuntar. Abajo y arriba mueven el
    // cursor, Intro elige y Escape cierra (este último lo pone el `Popup`).
    Keys.onPressed: (event) => {
      if (event.key === Qt.Key_Down) {
        if (!pop.opened) root._openFromKey()
        else root._move(1)
        event.accepted = true
      } else if (event.key === Qt.Key_Up) {
        if (!pop.opened) root._openFromKey()
        else root._move(-1)
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        if (pop.opened) root._pickCursor()
        else root._openFromKey()
        event.accepted = true
      } else if (event.key === Qt.Key_Escape && pop.opened) {
        pop.close()
        event.accepted = true
      }
    }
  }

  // ── La lista ────────────────────────────────────────────────────────────
  Popup {
    id: pop
    parent: root
    x: 0
    // Ni `x` ni `y` tienen binding a propósito: los pone `root._colocar()` al
    // abrir. Antes `y` era un binding que llamaba a `mapToItem`, y ahí está el
    // fallo: `mapToItem` es una LLAMADA, no una propiedad, así que el binding no
    // se enteraba de que la fila se hubiera desplazado y se quedaba con la
    // posición del primer render — que es cuando todavía no se sabe dónde va a
    // estar. Bajando la lista, el menú se abría donde ya no había sitio y salía
    // cortado por el borde de abajo, que es justo donde se quejaba.
    width: btn.width
    padding: 4
    // El alto lo pone `root._colocar()`.
    //
    // Antes era un `Column` con un `Repeater`, sin nada que la desplazara: con
    // cuatro opciones no se notaba, pero con una lista de 247 familias —las que
    // hay instaladas— el menú medía más de diez mil píxeles y se salía de la
    // pantalla por arriba y por abajo. Un desplegable que no cabe no es un
    // desplegable. Ahora es una lista con tope de ocho filas, y el tope se
    // recorta más si la ventana deja menos.
    implicitHeight: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    modal: false

    // Menú de Material: `surfaceContainer`, radio `radiusM` de la ficha del menú
    // y un borde de `outline`, no el pelo de 0.14 que tenía. El menú es la
    // única pieza que flota sobre el contenido, así que es la única que
    // necesita un contorno que la separe de verdad.
    background: Rectangle {
      radius: Theme.radiusM
      color: Theme.background
      border.color: Theme.outlineColor(Theme.outline)
      border.width: Theme.hairline
      layer.enabled: true
    }

    enter: Transition {
      NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.motionShort }
      NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: Theme.motionShort
                        easing.type: Easing.OutCubic }
    }

    contentItem: ListView {
      id: lista
      clip: true
      spacing: 2
      // Las dos de un desplegable de verdad: rueda y teclado. Con el `Repeater`
      // anterior solo había teclado, y una lista de fuentes sin rueda era
      // obligarse a bajar de eighty en ochenta.
      interactive: true
      boundsBehavior: Flickable.StopAtBounds
      highlightMoveDuration: 0
      flickDeceleration: 4000
      model: root.options
      // El cursor del teclado lleva la lista a la vista. Sin esto, abrir con
      // Intro y bajar veinte veces no movería el menú, porque el elemento marcado
      // se salía por abajo y ya no se veía.
      Connections {
        target: root
        function onCursorChanged() {
          lista.positionViewAtIndex(root.cursor, ListView.Contain)
        }
      }
      delegate: Item {
          id: opt
          required property var modelData
          required property int index
          readonly property bool active: opt.modelData === root.value
          // La opción que está bajo el cursor del teclado. Con el ratón encima
          // se resaltan las dos a la vez si coinciden, y el color de fondo es el
          // mismo para no tener dos velos distintos: lo que cambia es el valor,
          // y con el ratón no hay cursor.
          readonly property bool marked: pop.opened && root.cursor === opt.index
          width: btn.width - 8
          height: 40
          Accessible.role: Accessible.RadioButton
          Accessible.name: root.labelDe(opt.index)
          Accessible.checked: opt.active

          Rectangle {
            anchors.fill: parent
            radius: Theme.radiusM
            // Tres estados y en este orden: la elegida se queda con su tinte
            // aunque le pase el ratón por encima, porque el ratón no está
            // eligiendo nada todavía. Con el velo por encima se perdía justo el
            // tinte que dice cuál es.
            color: opt.active ? Theme.accentSoft
                             : (opt.marked || optArea.containsMouse ? Theme.surface(Theme.sHigh)
                                                                    : "transparent")
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }
          }

          Text {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: check.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.labelDe(opt.index)
            color: opt.active ? Theme.accent : Theme.foreground
            font.pixelSize: Theme.tBodyM
            font.weight: opt.active ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
          }

          // ✓ de la opción elegida. Deja el ancho reservado siempre (visible a
          // false) para que la lista no salte de ancho al cambiar de valor.
          Item {
            id: check
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            visible: opt.active

            Icon {
              anchors.centerIn: parent
              kind: "check"
              size: 14
              color: Theme.accent
            }
          }

          MouseArea {
            id: optArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // El cursor del teclado se mueve también con el ratón, para que al
            // abrir con un y cambiar con el otro no se apunte a un sitio
            // distinto del que se está leyendo.
            onEntered: root.cursor = opt.index
            onClicked: root._pick(opt.modelData)
          }
        }
    }
  }
}
