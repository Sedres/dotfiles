import QtQuick

import qs.services

// Panel de CONFIGURACIÓN del grabador: vive en el pill central (estado "record"
// de Island.qml), lo abre Mod+Shift+R. Al pulsar el círculo el panel se recoge y
// el pill se queda con la cara de la grabación (Island.qml/faceBox). El otro
// contenido de ese mismo estado es RecordOptions, el panel de control.
//
// La idea de la que sale todo: esto no es un formulario de ajustes, es el MANDO de
// una cámara. Por eso lo único grande es el obturador —el círculo rojo a la
// izquierda, con el mismo punto que lleva el pill— y todo lo demás son tres cosas
// ordenadas por lo que importan, no por donde tocaba ponerlas:
//
//   1. QUÉ se graba: los tres modos como tres FICHAS iguales en el centro de la
//      derecha, y el nombre DENTRO de la ficha, debajo de su dibujo. Una ficha es
//      un dibujo de lo que se captura (la pantalla entera, un rectángulo, una
//      ventana), así que el nombre va en ella y no al lado como una fila de menú.
//   2. QUÉ va a pasar: una línea encima de las fichas. En pantalla completa es poco
//      más que una confirmación ("toda la pantalla"), y en los otros dos modos es
//      lo único que explica que al pulsar el círculo se abra un overlay en vez de
//      empezar a grabar ya. También es donde sale el error, si lo hay.
//   3. CÓMO se graba: al pie de la derecha, debajo de una raya: los fotogramas y
//      los dos micros. Son cosas que se tocan una vez y se olvidan, y por eso
//      van en el pie y no compitiendo con el obturador ni con las fichas.
//
// Lo que NO hay, y es deliberado: una barra de acción a todo lo ancho. Con el
// círculo a la izquierda la acción ya no necesita el ancho entero, y esa barra era
// precisamente lo que hacía que esto pareciera un formulario de ajustes en vez de
// un grabador.
//
// La rejilla (Settings.islandRecordWidth/Height, 320×172) deja 16 de aire a los
// lados y reparte el alto en dos columnas que van de 41 a 150 las dos, y por eso
// el panel parece encuadrado:
//   cabecera 14..33
//   izquierda: círculo 41..131 (90 de ancho) · "Grabar" 137..150
//   derecha:   qué pasa 41..55 · fichas 58..118 · raya 127 · pie 131..150
// Las dos columnas: 16 de pad + 90 del círculo + 20 de separación + 178 de la
// derecha + 16 de pad = 320. Y el círculo y su etiqueta están donde los deja
// RecordOptions, el otro contenido de este mismo estado: los dos paneles comparten
// retícula para que saltar de uno al otro no mueva nada, solo cambie lo de dentro.
//
// Tamaño FIJO y centrado, como el panel del temporizador y el selector de fondos:
// el contenido no se relaea durante el morph, lo va revelando la cápsula con su
// clip.
//
// Teclado: IslandWindow concede el teclado exclusive mientras Record.menuOpen,
// así que estas teclas funcionan al abrir, sin clic previo. Sin QML Shortcut: su
// destructor segfaulta en el teardown de Qt 6.11; el foco + Keys es el patrón ya
// usado en ChronoPanel/PowerMenu.
//   1 = pantalla · 2 = región · 3 = ventana · Intro/Espacio = grabar o parar
//   ←/→ = otros fotogramas · Escape = cerrar
Item {
  id: root

  readonly property bool opened: Record.menuOpen
  readonly property int pad: 16

  width: Settings.islandRecordWidth
  height: Settings.islandRecordHeight
  anchors.centerIn: parent

  // Glifos de Phosphor-Bold, el idioma de iconos de la shell. Viven en Glyphs,
  // que es donde está la tabla `cmap` de la Phosphor-Bold instalada (el mapa
  // oficial nombre→punto de la v2): un glifo que sale como cajita vacía es peor
  // que no usar ninguno, y ahí ya no hace falta fiarse de la memoria.

  // Los tres modos con su glifo, en el orden en que se ofrecen: pantalla, la de
  // serie, primero. ph-monitor para la pantalla, ph-crop para la región (es una
  // herramienta de recortar un rectángulo, justo lo que se hace) y ph-app-window
  // para la ventana (un marco con barra de título, no un cuadrado anónimo).
  readonly property var modos: [
    { mode: "screen", label: Lang.tr("rec.mode.screen"), glyph: String.fromCodePoint(0xE32E) },
    { mode: "region", label: Lang.tr("rec.mode.region"), glyph: String.fromCodePoint(0xE1D4) },
    { mode: "window", label: Lang.tr("rec.mode.window"), glyph: String.fromCodePoint(0xE5DA) }
  ]

  // Los tres fotogramas de la lista más el que hay puesto si no está en ella. Lo
  // segundo solo pasa cuando se fijó un número suelto por IPC (`rec fps 25`), y
  // hace falta: un panel que esconde el valor con el que se está grabando
  // miente. Sale como una cuarta cifra más, con la que también se puede pulsar.
  readonly property var fpsValues: {
    var l = Record.fpsList.slice()
    if (l.indexOf(Record.fps) < 0) l.push(Record.fps)
    return l
  }

  // El rojo de grabación es `Theme.recording`, el mismo que usa Chrono para su
  // aviso de fin, así que "esto va en rojo" significa lo mismo en toda la shell.
  // Antes cada panel del grabador declaraba el suyo y podían divergir.
  readonly property color recColor: Theme.recording

  // ¿El círculo graba, para o no hace nada? Sin wf-recorder no hace nada, y por
  // eso sale apagado en vez de fingir que funciona.
  readonly property bool canRun: Record.available
  readonly property bool selecting: Record.isRegion || Record.isWindow

  // Las dos columnas. El círculo a la izquierda y las fichas a su derecha, con 20
  // de por medio: los bordes de la columna derecha y el del círculo comparten los
  // 16 de `pad` de arriba, abajo, izquierda y derecha, y por eso el panel se ve
  // encuadrado.
  readonly property int circleW: 90
  readonly property int colGap: 20
  readonly property int colX: pad + circleW + colGap
  readonly property int colW: width - pad - colX

  // ── Foco de teclado ────────────────────────────────────────────────────────
  focus: root.opened
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: root.opened
    onTriggered: { if (root.opened && !root.activeFocus) root.forceActiveFocus() }
  }

  // ── Clic en el hueco: cierra sin grabar ────────────────────────────────────
  MouseArea {
    anchors.fill: parent
    onClicked: Record.closeMenu()
  }

  // ── Cabecera: qué es esto y dónde va a parar ───────────────────────────────
  // Solo dos cosas, y por eso cabe sin gritar: el nombre del panel y la CARPETA de
  // destino, pegada a la derecha con `ElideLeft` porque lo que identifica un
  // destino es la FINAL del path (`…/Vídeos`), que es justo lo que se pierde si se
  // recorta por la derecha. Los ajustes que se tocan están en el pie, con su
  // sitio y no encajonados aquí con el resto.
  Item {
    id: header
    anchors.top: parent.top
    anchors.topMargin: 14
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 19

    Text {
      id: title
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Lang.tr("rec.title")
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    Text {
      anchors.left: title.right
      anchors.leftMargin: 12
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: Record.dir
      font.pixelSize: 10
      color: Qt.alpha(Settings.muted, 0.85)
      elide: Text.ElideLeft
      textFormat: Text.PlainText
    }
  }

  // ── El círculo de grabar ───────────────────────────────────────────────────
  // Lo único que se pulsa siempre, y por eso lo único grande. Con el punto rojo
  // del pill, no con un triángulo de "play": si ves el punto en el pill estás
  // grabando, y aquí el botón es el que lo pone.
  Item {
    id: recCircle
    width: root.circleW
    height: width
    anchors.top: header.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.pad

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: root.canRun
        ? Qt.alpha(root.recColor, area.containsMouse ? 0.24 : 0.14)
        : Qt.alpha(Settings.foreground, 0.05)
      border.color: root.canRun
        ? Qt.alpha(root.recColor, area.containsMouse ? 0.85 : 0.5)
        : Qt.alpha(Settings.foreground, 0.12)
      border.width: 2
      Behavior on color { ColorAnimation { duration: 120 } }
      Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    // El punto. Grande (24 px) y centrado, que es lo que hace que un círculo
    // rojo se lea como "grabar" y no como un adorno.
    Rectangle {
      anchors.centerIn: parent
      width: 24
      height: 24
      radius: 12
      color: root.recColor
      visible: !Record.active
      opacity: root.canRun ? 1 : 0.4
    }

    // Parando ya no es un punto: es el ✕ de "se acabó esto" de toda la shell.
    Text {
      anchors.centerIn: parent
      visible: Record.active
      text: Glyphs.close
      font.family: Theme.fontPhosphor
      font.pixelSize: 26
      color: root.recColor
      textFormat: Text.PlainText
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: root.canRun ? Qt.PointingHandCursor : Qt.ArrowCursor
      enabled: root.canRun
      onClicked: root.accion()
    }
  }

  // Lo que hace el círculo, debajo y en el mismo rojo. Con el modo región o
  // ventana NO dice "Elegir": el círculo siempre es grabar, y lo que cambia al
  // pulsar es que antes hay que dibujar el rectángulo o elegir la ventana, que es
  // justo lo que dice la línea de al lado. Un botón que cambia de nombre según el
  // contexto obliga a leerlo antes de pulsarlo.
  Text {
    anchors.top: recCircle.bottom
    anchors.topMargin: 6
    anchors.horizontalCenter: recCircle.horizontalCenter
    width: 120
    horizontalAlignment: Text.AlignHCenter
    text: Record.active ? Lang.tr("rec.stop") : Lang.tr("rec.record")
    font.pixelSize: 11
    font.weight: Font.DemiBold
    color: !root.canRun ? Qt.alpha(Settings.foreground, 0.3)
      : (Record.active ? root.recColor : Settings.foreground)
    textFormat: Text.PlainText
  }

  // ── Qué va a pasar, o qué ha fallado ───────────────────────────────────────
  // Una sola línea encima de las fichas, y por orden de gravedad: sin codificador
  // el comando exacto (para no ir a buscarlo), si falló algo la última línea que
  // escribió wf-recorder, que es donde está la causa, y si no lo que va a pasar
  // según el modo, que en región y ventana es la única forma de saber que al
  // pulsar el círculo se abre el overlay y no se empieza a grabar ya.
  Text {
    id: hint
    anchors.top: header.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 14
    verticalAlignment: Text.AlignVCenter
    text: !Record.probed ? Lang.tr("rec.checking")
      : !Record.available ? Record.installHint
      : Record.error !== "" ? Record.error
      : root.selecting
        ? (Record.isWindow ? Lang.tr("rec.pickWindow") : Lang.tr("rec.dragRect"))
        : Lang.tr("rec.allScreen")
    font.pixelSize: 11
    color: (!Record.available || Record.error !== "") ? Theme.danger : Settings.muted
    elide: Text.ElideRight
    textFormat: Text.PlainText
  }

  // ── Los tres modos, como tres fichas ──────────────────────────────────────
  // Fichas y no filas de menú: lo que hay que elegir es una de tres cosas del
  // mismo tamaño, y una ficha con borde se lee como "un encuadre" —la pantalla
  // entera, un rectángulo, una ventana—, que es literalmente lo que se elige. Las
  // tres se ven a la vez, con la misma medida y el mismo sitio, y la puesta se
  // marca con el borde y el color, no tapando las otras dos. Se bloquean con una
  // grabación en marcha por lo mismo que los fotogramas: el fichero que se está
  // escribiendo no puede cambiar a mitad, y el panel de control lo nombra.
  Row {
    id: modeRow
    anchors.top: hint.bottom
    anchors.topMargin: 3
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    spacing: 8

    Repeater {
      model: root.modos
      delegate: Item {
        id: card
        required property var modelData
        readonly property bool sel: Record.mode === card.modelData.mode
        readonly property bool lock: Record.active

        width: (root.colW - 16) / 3
        height: 60

        Rectangle {
          anchors.fill: parent
          radius: 12
          color: card.sel ? Qt.alpha(Settings.accent, 0.12)
            : (cardArea.containsMouse ? Qt.alpha(Settings.foreground, 0.07)
                                      : Qt.alpha(Settings.foreground, 0.035))
          border.width: 1.5
          border.color: card.sel ? Qt.alpha(Settings.accent, 0.85)
            : Theme.silhouette(Settings.foreground)
          Behavior on color { ColorAnimation { duration: 120 } }
          Behavior on border.color { ColorAnimation { duration: 120 } }
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          y: 8
          text: card.modelData.glyph
          font.family: Theme.fontPhosphor
          font.pixelSize: 21
          color: card.sel ? Settings.accent
            : (card.lock ? Qt.alpha(Settings.muted, 0.45) : Settings.muted)
          textFormat: Text.PlainText
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 10
          text: card.modelData.label
          font.pixelSize: 10
          font.weight: Font.DemiBold
          color: card.sel ? Settings.accent
            : (card.lock ? Qt.alpha(Settings.muted, 0.5) : Settings.foreground)
          textFormat: Text.PlainText
        }
        MouseArea {
          id: cardArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: card.lock ? Qt.ArrowCursor : Qt.PointingHandCursor
          enabled: !card.lock
          onClicked: Record.setMode(card.modelData.mode)
        }
      }
    }
  }

  // ── El pie: con qué calidad y con qué sonido ───────────────────────────────
  // Una raya y debajo los tres ajustes, en el único sitio donde no estorban: son
  // cosas que se cambian una vez y se olvidan, así que van al pie y no en la
  // cabecera, que se queda con lo que hay que leer (qué es esto y dónde acaba).
  Rectangle {
    id: rule
    anchors.top: modeRow.bottom
    anchors.topMargin: 9
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 1
    color: Qt.alpha(Settings.foreground, 0.1)
  }

  Item {
    id: footer
    anchors.top: rule.bottom
    anchors.topMargin: 4
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 19

    // Los fotogramas, con los TRES valores a la vista. Antes eran una píldora con
    // la cifra, y el clic pasaba a la otra sin más explicación: eso no es un
    // selector, es un adorno del que hay que acordarse. Aquí las tres cifras son
    // las opciones, se pulsa la que se quiere y la puesta lo dice con el color y
    // con un rayito debajo, que es el mismo lenguaje de las pestañas de un
    // navegador: lo más discreto que dice "de estos tres, este". La palabra "fps"
    // no es decorativa: tres números al lado de dos iconos no se sabe lo que son.
    Item {
      id: fpsGroup
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: fpsWord.implicitWidth + 5 + cells.width
      height: 19
      opacity: Record.active ? 0.45 : 1

      Text {
        id: fpsWord
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: "fps"
        font.pixelSize: 9
        color: Qt.alpha(Settings.muted, 0.7)
        textFormat: Text.PlainText
      }

      Row {
        id: cells
        anchors.left: parent.left
        anchors.leftMargin: parent.width - width
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Repeater {
          model: root.fpsValues
          delegate: Item {
            id: cell
            required property var modelData
            readonly property bool sel: Record.fps === cell.modelData

            width: num.implicitWidth + 6
            height: 19

            Text {
              id: num
              anchors.centerIn: parent
              text: String(cell.modelData)
              font.pixelSize: 10
              font.weight: Font.DemiBold
              color: cell.sel ? Settings.accent
                : (cellArea.containsMouse ? Settings.foreground : Qt.alpha(Settings.muted, 0.9))
              textFormat: Text.PlainText
            }
            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: 1
              width: num.implicitWidth
              height: 1.5
              radius: 0.75
              color: Settings.accent
              visible: cell.sel
            }
            MouseArea {
              id: cellArea
              anchors.fill: parent
              hoverEnabled: true
              enabled: !Record.active
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: Record.setFps(cell.modelData)
            }
          }
        }
      }
    }

    // Los dos micros, el del sistema y el micrófono, juntos y hablando el mismo
    // idioma: glifo normal puesto, glifo tachado y más flojo apagado. Son
    // preferencias de CÓMO se graba, no acciones, y por eso son glifos sueltos y
    // no botones.
    //
    // NO son las dos cosas, y por eso solo una se apaga con la grabación en
    // marcha. El micrófono va en un ffmpeg aparte (ver Record.qml), así que se
    // quita en el acto y el interruptor no puede quedarse diciendo «puesto»
    // mientras sigue grabando la voz. El audio del sistema lo mete el
    // wf-recorder que ya está escribiendo el vídeo, y a un proceso en marcha no se
    // le quita una pista: ese glifo se apaga y flojea, que es lo que puede
    // ofrecer de verdad. Los fotogramas, igual, y por el mismo motivo. El
    // interruptor del micro se repite en el panel de CONTROL, que es el que está
    // en pantalla mientras se graba, para poder apagar la voz sin venir aquí.
    Item {
      id: audioRow
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: micToggle.width + 4 + soundToggle.width
      height: 19

      // ph-microphone para puesto y ph-microphone-slash para apagado, que es la
      // pareja del altavoz de al lado: los dos se leen como "de esta pista no hay
      // nada" sin tener que saber qué dibujo significa qué.
      Item {
        id: micToggle
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 19

        Text {
          anchors.centerIn: parent
          text: Record.mic ? Glyphs.mic : Glyphs.micOff
          font.family: Theme.fontPhosphor
          font.pixelSize: 15
          color: Record.mic
            ? (micArea.containsMouse ? Settings.foreground : Settings.muted)
            : Qt.alpha(Settings.foreground, 0.32)
          textFormat: Text.PlainText
        }
        // Sin `enabled: !Record.active`, al revés que el de al lado: apagar el
        // micro con la grabación en marcha es de verdad lo que hace (para en el
        // acto el ffmpeg que la está capturando), y un interruptor que no
        // responde mientras se ve puesto es peor que no tenerlo.
        MouseArea {
          id: micArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: Record.toggleMic()
        }
      }

      Item {
        id: soundToggle
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 19
        // El flojeo va AQUÍ y no en la fila entera, que ahora aloja un glifo que
        // sí se puede cambiar con la grabación en marcha (ver el comentario de
        // arriba).
        opacity: Record.active ? 0.45 : 1

        Text {
          anchors.centerIn: parent
          text: Record.audio ? Glyphs.speakerHigh : Glyphs.speakerOff
          font.family: Theme.fontPhosphor
          font.pixelSize: 15
          color: Record.audio
            ? (soundArea.containsMouse ? Settings.foreground : Settings.muted)
            : Qt.alpha(Settings.foreground, 0.32)
          textFormat: Text.PlainText
        }
        MouseArea {
          id: soundArea
          anchors.fill: parent
          hoverEnabled: true
          enabled: !Record.active
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: Record.toggleAudio()
        }
      }
    }
  }

  // ── Teclado (ver cabecera) ─────────────────────────────────────────────────
  Keys.onEscapePressed: (e) => { if (root.opened) { e.accepted = true; Record.closeMenu() } }
  Keys.onReturnPressed: (e) => { if (root.opened) { e.accepted = true; root.accion() } }
  Keys.onSpacePressed: (e) => { if (root.opened) { e.accepted = true; root.accion() } }
  // Keys no expone onPageUpPressed/onPageDownPressed, pero las flechas sí, y es
  // justo lo que interesa aquí: no cambian de sitio en el panel, cambian de
  // FOTOGRAMA.
  Keys.onLeftPressed: (e) => { if (root.opened) { e.accepted = true; root.stepFps(-1) } }
  Keys.onRightPressed: (e) => { if (root.opened) { e.accepted = true; root.stepFps(1) } }
  Keys.onPressed: (e) => {
    if (!root.opened) return
    if (e.key === Qt.Key_1) { e.accepted = true; Record.setMode("screen") }
    else if (e.key === Qt.Key_2) { e.accepted = true; Record.setMode("region") }
    else if (e.key === Qt.Key_3) { e.accepted = true; Record.setMode("window") }
  }

  // La acción del círculo, en un sitio solo para que el botón y el teclado no
  // puedan discrepar. Con una grabación en marcha —o pegando los trozos— es
  // parar, y no hay nada más que hacer: en mitad del pegado no se arranca otra.
  function accion(): void {
    if (Record.active) {
      if (Record.recording) Record.stop()
      return
    }
    if (root.selecting) Record.beginSelect()
    else Record.start()
  }

  // Fotograma siguiente/anterior, ciclado. Con la grabación en marcha no se toca
  // nada (la cifra sale apagada): el fichero que se está escribiendo no puede
  // cambiar de cadencia a mitad. En el pie ya se ven las tres cifras, así que esto
  // es solo el atajo, no la única manera.
  function stepFps(dir: int): void {
    if (Record.active) return
    var list = Record.fpsList
    var i = list.indexOf(Record.fps)
    if (i < 0) { Record.setFps(dir > 0 ? list[0] : list[list.length - 1]); return }
    Record.setFps(list[(i + dir + list.length) % list.length])
  }
}
