import QtQuick

import qs.services
import "../../util/Dates.js" as Dates

// Panel de CONFIGURACIÓN del temporizador: vive en el pill central (estado
// "timer" de Island.qml), lo abre Mod+Shift+T. Al pulsar ▶ el panel se recoge y
// la cuenta pasa a ser una cara del pill (Island.qml/faceBox), igual que la del
// grabador; sus controles están en el otro panel del mismo estado
// (ChronoOptions), y Mod+Shift+T alterna entre los dos.
//
//  - Cabecera: título + interruptor de sonido + chip de MODO (clic alterna
//    Cuenta atrás ⇄ Cronómetro).
//  - Número grande: no es una etiqueta. Clic → se escriben TRES cajas de dos
//    cifras, horas, minutos y segundos, e Intro lo aplica. En cuenta atrás
//    es la duración, en cronómetro el objetivo, y por eso el ± y los presets de
//    abajo cambian de unidad con el modo (minutos / lo que mide una sesión).
//    Las tres unidades salen SIEMPRE, y las de relleno apagadas, en el número
//    grande y en las cajas: la hora es la que va delante, no un dato opcional
//    (con 5 min puestos también se ve "00:05:00"), y de un vistazo se ve qué
//    parte de la cuenta está escrita. Apagado es solo lo que no tiene nada
//    delante, nunca un cero que valga cero de verdad: en "01:00:00" no se apaga
//    nada, porque las horas están puestas.
//  - Fila inferior: cinco presets de un toque (el 1 h 45 entre ellos, que es el
//    valor de serie), el botón de arrancar, y —solo con el cronómetro sin
//    objetivo o con el editor abierto— una línea que ocupa el hueco: la que
//    explica el cronómetro libre, o el resumen del teclado de las cajas (que
//    solo hace falta mientras se escribe). Cuando ya hay una cuenta en marcha, el
//    botón es pausa/reanudar en vez de arrancar otra vez (arrancar con otra en
//    marcha reinicia la que había).
//
// Tamaño FIJO (Settings.surfaceSizes.timer.width/Height) y centrado, como el selector
// de fondos: el contenido no se re-laea durante el morph, lo va revelando la
// cápsula con su clip. Nada se recoloca mientras el pill crece.
//
// Teclado: IslandWindow concede el teclado exclusive mientras Chrono.configOpen,
// así que estas teclas funcionan al abrir, sin clic previo. Sin QML Shortcut: su
// destructor segfaulta en el teardown de Qt 6.11 (QShortcutMap al cerrar la
// shell); el foco + Keys es el patrón ya usado en WallpaperMenu/PowerMenu.
//   ↑/↓ y PgUp/PgDn · ←/→ preset anterior/siguiente
//   1 = cuenta atrás · 2 = cronómetro · Intro/Espacio = arrancar o pausar
//   Escape = cerrar
//
// Con el EDITOR ABIERTO todo esto se apaga y las teclas van a las cajas: los Keys
// de un ancestro también ven lo que se teclea, y sin esa guarda el "1" de las
// horas se comería el atajo de cuenta atrás. En las cajas: dígitos (el foco
// salta a la siguiente al llenarse), ←/→ para cambiar de caja, ↑/↓ para
// ajustar la unidad de la que se está, Intro aplica y Escape no aplica nada.
Item {
  id: root

  readonly property bool opened: Chrono.configOpen
  readonly property int pad: 16

  width: Settings.surfaceSizes.timer.width
  height: Settings.surfaceSizes.timer.height
  anchors.centerIn: parent

  // El número que muestra el panel: en cuenta atrás, el total configurado (lo
  // que vas a poner en marcha); en cronómetro con objetivo, el objetivo; y en
  // cronómetro SIN objetivo, un 00:00:00 de cortesía, que es lo que había antes
  // de que el cronómetro tuviera final. Solo para el tamaño de la letra: los
  // ceros de un número de cortesía no se leen, y no estorban a 26.
  readonly property bool freeRun: Chrono.stopwatch && !Chrono.hasTarget

  // Los trozos del número grande: las TRES unidades, con su texto y con `off`,
  // que es lo que decide si sale apagada (los ceros de relleno; ver
  // `Chrono.parts`). El cronómetro libre no necesita caso aparte: su 00:00:00
  // sale de `parts` con las tres apagadas, que es justo lo que significa un
  // número de cortesía en el que no hay nada escrito.
  readonly property var trozos: Chrono.totalParts

  // ── El número se escribe: tres cajas de reloj ──────────────────────────────
  // Clic en el número → se abre el editor. Antes las horas eran casi
  // inalcanzables (el paso era de un minuto fijo, y de 5 m a 3 h hay 175 clics),
  // así que el número grande dejó de ser una etiqueta y pasó a ser un campo:
  // uno pone 3 horas y está, que es lo que se hace en cualquier reloj.
  //
  // Son TRES cajas de dos cifras (horas, minutos, segundos) y no un campo de
  // texto suelto porque así no hay que traducir la idea a la unidad del botón:
  // la hora se escribe en su caja, sin decidir si son "3h", "180" o "0:03".
  // Cada caja es un número de verdad, así que lo demás sigue sirviendo: ↑↓ la
  // ajustan, Intro aplica.
  property bool editing: false

  function openEditor(): void {
    if (root.editing) return
    root.editing = true
    root.llenarCajas()
    cajaH.enfocar()
  }

  function closeEditor(commit: bool): void {
    if (!root.editing) return
    root.editing = false
    // Escape no aplica nada. Y ya no hace falta el "no se entiende" que tenía el
    // campo de texto suelto: con tres cajas lo escrito siempre es una hora
    // válida, así que no hay disparate que tragerse en silencio.
    if (commit) Chrono.setValue(root.leerCajas())
  }

  // Cualquier clic FUERA de las cajas (los ±, el chip de modo, arrancar, el
  // hueco del panel) guarda y cierra. Sin esto, teclear 1h30 y luego `+`
  // sumaría el paso al valor VIEJO, que es justo cuando más engaña.
  function porFuera(): void {
    if (root.editing) root.closeEditor(true)
  }

  // Vuelca el valor del modo en las tres cajas, siempre con dos cifras. Se usa
  // al abrir (lo que hay, en forma de reloj) y después de ↑↓, que pueden hacer
  // que la unidad se acabe y la de al lado suba ("59 m" + 1 m → "1 h 00 m").
  function llenarCajas(): void {
    var v = Math.max(0, Chrono.editSec)
    cajaH.texto = dosCifras(Math.floor(v / 3600))
    cajaM.texto = dosCifras(Math.floor(v / 60) % 60)
    cajaS.texto = dosCifras(v % 60)
  }

  // Dos cifras ("07"): util/Dates.js, la misma que usan los servicios.
  function dosCifras(n: int): string { return Dates.pad2(n) }

  // Lo que hay escrito, en segundos.
  function leerCajas(): int {
    return digitos(cajaH.texto) * 3600 + digitos(cajaM.texto) * 60 + digitos(cajaS.texto)
  }

  // Las cajas no se enlazan a Chrono a propósito: al escribir hay que poder
  // poner "5" a media palabra sin que el modelo le corrija el texto debajo. Se
  // lee tolerante, que no cuesta nada y evita un NaN si el pegado se cuela.
  function digitos(t: string): int {
    var n = parseInt(t)
    return isNaN(n) || n < 0 ? 0 : n
  }

  // Una tecla en cualquiera de las tres cajas. Van TODAS por aquí: el texto no
  // lo inserta el `TextInput` (su `Keys` marca cada tecla como aceptada), así
  // que el avance al llenarse, el borrado hacia atrás y el tope de cada unidad
  // están en un sitio solo y no dependen de cómo se comporte el campo.
  function teclaDeCaja(i: int, e): void {
    if (e.text && /^\d$/.test(e.text)) {
      e.accepted = true
      root.escribirDigito(i, e.text)
      return
    }
    switch (e.key) {
      case Qt.Key_Backspace:
      case Qt.Key_Delete:
        e.accepted = true
        root.borrarCaja(i)
        break
      case Qt.Key_Left:
        e.accepted = true
        if (i > 0) cajaSeg(i - 1).enfocar()
        break
      case Qt.Key_Right:
        e.accepted = true
        if (i < 2) cajaSeg(i + 1).enfocar()
        break
      case Qt.Key_Up:
        e.accepted = true
        root.ajustarUnidad(i, 1)
        break
      case Qt.Key_Down:
        e.accepted = true
        root.ajustarUnidad(i, -1)
        break
      case Qt.Key_Return:
      case Qt.Key_Enter:
        e.accepted = true
        root.closeEditor(true)
        break
      case Qt.Key_Escape:
        e.accepted = true
        root.closeEditor(false)
        break
      // Cualquier otro carácter imprimible (mayúsculas, símbolos) se come: la
      // caja solo admite dígitos y, sin esto, el `TextInput` lo intentaría
      // insertar y el `validator` lo dejaría a medias.
      default:
        if (e.text && e.text.length === 1) e.accepted = true
        break
    }
  }

  // Teclear un dígito. Tres reglas, y las tres son de reloj:
  //  - La caja llena se SUSTITUYE en vez de crecer ("07" y luego "3" → "3").
  //  - Al llenarse, el foco pasa a la siguiente: escribir "0130" son 1 h 30 min
  //    sin tabular, que es justo lo que se viene a hacer.
  //  - El tope es el de la unidad (23 h, 59 min, 59 s): un "7" "5" en minutos
  //    se queda en 59 A LA VISTA, en vez de convertirse por la espalda en
  //    1 h 15 min sin que se note que se Tecleó otra cosa.
  function escribirDigito(i: int, d: string): void {
    var caja = cajaSeg(i)
    var t = caja.texto
    if (t.length >= 2) t = ""
    t += d
    var tope = editorBox.maximos[i]
    if (root.digitos(t) > tope) t = root.dosCifras(tope)
    caja.texto = t
    if (t.length >= 2 && i < 2) cajaSeg(i + 1).enfocar()
    else caja.enfocar()
  }

  // Borrar vacía la caja y, si ya estaba vacía, salta a la anterior y la vacía
  // también: corregir hacia atrás es lo que se hace en un reloj, y no hace
  // falta tabular para ello.
  function borrarCaja(i: int): void {
    var caja = cajaSeg(i)
    if (caja.texto !== "00") {
      caja.texto = "00"
      caja.enfocar()
    } else if (i > 0) {
      cajaSeg(i - 1).texto = "00"
      cajaSeg(i - 1).enfocar()
    }
  }

  // ↑↓ mueven la UNIDAD enfocada, no el valor entero: es lo mismo que los ± pero
  // en la caja donde está el cursor, y da la vuelta al valor siguiente al
  // pasarse. Pasa por `Chrono.setValue` para que el cambio quede guardado y
  // acotado por el tope del modo, y las cajas se rellenan con lo que quedó de
  // verdad (que es como se ve el acarreo: 59 m → 1 h 00 m).
  function ajustarUnidad(i: int, dir: int): void {
    Chrono.setValue(Math.max(0, root.leerCajas() + dir * editorBox.unidades[i]))
    root.llenarCajas()
    cajaSeg(i).enfocar()
  }

  // Las tres cajas por su número, para no repetir ids en cada función. La lista
  // vive en la RAÍZ y no dentro de la fila porque `Casilla` es una componente en
  // línea: no ve el ámbito del item que la instancia, y sí el de aquí.
  readonly property var cajas: [cajaH, cajaM, cajaS]

  function cajaSeg(i: int): var {
    return root.cajas[i]
  }

  // ── Foco de teclado ────────────────────────────────────────────────────────
  focus: root.opened
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    id: focusGuard
    interval: 60
    repeat: true
    running: root.opened && root.visible
    // Con el editor abierto NO se toca el foco: `activeFocus` es del ítem que lo
    // tiene, así que con el `TextInput` escribiendo, este guardia lo dispararía
    // cada 60 ms y le robaría el foco a mitad de teclear.
    onTriggered: {
      if (!root.opened || !root.visible || root.editing) return
      if (!root.activeFocus) root.forceActiveFocus()
    }
  }

  // ── Clic en el hueco: cierra sin arrancar ──────────────────────────────────
  MouseArea {
    anchors.fill: parent
    // Con el editor abierto el clic de fuera no cierra el panel: guarda y cierra
    // el editor, que es lo que se espera de un campo en línea. Cerrarlo todo de
    // golpe perdería la cuenta sin dar a leer lo que se acaba de escribir.
    onClicked: {
      if (root.editing) root.closeEditor(true)
      else Chrono.closeConfig()
    }
  }

  // ── Cabecera: título + chip de modo ────────────────────────────────────────
  Item {
    id: header
    anchors.top: parent.top
    anchors.topMargin: 11
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 22

    Text {
      id: title
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Lang.tr("chrono.title")
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    // Chip de modo: píldora con tinte accent; clic (o teclas 1/2) alterna entre
    // cuenta atrás y cronómetro. El glifo ↺ deja claro que es conmutable.
    Item {
      id: modeChip
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: modeLabel.implicitWidth + 34
      height: 22

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(Settings.accent, modeArea.containsMouse ? 0.26 : 0.14)
        border.color: Qt.alpha(Settings.accent, modeArea.containsMouse ? 0.7 : 0.42)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
      }
      Text {
        id: modeLabel
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        text: Chrono.modeLabel
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: Settings.foreground
        textFormat: Text.PlainText
      }
      Text {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: "↺"
        font.pixelSize: 11
        color: Qt.alpha(Settings.accent, 0.9)
        textFormat: Text.PlainText
      }
      MouseArea {
        id: modeArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.porFuera(); Chrono.cycleMode() }
      }
    }

    // Interruptor del sonido de fin. Va en la CABECERA y no al lado de los
    // controles de la cuenta porque no es un control de la cuenta: es una
    // preferencia de cómo avisa, y la cabecera es donde ya viven las otras
    // (el chip de modo). Así se llega con Mod+Shift+T, sin abrir nada más.
    //
    // Sin marco, solo el glifo, y apagado se ve más flojo: es un terciero al
    // lado del chip, no un botón más. Los glifos son los mismos de volumen que
    // ya usa OsdIcon (ph-speaker-high), con su pareja ph-speaker-slash.
    Item {
      id: soundToggle
      anchors.right: modeChip.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      width: 22
      height: 22

      Text {
        anchors.centerIn: parent
        text: Settings.timerSound ? Glyphs.speakerHigh : Glyphs.speakerOff
        font.family: Theme.fontPhosphor
        font.pixelSize: 14
        color: Qt.alpha(Settings.foreground,
          Settings.timerSound ? (soundArea.containsMouse ? 0.95 : 0.7) : 0.3)
        textFormat: Text.PlainText
        Behavior on color { ColorAnimation { duration: 140 } }
      }
      MouseArea {
        id: soundArea
        anchors.fill: parent
        anchors.margins: -3     // el glifo es pequeño: se hace fácil de pulsar
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        // `set` y no una asignación: es la vía que persiste a settings.json y
        // que ya usa Notifications para su silencio.
        onClicked: Settings.set("timerSound", !Settings.timerSound)
      }
    }
  }

  // ── Número grande + ± ──────────────────────────────────────────────────────
  // La fila ABSORBE el alto sobrante (se estira entre la cabecera y la fila
  // inferior) en vez de dejar un hueco muerto de 28 px pegado al borde de abajo:
  // el número y los ± quedan ópticamente centrados en el espacio libre y el
  // panel se ve equilibrado aunque se cambie islandTimerHeight.
  Item {
    id: bigRow
    anchors.top: header.bottom
    anchors.topMargin: 7
    anchors.bottom: bottomRow.top
    anchors.bottomMargin: 4
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad

    // El número grande va en TROZOS y no en un solo texto, para poder apagar las
    // unidades DE RELLENO, que es lo que dice de un vistazo qué parte de la
    // cuenta está puesta y qué no: en "01:45:00" solo hay una hora y tres
    // cuartos, y el ":00" de detrás no es un dato, es relleno. Un `Text` único no
    // puede, porque el color es de la línea entera. El separador va pegado a la
    // unidad que precede y se apaga CON ella, que es como se lee: la "00:" de
    // delante de "00:05:00" se atenúa entera, como el grupo que es.
    Row {
      id: bigNumber
      anchors.centerIn: parent
      spacing: 0
      visible: !root.editing

      Repeater {
        model: root.trozos
        delegate: Text {
          required property var modelData
          font.pixelSize: root.freeRun ? 26 : 30
          font.weight: Font.DemiBold
          color: modelData.off ? Qt.alpha(Settings.foreground, 0.3) : Settings.foreground
          text: modelData.t
          textFormat: Text.PlainText
        }
      }
    }

    // La zona de clic va como HERMANA del `Row`, y no dentro (donde estaba antes,
    // con el `Text` de siempre). Dentro, con `anchors.margins` negativos, el
    // `MouseArea` deja al `Row` sin colocar —medido: ancho 0 y los tres trozos
    // superpuestos en x 0, o sea el número amontonado y cortado a la derecha—
    // porque su tamaño se deriva del del `Row` y el del `Row` del suyo: un
    // positioner no puede depender de la geometría de sus hijos. Como hermano
    // solo depende de la geometría del `Row`, que para entonces ya está hecha.
    // El margen negativo sigue estando, y hace falta: apuntar a un número de
    // 30 px para abrir un campo es una prueba de puntería.
    MouseArea {
      anchors.horizontalCenter: bigNumber.horizontalCenter
      anchors.verticalCenter: bigNumber.verticalCenter
      width: bigNumber.width + 16
      height: bigNumber.height + 16
      visible: !root.editing
      hoverEnabled: true
      cursorShape: Qt.IBeamCursor
      onClicked: root.openEditor()
    }

    // El editor, en el MISMO sitio y con la misma tipografía que el número: al
    // abrirse no da un salto de sitio, que es lo que hace que parezca un campo
    // y no otra cosa.
    Item {
      id: editorBox
      anchors.centerIn: parent
      width: 190
      height: 42
      visible: root.editing

      // Cuánto vale cada caja en segundos, y hasta dónde llega. Son las reglas
      // de un reloj (23 h, 59 min, 59 s), y van en el editor y no en Chrono
      // porque son de escribir, no de contar.
      readonly property var unidades: [3600, 60, 1]
      readonly property var maximos: [23, 59, 59]

      // Una caja de dos cifras. Se declara en línea y se instancia tres veces,
      // como el `TimeField` del EventEditor: el bloque entero (el `TextInput`, su
      // raya, el clic y el teclado) sale de aquí una vez, y las tres cajas solo
      // se diferencian en el número de unidad que llevan.
      component Casilla: Item {
        id: caja
        property int indice: 0
        // Cuánto deja el `Row` entre caja y caja. Lo pone quien instancia (y no
        // la propia caja) porque una componente en línea no ve al `Row` que la
        // contiene, y el separador se coloca justo en ese hueco.
        property int hueco: 2
        readonly property bool activa: campo.activeFocus
        property alias texto: campo.text
        // Lo que vale esta caja. Va por el valor y no por el texto porque el
        // texto puede ser de un solo dígito mientras se teclea ("0"), y lo que
        // dice si hay algo puesto es el valor, no lo que se haya tecleado.
        readonly property int valor: {
          var n = parseInt(campo.text)
          return isNaN(n) || n < 0 ? 0 : n
        }
        // Si no hay nada PUESTO delante: todas las cajas de la izquierda valen
        // cero. Es la misma regla que la del número grande (`Chrono.parts` apaga
        // una unidad cuando no hay nada escrito delante, y no cuando vale cero
        // sin más), y tiene que ser la misma para que las cajas y el número no
        // digan cosas distintas de la misma cuenta.
        //
        // O sea, al revés: el 00 de relleno de "00:45" se apaga, y los 00 de
        // "01:00" o de "01:45:00" NO, porque las horas sí están puestas y
        // esos minutos y segundos valen cero de verdad. Con la regla de "mira
        // solo la caja de al lado" (que es la que había antes) "01:00:00"
        // apagaba los segundos, que es justo el caso que no debe apagarse.
        readonly property bool sinNadaDelante: {
          for (var i = 0; i < caja.indice; i++) {
            var n = parseInt(root.cajas[i].texto)
            if (!isNaN(n) && n !== 0) return false
          }
          return true
        }
        readonly property bool enCero: caja.valor === 0 && caja.sinNadaDelante
        // El teclado no se atiende dentro del componente (una componente en
        // línea no ve el ámbito de fuera): se emite hacia arriba.
        signal tecla(int indice, var evento)

        // 44 y no lo justo: "00" a 30 px DemiBold mide 40 clavados en esta fuente,
        // y una cifra cortada a media es peor que una caja un poco hueca. Las
        // tres más los dos huecos de los separadores miden 152 de los 190 de la
        // caja, así que no se salen ni se pisan con los ±.
        width: 44
        height: 42

        function enfocar(): void {
          campo.forceActiveFocus()
        }

        TextInput {
          id: campo
          anchors.fill: parent
          horizontalAlignment: TextInput.AlignHCenter
          verticalAlignment: TextInput.AlignVCenter
          font.pixelSize: 30
          font.weight: Font.DemiBold
          // Tres intensidades, y cada una dice UNA cosa:
          //   · la enfocada va a pleno brillo: es donde se está escribiendo, y
          //     hace falta verlo porque el texto se sustituye entero y no hay
          //     ni cursor ni selección que lo digan (la raya de abajo también
          //     lo dice, pero de paso).
          //   · una unidad de relleno (enCero: a "00" y sin nada delante) se
          //     apaga del todo: de esa parte de la cuenta no hay nada escrito.
          //     Ojo con lo que esto NO apaga: los 00 de "01:00" o de "01:45:00",
          //     porque las horas sí están puestas y esos segundos y minutos valen
          //     cero de verdad. Lo mismo que el número grande, que se apaga con
          //     la misma regla.
          //   · una unidad con un número puesto se apaga un poco, solo para no
          //     competir con la que se está escribiendo.
          color: caja.activa ? Settings.foreground
            : caja.enCero ? Qt.alpha(Settings.foreground, 0.22)
            : Qt.alpha(Settings.foreground, 0.62)
          Behavior on color { ColorAnimation { duration: 120 } }
          clip: true
          // SOLO se ve: el texto lo pone `root.escribirDigito`, que además
          // decide el salto a la caja siguiente y el tope de la unidad. Con
          // `readOnly` no hace falta depender de en qué orden se reparten la
          // tecla el `Keys` del campo y el campo mismo, que es un detalle de Qt
          // que no quiero tener que recordar para que las cifras no se dupliquen.
          // Sin `textFormat` (esa propiedad es de `Text`) y sin `selectByMouse`:
          // el clic lo atiende el `MouseArea` de debajo, que enciende la caja
          // entera y no solo donde caiga el dígito.
          readOnly: true
          // El texto se sustituye entero, así que no hay nada que seleccionar.
          selectionColor: "transparent"
          Keys.onPressed: (e) => caja.tecla(caja.indice, e)
        }

        // Raya de abajo: accent en la caja activa, apagada en las demás. Marca
        // el campo sin envolverlo en un marco, como ya hacía la versión de un
        // solo campo.
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          width: parent.width
          height: 2
          radius: 1
          color: caja.activa ? Qt.alpha(Settings.accent, 0.9)
            : Qt.alpha(Settings.foreground, 0.16)
          Behavior on color { ColorAnimation { duration: 120 } }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.IBeamCursor
          onClicked: caja.enfocar()
        }

        // El separador va en el HUECO que deja el `Row`, centrado en él, y no
        // pegado a la derecha de la caja: el `Row` mide solo la caja, así que un
        // separador anclado a su borde se sale de la caja y acaba dibujado
        // ENCIMA de los dígitos de la siguiente. Por eso el hueco tiene que
        // entrarle entero (10 px) y no ser un detalle de dos.
        Text {
          x: parent.width + (caja.hueco - implicitWidth) / 2
          anchors.verticalCenter: parent.verticalCenter
          // Tres píxeles más arriba de lo que pide el centro: los dos puntos de
          // la fuente se reparten alrededor de la mitad de la altura de x, que
          // es más baja que el centro de las cifras, y en un reloj eso se nota.
          anchors.verticalCenterOffset: -3
          text: ":"
          font.pixelSize: 30
          font.weight: Font.DemiBold
          color: Qt.alpha(Settings.foreground, 0.45)
          visible: caja.indice < 2
          textFormat: Text.PlainText
        }
      }

      Row {
        id: fila
        anchors.centerIn: parent
        spacing: 10

        Casilla { id: cajaH; indice: 0; hueco: fila.spacing; onTecla: (i, e) => root.teclaDeCaja(i, e) }
        Casilla { id: cajaM; indice: 1; hueco: fila.spacing; onTecla: (i, e) => root.teclaDeCaja(i, e) }
        Casilla { id: cajaS; indice: 2; hueco: fila.spacing; onTecla: (i, e) => root.teclaDeCaja(i, e) }
      }
    }

    // Cuña de cuenta atrás bajo el número: en rojo al llegar a 0 (aunque la
    // config solo se abra con una cuenta ya terminada).
    Rectangle {
      anchors.horizontalCenter: bigNumber.horizontalCenter
      anchors.top: bigNumber.bottom
      anchors.topMargin: 2
      width: 3
      height: 3
      radius: 1.5
      color: Qt.alpha(Chrono.finished ? Theme.danger : Settings.accent,
        Chrono.finished ? 0.9 : 0.35)
      visible: Chrono.active
      Behavior on color { ColorAnimation { duration: 200 } }
    }

    // Stepper − (izquierda). Mismo lenguaje que el resto: botón redondo con el
    // signo dibujado como texto (sin icon-font, como los chevrons del selector
    // de fondos). Ahora hay ± en los dos modos: en cronómetro editan el
    // objetivo, y el paso (una hora) es lo que hace falta para quitar el
    // objetivo entero de un `−`.
    Item {
      id: minusBtn
      width: 30
      height: 30
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter

      Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(Settings.foreground, minusArea.containsMouse ? 0.12 : 0.05)
        Behavior on color { ColorAnimation { duration: 120 } }
      }
      Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -1
        text: "−"
        font.pixelSize: 17
        font.weight: Font.DemiBold
        color: minusArea.containsMouse ? Settings.foreground : Settings.muted
        textFormat: Text.PlainText
      }
      MouseArea {
        id: minusArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.porFuera(); Chrono.adjust(-1) }
      }
    }

    // Stepper + (derecha): el paso NO es fijo, crece con la magnitud (ver
    // Chrono.stepSec), así que el mismo botón pasa de minutos a horas según lo que
    // haya puesto. El número grande y sus presets siguen siendo la vía fina.
    Item {
      id: plusBtn
      width: 30
      height: 30
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter

      Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: Qt.alpha(Settings.foreground, plusArea.containsMouse ? 0.12 : 0.05)
        Behavior on color { ColorAnimation { duration: 120 } }
      }
      Text {
        anchors.centerIn: parent
        text: "+"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: plusArea.containsMouse ? Settings.foreground : Settings.muted
        textFormat: Text.PlainText
      }
      MouseArea {
        id: plusArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.porFuera(); Chrono.adjust(1) }
      }
    }
  }

  // ── Fila inferior: presets (o pista) + arrancar ────────────────────────────
  // Anclada ABAJO (no encadenada a bigRow): es la fila que cierra el panel, así
  // que es la que debe respetar el borde inferior sea cual sea el alto.
  Item {
    id: bottomRow
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 14
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 28

    // Los presets, en columna. La lista sale del servicio porque cambia con el
    // modo: minutos en cuenta atrás, y en cronómetro lo que se mide una sesión
    // (ver Chrono.presets). Son cinco y van apretados: 12 px de aire en cada
    // chip (los 20 de cuando eran cuatro) y 3 entre ellos, que con "1h45" midiendo
    // 26 px es lo que deja los 14 px de respiro antes del botón de arrancar.
    Row {
      id: presetRow
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: 3
      visible: Chrono.showPresets && !root.editing

      Repeater {
        model: Chrono.presets
        delegate: Item {
          required property var modelData
          // Lo seleccionado es el valor del MODO, no la duración: en cronómetro
          // es el objetivo. Por eso se comparan contra `editSec` y no contra
          // `durationSec` (que en cronómetro no tiene nada que ver).
          readonly property bool sel: Chrono.editSec === modelData

          // 12 de aire a los lados: lo justo para que la ficha no se ciña al
          // glifo. Con cinco fichas, y "1h45" de 26 px, con 20 no entraban.
          width: presetText.implicitWidth + 12
          height: 26

          Rectangle {
            anchors.fill: parent
            radius: 13
            color: parent.sel ? Qt.alpha(Settings.accent, 0.20)
              : Qt.alpha(Settings.foreground, presetArea.containsMouse ? 0.10 : 0.05)
            border.color: parent.sel ? Qt.alpha(Settings.accent, 0.6)
              : Qt.alpha(Settings.foreground, 0.10)
            border.width: 1
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }
          }
          Text {
            id: presetText
            anchors.centerIn: parent
            text: Chrono.presetLabel(modelData)
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: parent.sel ? Settings.accent
              : (presetArea.containsMouse ? Settings.foreground : Settings.muted)
            textFormat: Text.PlainText
          }
          MouseArea {
            id: presetArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Chrono.setValue(modelData)
          }
        }
      }
    }

    // Solo en el cronómetro SIN objetivo: el hueco lleva la explicación, que es
    // lo que no puede decir una fila de horas. De aquí se sale escribiendo un
    // tiempo (clic en el número), con `+` (que pone 1 h de golpe) o escribiendo
    // un 0 para quitar el objetivo.
    Text {
      anchors.left: parent.left
      anchors.right: startBtn.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      visible: !Chrono.showPresets && !root.editing
      text: Lang.tr("chrono.freeRun")
      font.pixelSize: 11
      color: Settings.muted
      elide: Text.ElideRight
      textFormat: Text.PlainText
    }

    // Con el editor abierto la fila se dedica a lo único que no se ve solo en
    // pantalla: que las flechas cambian de caja y que ↑↓ las ajustan. (Con el
    // campo de texto suelto eran las formas que se entendían; con tres cajas esas
    // formas ya están a la vista, y esto es lo que no.)
    Text {
      anchors.left: parent.left
      anchors.right: startBtn.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      visible: root.editing
      text: Lang.tr("chrono.keysHint")
      font.pixelSize: 11
      color: Settings.muted
      elide: Text.ElideRight
      textFormat: Text.PlainText
    }

    // Botón de arrancar / pausar-reanudar. Es la acción principal: relleno
    // accent. Si ya hay una cuenta, muestra la acción que toca en su lugar
    // (pausar si corre, reanudar si está quieta) y, si terminó, descartarla.
    Item {
      id: startBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      // Ancho FIJO (no se mide el texto): el botón vive a la derecha y su
      // tamaño no debe depender del glifo/etiqueta que lleva dentro.
      width: 100
      height: 28

      readonly property color tint: Chrono.finished ? Theme.danger : Settings.accent

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(startBtn.tint, startArea.containsMouse ? 0.34 : 0.22)
        border.color: Qt.alpha(startBtn.tint, startArea.containsMouse ? 0.8 : 0.5)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 120 } }
      }
      // Glifo + etiqueta centrados juntos: Glyphs.play / Glyphs.pause, de
      // Phosphor-Bold, los MISMOS que usan los controles del reproductor; un
      // ✕ de texto para descartar el aviso de fin.
      Row {
        anchors.centerIn: parent
        spacing: 5

        Text {
          id: startGlyph
          anchors.verticalCenter: parent.verticalCenter
          text: Chrono.finished ? "✕"
            : Chrono.running ? Glyphs.pause
            : Glyphs.play
          font.family: Chrono.finished ? "" : Theme.fontPhosphor
          font.pixelSize: Chrono.finished ? 12 : 13
          color: startBtn.tint
          textFormat: Text.PlainText
        }
        Text {
          id: startLabel
          anchors.verticalCenter: parent.verticalCenter
          text: Chrono.finished ? Lang.tr("chrono.dismiss")
            : Chrono.running ? Lang.tr("chrono.pause")
            : Chrono.active ? Lang.tr("chrono.resume")
            : Lang.tr("chrono.start")
          font.pixelSize: 11
          font.weight: Font.DemiBold
          color: startBtn.tint
          textFormat: Text.PlainText
        }
      }
      MouseArea {
        id: startArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          root.porFuera()
          if (Chrono.finished) Chrono.dismiss()
          else Chrono.toggleRun()
        }
      }
    }
  }

  // ── Teclado (ver cabecera) ─────────────────────────────────────────────────
  // CON EL EDITOR ABIERTO TODO ESTO SE APAGA. No es una precaución teórica: los
  // `Keys` de un ancestro también ven las teclas que van al `TextInput` que tiene
  // el foco, así que sin esta guarda el "1" de las horas se comería el atajo de
  // cuenta atrás, el RePág cambiaría la duración a mitad de palabra y Escape
  // cerraría el panel en vez de cancelar la edición. Va primero en cada uno.
  Keys.onEscapePressed: (e) => { if (root.opened && !root.editing) { e.accepted = true; Chrono.closeConfig() } }
  Keys.onUpPressed: (e) => { if (root.opened && !root.editing) { e.accepted = true; Chrono.adjust(1) } }
  Keys.onDownPressed: (e) => { if (root.opened && !root.editing) { e.accepted = true; Chrono.adjust(-1) } }
  // Keys no expone onPageUpPressed/onPageDownPressed (sí flechas, Return,
  // Espacio y Escape): las páginas se atienden en onPressed, igual que
  // hace Island para el calendario. `adjust(5)` es el paso grande: cinco veces
  // el paso que toque (5 min por debajo de 10 min, media hora por encima de la
  // hora, 5 h en cronómetro).
  Keys.onLeftPressed: (e) => { if (root.opened && !root.editing) { e.accepted = true; root.stepPreset(-1) } }
  Keys.onRightPressed: (e) => { if (root.opened && !root.editing) { e.accepted = true; root.stepPreset(1) } }
  Keys.onReturnPressed: (e) => {
    if (!root.opened || root.editing) return
    e.accepted = true
    if (Chrono.finished) Chrono.dismiss(); else Chrono.toggleRun()
  }
  Keys.onSpacePressed: (e) => {
    if (!root.opened || root.editing) return
    e.accepted = true
    if (Chrono.finished) Chrono.dismiss(); else Chrono.toggleRun()
  }
  Keys.onPressed: (e) => {
    if (!root.opened || root.editing) return
    if (e.key === Qt.Key_1) { e.accepted = true; Chrono.setMode("countdown") }
    else if (e.key === Qt.Key_2) { e.accepted = true; Chrono.setMode("stopwatch") }
    else if (e.key === Qt.Key_PageUp) { e.accepted = true; Chrono.adjust(5) }
    else if (e.key === Qt.Key_PageDown) { e.accepted = true; Chrono.adjust(-5) }
  }

  // Preset anterior/siguiente del que hay puesto, ciclado (como el carrusel del
  // selector de fondos: el primero de la lista si no hay ninguno). La lista y el
  // valor son los del MODO, así que en cronómetro las flechas van por las horas
  // y, si no hay objetivo, dan el primer preset de horas. Con el 1 h 45 de serie
  // puesto, la flecha derecha salta al 1 h 45 y la izquierda al 45 min.
  function stepPreset(dir: int): void {
    var list = Chrono.presets
    var idx = list.indexOf(Chrono.editSec)
    if (idx < 0) { Chrono.setValue(dir > 0 ? list[0] : list[list.length - 1]); return }
    Chrono.setValue(list[(idx + dir + list.length) % list.length])
  }
}
