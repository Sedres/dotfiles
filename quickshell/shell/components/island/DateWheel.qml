import QtQuick

import qs.components.widgets
import qs.services

// Carrusel de fechas de la vista "hoy" (pill central expandido): una rueda
// HORIZONTAL de números de día que LLENA el ancho — los números llegan hasta
// los bordes con un difuminado corto (20 px), sin vacío a los lados — con la
// fecha seleccionada centrada dentro de un chip accent con aire (nombre del
// día y cifra juntos en el mismo cuadro; sigue al arrastre), la etiqueta de
// mes + año arriba y los vecinos visibles. Interactivo SIN botones: la rueda
// del ratón y el arrastre recorren los días; al soltar se asienta en el día
// más cercano. Al abrir la vista, hoy queda centrado.
//
// Es el SELECTOR DE DÍA del sistema de eventos, y por eso lleva la agenda
// encima: cada día con eventos se marca con un punto (en el chip central y en
// los laterales, con el color del primer evento del día), de modo que se ve de
// un vistazo qué días tienen algo. Los puntos salen de Events, que tiene todo
// el rango de 6 semanas cargado en memoria: la rueda no lanza ningún proceso.
//
// Sobre el cuadro del día hay DOS gestos, y cada uno abre una cosa distinta:
//   · clic NORMAL → la PREVISUALIZACIÓN: el cuadro crece hasta una tarjeta
//     centrada y los vecinos se apartan (con el mismo movimiento del de antes:
//     se encogen y se difuminan según la distancia real que alcanzan). Es el
//     VISTOZO del día, de SOLO LECTURA: dentro solo se scrollea, con la rueda,
//     y ni el día ni los eventos cambian —la tarjeta queda por encima del área
//     de arrastre y, con ella abierta, la rueda del carrusel está congelada—.
//     Solo enseña los eventos del día, sin nada que pulsar, y se recoge con un
//     clic en cualquier parte (también Espacio y Escape).
//   · clic DERECHO → el GESTOR: la banda de abajo (agenda completa con crear,
//     editar, borrar y deshacer). Para añadir un evento está su botón
//     [+ Nuevo], no un atajo oculto en el clic derecho.
//
// El día elegido vive en Today.selectedDate (la banda y el formulario lo
// pintan y el IPC/teclado lo mueven). El carrusel es el que trae su offset
// fraccionario mientras se arrastra y se lo pasa al asentarse; si el día cambia
// desde fuera, el carrusel se mueve a él (es lo que hace que las flechas del
// teclado recorran la rueda).
Item {
  id: root

  // Fecha considerada "hoy" (se refresca al abrir la vista) y días desde hoy
  // que tiene el centro de la rueda (fraccionario mientras se arrastra).
  property date today: root._noon(new Date())
  property real offsetDays: 0

  // Celdas: 9 en total (3 a cada lado del centro), lo bastante anchas como
  // para que la fila LLENE el ancho del cuadro (9×58=522 ≥ 500) y no quede
  // aire a los lados; las de los extremos se funden con el difuminado corto.
  readonly property int visibleCells: 9
  readonly property int cellWidth: 58

  function _noon(d: date): date {
    return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12)
  }
  function _addDays(b: date, n: int): date {
    return new Date(b.getFullYear(), b.getMonth(), b.getDate() + n, 12)
  }
  function _clamp(v: real): real {
    // ±10 años de recorrido es de sobra para una rueda de fechas.
    return Math.max(-3650, Math.min(3650, v))
  }
  readonly property int centerIndex: Math.round(root.offsetDays)
  readonly property date centerDate: root._addDays(root.today, root.centerIndex)

  readonly property var weekdayNames: ["domingo", "lunes", "martes", "miércoles",
    "jueves", "viernes", "sábado"]
  function weekdayName(d: date): string {
    return root.weekdayNames[d.getDay()]
  }
  readonly property var monthNames: ["enero", "febrero", "marzo", "abril", "mayo",
    "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
  function _cap(s: string): string {
    return s.charAt(0).toUpperCase() + s.slice(1)
  }
  // Etiqueta del mes + año del día centrado (cambia al recorrer la rueda).
  function _monthLabel(d: date): string {
    return root._cap(root.monthNames[d.getMonth()]) + " " + d.getFullYear()
  }

  // ── Agenda del día (puntos del carrusel) ──────────────────────────────────
  // Todo sale de Events.eventsFor/countFor, que ya tienen cargado el rango de
  // 6 semanas que rodea al día elegido: la rueda no pide nada por día.
  function _pad2(n: int): string { return n < 10 ? "0" + n : "" + n }
  function isoDate(d: date): string {
    return d.getFullYear() + "-" + root._pad2(d.getMonth() + 1) + "-" + root._pad2(d.getDate())
  }
  function _count(iso: string): int { return Events.countFor(iso) }
  // Color del punto: el del primer evento del día (accent si no tiene color).
  function _dotColor(iso: string): color {
    var ev = Events.eventsFor(iso)[0]
    return Events.colorOf(ev ? ev.color : "")
  }
  readonly property bool dayHasEvents: root._count(root.isoDate(root.centerDate)) > 0

  // Día y eventos que pinta la PREVISUALIZACIÓN. Se leen de Today.selectedDate
  // (no del centro de la rueda) a propósito: así el contenido y el alto de la
  // tarjeta salen del MISMO día —los dos de Today.previewHeight, que también
  // fija el alto de la cápsula— y no pueden descuadrarse por medio día mientras
  // se arrastra. La tarjeta se actualiza al asentar la rueda, como una agenda
  // de papel.
  readonly property string day: Today.selectedDate
  readonly property var dayList: Events.eventsFor(root.day)
  readonly property int dayCount: root.dayList.length

  // ── Empuje "apartar": al abrirse la tarjeta los vecinos se deslizan fuera ──
  // El progreso sale del ANCHO REAL del cuadro (que lleva su propio Behavior):
  // 0 con la píldora de 68, 1 con la tarjeta de 380. Así el empujón va pegado al
  // crecimiento del cuadro —una sola cantidad animada, no dos que se desfasen— y
  // al recogerse todo vuelve a su sitio por el mismo camino.
  function _growProgress(): real {
    var from = 34                 // media píldora (68/2)
    var to = Today.previewWidth / 2
    return Math.max(0, Math.min(1, (card.width / 2 - from) / (to - from)))
  }
  // Destino lateral de cada celda: separación creciente hacia fuera, así nunca se
  // cruzan ni se solapan. La contigua (|rel|=1) queda aparcada a 222 px del
  // centro, justo al lado de la tarjeta de 380, y el resto sale del carrusel por
  // el borde.
  function _sideDest(rel: int): real {
    return 222 + (Math.abs(rel) - 1) * 98
  }
  // Empuje en px, con signo (a la derecha si el vecino está a la derecha).
  function _push(rel: int): real {
    if (rel === 0) return 0
    var p = root._growProgress()
    if (p <= 0) return 0
    return Math.sign(rel) * (root._sideDest(rel) - Math.abs(rel) * root.cellWidth) * p
  }

  // Distancia "sentida" de una celda para su TAMAÑO y OPACIDAD: la distancia
  // FÍSICA real al centro (arrastre + empuje), en celdas. Los números siguen
  // SIEMPRE la misma ley del carrusel, también mientras se apartan: cuanto más
  // lejos, más pequeños y difuminados, hasta fundirse con el borde. Es lo que
  // hace que se vea natural en vez de "pushed de golpe".
  function _cellDist(rel: int): real {
    var drag = root.offsetDays - root.centerIndex
    return Math.abs(rel - drag + root._push(rel) / root.cellWidth)
  }
  function _cellFont(rel: int): int {
    return Math.max(14, Math.round(30 - 15 * Math.min(1, root._cellDist(rel) * 0.5)))
  }
  function _cellOpacity(rel: int): real {
    return Math.max(0.15, 1 - root._cellDist(rel) * 0.22)
  }

  // Alto de la rueda: 112 con el carrusel a la vista, y la tarjeta más 18 de
  // aire arriba y abajo (donde se leen los vecinos apartados) con la
  // previsualización abierta. La cápsula y su silueta de clic se dimensionan
  // desde Today.openHeight, que ya descuenta esta misma diferencia.
  height: Today.dayPreview ? Today.wheelExpanded : Today.wheelCollapsed
  Behavior on height {
    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
  }

  // ── El día elegido vive en Today ──────────────────────────────────────────
  // La rueda trae su offset fraccionario mientras se arrastra y, 60 ms después
  // de la última movementación, se lo pasa a Today (que carga el mes si el día
  // se sale del rango cargado y es lo que pinta la agenda). Se hace desde un
  // temporizador y no desde `onCenterIndexChanged` por dos razones: leer
  // `centerDate` (que depende de `centerIndex`) dentro del manejador de su
  // propio cambio hace que Qt detecte un bucle de binding, y así, recorriendo
  // días deprisa con la rueda del ratón, solo se sincroniza al final.
  Timer {
    id: settle
    interval: 60
    onTriggered: {
      // Mientras el puntero sigue en la rueda no se sincroniza: una pausa a
      // mitad de arrastre fijaría el día a medio camino y el salto de vuelta
      // (a la rueda, con el Behavior) se notaría. Se sincroniza al soltar.
      if (input.dragging) return
      var iso = root.isoDate(root.centerDate)
      if (iso !== Today.selectedDate) Today.select(iso)
    }
  }
  onOffsetDaysChanged: settle.restart()

  // Al revés: si el día cambia desde fuera (teclado, IPC, botón "+" tras
  // crear), la rueda se mueve a él.
  Connections {
    target: Today
    function onSelectedDateChanged() { root.moveTo(Today.selectedDate) }
  }
  // Lleva la rueda al día indicado: el offset es el número de días entre HOY
  // (la referencia de la rueda) y ese día, que es justo lo que la rueda mide.
  // Los dos a mediodía, para que la resta dé un entero de días.
  //
  // OJO: antes se restaba el día a SÍ MISMO a mediodía (`d - _noon(d)`), que
  // siempre da 0.(moveTo era, sin querer, "ve a hoy") y como el temporizador de
  // asentamiento sincroniza el día elegido con el CENTRO de la rueda, el efecto
  // era que cualquier cambio de día la devolvía a hoy: el arrastre se quedaba
  // pillado en el 26 y las flechas tampoco pasaban de ahí.
  function moveTo(iso: string): void {
    if (!iso) { root.offsetDays = 0; return }
    var d = root._noon(Today.dateOf(iso))
    var hoy = root._noon(root.today)
    root.offsetDays = root._clamp(Math.round(
      (d.getTime() - hoy.getTime()) / 86400000))
  }
  onVisibleChanged: {
    if (!root.visible) return
    // Al abrir la vista la referencia es "ahora" (no la de hace tres días, si la
    // shell lleva tiempo viva) y manda el día elegido.
    root.today = root._noon(new Date())
    root.moveTo(Today.selectedDate)
  }
  Component.onCompleted: root.moveTo(Today.selectedDate)

  // ── Fila visible ───────────────────────────────────────────────────────────
  Item {
    id: viewport
    anchors.fill: parent
    clip: true

    // Mes + año del día centrado: etiqueta que va cambiando al recorrer la
    // rueda (estilo cabecera de calendario). Con la previsualización abierta
    // queda sobre la tarjeta, en el aire de arriba.
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      y: 3
      text: root._monthLabel(root.centerDate)
      color: Settings.muted
      font.pixelSize: 10
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    Repeater {
      model: root.visibleCells

      delegate: Item {
        readonly property int rel: index - Math.floor(root.visibleCells / 2)
        readonly property date d: root._addDays(root.centerDate, rel)
        readonly property string iso: root.isoDate(d)

        width: root.cellWidth
        height: 52
        // x SIN Behavior: la celda sigue al arrastre al instante. El empuje de
        // la previsualización va aparte (root._push) para poder animarlo.
        x: viewport.width / 2 - width / 2
           + (rel - (root.offsetDays - root.centerIndex)) * root.cellWidth
           + root._push(rel)
        y: (viewport.height - height) / 2

        // Cifra del día (solo en los laterales: la central la pinta el cuadro).
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 9
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          visible: parent.rel !== 0
          text: parent.d.getDate()
          color: Settings.foreground
          font.pixelSize: root._cellFont(parent.rel)
          font.weight: Font.DemiBold
          // Tamaño y fundido por la distancia real al centro, con el empuje
          // incluido: al apartarse, los vecinos se encogen y se difuminan
          // siguiendo la MISMA ley que en reposo (ver _cellDist).
          opacity: root._cellOpacity(parent.rel)
          textFormat: Text.PlainText
        }

        // Punto del día con eventos, con la misma ley de tamaño/opacidad que la
        // cifra: el calendario se lee de un vistazo sin tocar nada.
        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 44
          spacing: 2
          visible: parent.rel !== 0 && root._count(parent.iso) > 0
          opacity: root._cellOpacity(parent.rel)

          Repeater {
            model: Math.min(root._count(parent.iso), 3)
            Rectangle {
              width: 4
              height: 4
              radius: 2
              color: root._dotColor(parent.iso)
            }
          }
        }
      }
    }

    // Difuminado corto por los lados: los números llegan hasta el borde del
    // cuadro (las celdas lo llenan) y solo la última se funde suavemente.
    Rectangle {
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: 20
      gradient: Gradient {
        GradientStop { position: 0; color: Settings.background }
        GradientStop { position: 1; color: "transparent" }
      }
    }
    Rectangle {
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: 20
      gradient: Gradient {
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 1; color: Settings.background }
      }
    }
  }

  // ── Interacción (rueda del ratón + arrastre con el izquierdo, sin botones) ─
  // CERRADA la tarjeta, este MouseArea manda (z por encima del cuadro, que es
  // entonces solo pintura, y de los números): la rueda del ratón y el arrastre
  // recorren los días, incluso arrastrando por el cuadro del día, que es lo
  // natural.
  //
  // ABIERTA la tarjeta se va detrás (`z: 0`) y aquí no se arrastra NADA: con el
  // vistazo abierto solo hay dos gestos, y son los dos de cerrar y de mirar. El
  // clic —en la tarjeta o aquí fuera, en los márgenes y los días vecinos— lo
  // recoge, y la rueda scrollea sus filas (las de la tarjeta las capta su
  // WheelHandler por estar por encima; las de aquí, este mismo onWheel, que se
  // las pasa a la misma lista). El día ya no se mueve a golpes: se cambia con
  // las flechas del teclado, o se cierra el vistazo y se arrastra.
  MouseArea {
    id: input
    z: Today.dayPreview ? 0 : 2
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true

    // El mismo detector de gesto que el pill: cuenta el gesto de la rueda, no sus
    // eventos, que con el touchpad son muchos.
    WheelGesture { id: detentDia }

    property real pressX: 0
    property real pressY: 0
    property real baseOffset: 0
    property bool dragging: false
    property bool moved: false

    // ¿El punto de inicio/caída cae dentro del cuadro del día centrado?
    // Los parámetros van anotados como `real` (no `number`, que no es un tipo
    // basic de QML: con la firma sin resolver Qt avisa de que la llamada no está
    // suficientemente anotada).
    function overChip(px: real, py: real): bool {
      var p = input.mapToItem(card, px, py)
      return p.x >= 0 && p.x <= card.width && p.y >= 0 && p.y <= card.height
    }

    onPressed: (m) => {
      if (m.button !== Qt.LeftButton) return
      input.pressX = m.x
      input.pressY = m.y
      input.moved = false
      input.baseOffset = root.offsetDays
      // Con el vistazo abierto el arrastre no hace nada: el clic solo recoge.
      input.dragging = !Today.dayPreview
    }
    onPositionChanged: (m) => {
      if (!input.dragging) return
      if (Math.abs(m.x - input.pressX) > 5 || Math.abs(m.y - input.pressY) > 5)
        input.moved = true
      root.offsetDays = root._clamp(input.baseOffset + (input.pressX - m.x) / root.cellWidth)
    }
    onReleased: {
      input.dragging = false
      // Se asienta en el día más cercano (sin animación de rebote) y se
      // sincroniza igual: el temporizador se reinicia aquí porque al redondear
      // el offset puede no cambiar (y entonces no saltaría `onOffsetDaysChanged`).
      root.offsetDays = root._clamp(Math.round(root.offsetDays))
      settle.restart()
      // Clic normal (sin arrastre): con el cuadro cerrado, sobre él, abre el
      // vistazo (también en días SIN eventos: un día vacío también se puede
      // mirar y se gestiona desde el gestor). Con el vistazo ABIERTO, un clic
      // en cualquier parte de la rueda —el cuadro, sus márgenes, los días
      // vecinos— lo recoge: para cerrarlo no hace falta acertar en el cuadro
      // ni arrastrar hasta él.
      if (!input.moved) {
        if (Today.dayPreview) Today.closePreview()
        else if (input.overChip(input.pressX, input.pressY)) Today.togglePreview()
      }
    }
    onClicked: (m) => {
      // Clic derecho sobre el cuadro del día: el gestor (la banda de abajo).
      if (m.button === Qt.RightButton && input.overChip(m.x, m.y)) {
        Today.toggleDay()
      }
    }
    onWheel: (wheel) => {
      // Con el vistazo abierto la rueda del carrusel está CONGELADA: el día no
      // cambia. Lo que scrollea son las filas de la tarjeta, también desde los
      // márgenes que quedan alrededor: el gesto va a la misma lista de la que
      // se encarga su WheelHandler cuando el puntero está sobre la tarjeta.
      if (Today.dayPreview) {
        root._scrollPreview(wheel.angleDelta.y)
        return
      }
      // Un día por diente, no por evento: con el ratón una muesca (lo de
      // siempre) y con el touchpad un movimiento de verdad en vez de treinta
      // saltos de día. El `true` es porque en horizontal va al revés que el
      // arrastre: el contenido sigue a los dedos, así que llevar el dedo a la
      // izquierda enseña el día siguiente, y el `angleDelta` horizontal llega con
      // el signo cambiado. Sin esto, con el dedo hacia la derecha se veía el día
      // siguiente, o sea justo lo contrario que al arrastrar con el ratón.
      var n = detentDia.pasos(wheel, true)
      if (n === 0) return
      root.offsetDays = root._clamp(Math.round(root.offsetDays + n))
    }
  }

  // ── El cuadro del día: la píldora y, creciéndola, la previsualización ──────
  // Es UN solo rectángulo (68×66 → 400×Tarjeta) para que se vea como el morph
  // de siempre y no como un panel que aparece. `z` invierte con el del MouseArea
  // para repartir el gesto: cerrado manda el área de arrastre (así se puede
  // arrastrar la rueda por el cuadro, que es lo natural), abierto manda la
  // tarjeta (para que scrollear sus filas no mueva la fecha).
  Rectangle {
    id: card
    z: Today.dayPreview ? 2 : 0
    width: Today.dayPreview ? Today.previewWidth : 68
    height: Today.dayPreview ? Today.previewHeight : 66
    radius: Today.dayPreview ? 18 : 22
    // x SIN Behavior: el cuadro sigue al arrastre al instante. Un Behavior en x
    // lo haría deslizar por separado en la apertura de la vista (el ancho del
    // pill anima ~76→500 px) — el "paseo" de la fecha que se veía raro.
    x: root.width / 2 - width / 2
       - (root.offsetDays - root.centerIndex) * root.cellWidth
    y: (root.height - height) / 2
    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on radius { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Behavior on y { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    // Relleno opaco: accent (16 %) precompuesto sobre el fondo negro del
    // cuadro — con alfa propio el rect deja traslucir lo que haya detrás (los
    // números de la rueda asomaban en un residuo azulado), así que se pinta
    // 100 % opaco. Es el mismo color en los dos estados: el morph se ve por el
    // contenido, no por un cambio de tono.
    color: Qt.rgba(Settings.accent.r * 0.16,
                   Settings.accent.g * 0.16,
                   Settings.accent.b * 0.16, 1)
    // El borde dice en qué estado está el cuadro, sin salirse del acento: suave
    // en la píldora, algo más presente con la tarjeta abierta (que es lo que
    // tiene el foco). Es el único acento de color que se anima.
    border.color: Qt.alpha(Settings.accent, Today.dayPreview ? 0.42 : 0.28)
    border.width: 1
    Behavior on color {
      ColorAnimation { duration: 140 }
    }
    Behavior on border.color {
      ColorAnimation { duration: 200 }
    }
    // ── Estado cerrado: la píldora (nombre del día + cifra) ─────────────────
    // La CIFRA va en foreground y el nombre del día en accent. Al revés (todo
    // en accent) la cifra central se leía más apagada que las laterales, que
    // van en foreground: acento sobre acento dentro de un cuadro ya teñido.
    // Los tres bloques van anclados (nombre arriba, cifra centrada, puntos
    // abajo) y no en un Column: así nada se desborda ni se pisan.
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      anchors.topMargin: 9
      visible: !Today.dayPreview
      text: root.weekdayName(root.centerDate)
      color: Settings.accent
      font.pixelSize: 9
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      // Un pelín por debajo del centro: arriba está el nombre y abajo los puntos.
      anchors.verticalCenter: parent.verticalCenter
      anchors.verticalCenterOffset: 5
      visible: !Today.dayPreview
      text: root.centerDate.getDate()
      color: Settings.foreground
      font.pixelSize: 30
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    // Punto indicador discreto, centrado bajo la cifra: el día tiene eventos.
    // Con más de uno se dibuja una raya corta (hasta 3) en vez de una cifra, y
    // en el color del primer evento del día (mismo criterio que su franja en la
    // agenda). La posición es la de siempre: 6 px por encima del borde.
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 8        // los mismos 8 que los puntos de la rueda
      spacing: 2
      visible: !Today.dayPreview && root.dayHasEvents

      Repeater {
        model: Math.min(root._count(root.isoDate(root.centerDate)), 3)
        Rectangle {
          width: 4
          height: 4
          radius: 2
          color: root._dotColor(root.isoDate(root.centerDate))
        }
      }
    }

    // ── Gestos de la tarjeta ───────────────────────────────────────────────
    // Viven en la TARJETA entera y no en su contenido, para que el clic cierre
    // también en el aire de los lados y el pie, y no solo encima de un texto.
    // Con la tarjeta cerrada no estorban: el área de arrastre está por encima
    // (`z`) y el gesto se queda en ella —el clic abre el cuadro, la rueda
    // recorre los días—, así que estos ni se ven ni se ejecutan.
    TapHandler {
      onTapped: Today.closePreview()
    }
    // La rueda sobre la tarjeta scrollea sus filas. Con todas a la vista no se
    // acepta: la rueda no hace nada (la del carrusel está congelada con el
    // vistazo abierto).
    WheelHandler {
      onWheel: (wheel) => {
        var dy = wheel.angleDelta.y
        if (dy === 0 || prevList.contentHeight <= prevList.height) return
        wheel.accepted = true
        root._scrollPreview(dy)
      }
    }

    // ── Estado abierto: el vistazo del día ───────────────────────────────────
    // Un VISTAZO, no un panel. El cuadro del día se transforma en esto (el
    // morph de siempre, con los vecinos apartándose) y solo enseña los eventos
    // del día, sin nada que pulsar: ni ✕, ni botones, ni papelera, ni puntos.
    // Cada evento es una ficha (con su raya de color, que no es un adorno: es lo
    // lo que lo identifica) y lo demás es la cabecera, su filete y las dos
    // flechas que avisan de si queda lista por ver.
    // La información se lee de un vistazo —qué se tiene hecho, qué queda, a qué
    // hora y en qué lugar— y para tocar un evento está el gestor (clic derecho
    // con el cuadro cerrado).
    //
    // Sin ✕: se recoge con un clic en cualquier parte (en la tarjeta, con el
    // TapHandler de la tarjeta, o en el resto de la rueda, con el clic del área
    // de arrastre).
    Item {
      anchors.fill: parent
      anchors.leftMargin: 18
      anchors.rightMargin: 18
      anchors.topMargin: 16
      anchors.bottomMargin: 16
      visible: Today.dayPreview

      // Cabecera: el día a la IZQUIERDA y el recuento al extremo opuesto. Alineada
      // a los dos lados en vez de centrada: centrada dejaba los bordes vacíos y
      // la tarjeta flotaba como un texto suelto.
      Row {
        id: prevHead
        anchors.left: parent.left
        anchors.top: parent.top
        height: 22
        spacing: 6

        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: root._dayName()
          color: Settings.accent
          font.pixelSize: 11
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
        Text {
          // La CIFRA en foreground y el nombre en accent, la misma jerarquía que
          // la píldora: con las dos en accent la línea era todo del mismo peso y
          // no decía cuál era el día.
          anchors.verticalCenter: parent.verticalCenter
          text: root._dayNumber()
          color: Settings.foreground
          font.pixelSize: 15
          font.weight: Font.DemiBold
          textFormat: Text.PlainText
        }
      }

      // El recuento al otro extremo: es la cifra que dice si abajo hay algo que
      // enseñarse (con el día vacío no se pinta y no deja hueco).
      Text {
        anchors.right: parent.right
        anchors.verticalCenter: prevHead.verticalCenter
        visible: root.dayCount > 0
        text: Today.eventsWord(root.dayCount)
        color: Settings.muted
        font.pixelSize: 10
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }

      // Filete bajo la cabecera: separa el día de sus eventos.
      Rectangle {
        id: prevRule
        anchors.top: prevHead.bottom
        anchors.topMargin: 9
        width: parent.width
        height: 1
        color: Qt.alpha(Settings.accent, 0.16)
      }

      // ── Los eventos del día ───────────────────────────────────────────────
      Item {
        id: prevListBox
        anchors.top: prevRule.bottom
        anchors.topMargin: 10
        width: parent.width
        // Alto = las fichas que se ven (cinco como tope), no el disponible: la
        // lista scrollea dentro del suyo en vez de estirarse. Las medidas son
        // las de Today, que ya las suma para el alto de la tarjeta.
        height: root._shownRows() * Today.previewRowH
          + Math.max(0, root._shownRows() - 1) * Today.previewRowGap

        ListView {
          id: prevList
          anchors.fill: parent
          clip: true
          model: root.dayList
          spacing: Today.previewRowGap
          // El hueco entre fichas es `spacing`, y por eso el alto de la lista
          // (y el de la tarjeta) lo suman también los huecos.
          // NO interactiva, a propósito: un Flickable se queda con la pulsación
          // (para poder arrastrar) y entonces el clic nunca llega al
          // TapHandler de la tarjeta —se cerraba solo en la cabecera y el pie,
          // lo que no está encima de la lista— y además arrastrar movía el
          // listado. Sin interacción, la lista se recorre solo con la rueda
          // (que es lo pedido) y el clic cierra donde se haga.
          interactive: false
          boundsBehavior: Flickable.StopAtBounds

          // Cada evento es una FICHA: el mismo diseño del panel de antes, que se
          // leía mejor que una lista de líneas sueltas. Raya de color a la
          // izquierda, el rango de horas en columna y, a la derecha, el título
          // con el detalle debajo. Sin nada pulsable dentro y sin encenderse al
          // pasar el cursor: el vistazo es de solo lectura y para tocar un
          // evento está el gestor.
          delegate: Item {
            id: prow
            required property var modelData

            width: prevList.width
            height: Today.previewRowH

            // Fondo de la ficha: siempre el mismo tono. Es lo que separa una
            // ficha de la siguiente sin una raya por ningún lado.
            Rectangle {
              anchors.fill: parent
              radius: 9
              color: Qt.alpha(Settings.foreground, 0.04)
            }

            // Raya de color del evento: el mismo criterio que su punto en el
            // carrusel y que su raya en la agenda del gestor, así que el mismo
            // evento se reconoce en los tres sitios.
            Rectangle {
              anchors.left: parent.left
              anchors.leftMargin: 6
              anchors.verticalCenter: parent.verticalCenter
              width: 3
              height: parent.height - 16
              radius: 1.5
              color: Events.colorOf(prow.modelData.color)
            }

            // El rango de horas (o "Todo el día") en columna de ancho FIJO: los
            // títulos de todos los eventos del día arrancan a un tiempo (columna
            // fija en vez de `right ↔ left` anclados entre sí, que sería un
            // bucle de anclajes).
            Item {
              id: ptime
              anchors.left: parent.left
              anchors.leftMargin: 15
              anchors.verticalCenter: parent.verticalCenter
              width: Today.previewTimeW

              Text {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: prow.modelData.allday ? Lang.tr("cal.allDay")
                  : prow.modelData.start + "–" + prow.modelData.end
                color: prow.modelData.allday ? Settings.accent : Settings.muted
                font.pixelSize: 10
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                textFormat: Text.PlainText
              }
            }

            // Título y detalle (lugar y notas) en columna, centrada en la ficha:
            // el alto es fijo y el texto son dos líneas, así que anclarlo arriba
            // dejaba un hueco raro abajo en las fichas sin detalle.
            Item {
              anchors.left: ptime.right
              anchors.leftMargin: 8
              anchors.right: parent.right
              anchors.rightMargin: 10
              anchors.verticalCenter: parent.verticalCenter

              Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Text {
                  width: parent.width
                  text: prow.modelData.title
                  color: Settings.foreground
                  font.pixelSize: 12
                  font.weight: Font.DemiBold
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }

                Text {
                  width: parent.width
                  visible: prow._detail !== ""
                  text: prow._detail
                  color: Settings.muted
                  font.pixelSize: 9
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
              }
            }

            // Detalle de la ficha: lugar y notas unidos con "·", y vacío si el
            // evento no tiene ninguno (y entonces la línea no se pinta).
            readonly property string _detail: {
              var partes = []
              if (prow.modelData.location !== undefined && prow.modelData.location !== "")
                partes.push(prow.modelData.location)
              if (prow.modelData.notes !== undefined && prow.modelData.notes !== "")
                partes.push(prow.modelData.notes)
              return partes.join(" · ")
            }
          }
        }
      }

      // Día vacío: también se puede mirar (y se gestiona desde el gestor).
      // Centrado en el cuerpo, no pegado al filete: con la tarjeta alta se
      // quedaba sola arriba del todo.
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: prevRule.bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        verticalAlignment: Text.AlignVCenter
        visible: root.dayCount === 0
        text: Lang.tr("cal.noEvents")
        color: Settings.muted
        font.pixelSize: 12
        textFormat: Text.PlainText
      }

      // Las flechas de lo que queda: la de ABAJO mientras haya más lista hacia
      // abajo (al empezar, que es cuando se ve), y la de ARRIBA en cuanto la
      // lista ha bajado. Cada una desaparece al llegar a su extremo, así que
      // nunca queda un galón apuntando al vacío, y si todo cabe no se pinta
      // ninguno. No son pulsables: el scroll es solo con la rueda.
      Row {
        anchors.top: prevListBox.bottom
        anchors.topMargin: 8
        anchors.right: parent.right
        height: 15
        spacing: 9
        visible: root._canScrollUp() || root._canScrollDown()

        Item {
          width: 9.2
          height: 15
          rotation: 180
          opacity: root._canScrollUp() ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 130 } }

          Chevron {
            anchors.centerIn: parent
            color: Settings.muted
          }
        }

        Item {
          width: 9.2
          height: 15
          opacity: root._canScrollDown() ? 1 : 0
          visible: opacity > 0
          Behavior on opacity { NumberAnimation { duration: 130 } }

          Chevron {
            anchors.centerIn: parent
            color: Settings.muted
          }
        }
      }
    }
  }

  // ── Utilidades de la previsualización ──────────────────────────────────────
  // Cuántas filas se ven: hasta el tope, y las demás quedan para la rueda.
  function _shownRows(): int {
    return Math.min(root.dayCount, Today.previewMaxRows)
  }
  // El desplazamiento del listado del vistazo, en un solo sitio: lo usan la
  // rueda sobre la tarjeta (su WheelHandler) y la de los márgenes (el onWheel
  // del área de arrastre). Si no queda nada por ver, no se mueve: con todas las
  // filas a la vista el gesto no se acepta y la rueda se queda sin hacer nada.
  function _scrollPreview(delta: real): void {
    if (delta === 0 || prevList.contentHeight <= prevList.height) return
    prevList.contentY = Math.max(0, Math.min(
      prevList.contentHeight - prevList.height,
      prevList.contentY - delta / 120 * 48))
  }
  // Si queda algo por ver por arriba o por abajo. Las flechas del vistazo se
  // encienden con esto, y por eso la condición vive aquí y no en el dibujo: es
  // el mismo sitio que decide hasta dónde se puede scrollear.
  function _canScrollUp(): bool {
    return prevList.contentY > 0.5
  }
  function _canScrollDown(): bool {
    return prevList.contentHeight - prevList.height - prevList.contentY > 0.5
  }
  // El día en dos trozos, porque la cabecera los pinta en dos colores: "Sábado"
  // en accent (el apoyo) y "26" en foreground (el dato). Con mayúscula en el
  // nombre, como en la cabecera antigua.
  function _dayName(): string {
    return root._cap(root.weekdayNames[Today.dateOf(root.day).getDay()])
  }
  function _dayNumber(): int {
    return Today.dateOf(root.day).getDate()
  }
}
