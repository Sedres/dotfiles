import QtQuick

import qs.services

// Panel de CONTROL del grabador: el otro contenido del pill central en estado
// "record" (Island.qml), el que aparece con Mod+Shift+R mientras se graba. No
// lleva silueta propia —la aporta la cápsula— ni se cierra solo: clic fuera
// (PanelCatcher) o Escape.
//
// Comparte la retícula con el panel de configuración (RecordPanel) a propósito:
// las dos mitades del mismo estado se ven una detrás de otra y saltan entre sí
// con la misma tecla, así que el círculo grande se queda EN EL MISMO SITIO en
// los dos (pad, 90 px, el mismo título debajo) y solo cambia de dentro —el punto
// de grabar se vuelve el ✕ de parar— y la columna de la derecha se vacía de una
// lista de modos y se llena de la cuenta atrás. Al abrir y cerrar el panel se
// ve el mismo gesto, no dos paneles distintos.
//
// La jerarquía es la de siempre: el círculo rojo de la izquierda es lo grande
// (es lo que se pulsa para acabar), la cuenta es lo que se mira de reojo, y el
// nombre del fichero y el motivo del fallo son la letra pequeña de debajo.
//
// Lo que ancla al panel es un `anchors` contra un BORDE, nunca una y suelta con
// un topMargin: así los bloques se reparten el alto sobrante solos.
Item {
  id: root

  // Tamaño y sitio FIJOS, los del estado "record" (Island.qml), como el panel de
  // configuración que tiene al lado: el contenido no se relaea durante el
  // morph, lo va revelando la cápsula con su clip.
  width: Settings.islandRecordWidth
  height: Settings.islandRecordHeight
  anchors.centerIn: parent

  // Rojo mientras graba (`Theme.recording`, el mismo que el punto del pill y el
  // círculo del panel de configuración) y el rojo apagado de aviso
  // (`Theme.danger`) cuando algo falló, para que "rojo" siga significando "mira
  // esto" en los dos casos.
  readonly property color tint: Record.error !== "" ? Theme.danger
    : (Record.recording ? Theme.recording : Settings.accent)
  readonly property color recColor: Theme.recording
  readonly property int pad: 16

  // Las dos columnas, las MISMAS medidas que en RecordPanel: círculo a la
  // izquierda y lectura a la derecha, con el hueco entre las dos.
  readonly property int circleW: 90
  readonly property int columnGap: 20
  readonly property int colX: pad + circleW + columnGap

  // Glifos de Phosphor-Bold, el idioma de iconos de la shell. Todos viven en
  // Glyphs: los comparten con MediaPanel, ChronoOptions y RecordPanel, y
  // antes cada uno tenía su copia (ver la nota de `cmap` en RecordPanel).

  // ── Foco de teclado ────────────────────────────────────────────────────────
  // IslandWindow concede el teclado exclusive mientras Record.expanded, así que
  // Escape cierra en cuanto abre, sin clic previo. El patrón (foco + Keys, con
  // el Timer que lo reengancha) es el de RecordPanel; sin QML Shortcut porque su
  // destructor segfaulta en el teardown de Qt 6.11.
  focus: Record.expanded
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: Record.expanded
    onTriggered: {
      if (Record.expanded && !root.activeFocus)
        root.forceActiveFocus()
    }
  }
  Keys.onEscapePressed: (e) => { if (Record.expanded) { e.accepted = true; Record.closeOptions() } }

  // ── Cabecera ──────────────────────────────────────────────────────────────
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
      // "Grabación · Región" etc.: el modo no se ve en la burbuja en reposo
      // (allí solo hay un punto y la cuenta) y es justo lo que hace falta
      // recordar a media sesión: si estoy grabando la pantalla o una
      // ventana.
      text: Record.recording || Record.finished
        ? Lang.tr("rec.title") + " · " + Record.modeLabel
        : Lang.tr("rec.title")
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    // Chip de estado: el punto de color es el que dice si graba.
    Item {
      id: chip
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: stateLabel.implicitWidth + 26
      height: 19

      readonly property color c: root.tint

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(parent.c, 0.14)
        border.color: Qt.alpha(parent.c, 0.4)
        border.width: 1
        Behavior on color { ColorAnimation { duration: 220 } }
        Behavior on border.color { ColorAnimation { duration: 220 } }
      }
      Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        width: 6
        height: 6
        radius: 3
        color: parent.c
        // Late mientras GRABA, que es cuando de verdad hay algo que
        // mirar: quieto en pausa, en reposo y tras parar. Una pausa no
        // late, que late es "esto avanza", y en pausa no avanza.
        SequentialAnimation on opacity {
          running: Record.recording && !Record.paused
          loops: Animation.Infinite
          NumberAnimation {
            to: 0.25
            duration: 420
            easing.type: Easing.InOutSine
          }
          NumberAnimation {
            to: 1
            duration: 420
            easing.type: Easing.InOutSine
          }
        }
        opacity: 1
      }
      Text {
        id: stateLabel
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        text: Record.hintText
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: parent.c
        textFormat: Text.PlainText
      }
    }
  }

  // ── Parar ─────────────────────────────────────────────────────────────────
  // El círculo del panel de configuración, en el mismo sitio y con la misma
  // medida, y con su sentido cambiado: allí era el punto de grabar y aquí es el
  // ✕ de "se acabó esto" de toda la shell. Cuando ya no hay nada en marcha se
  // queda con el ✓ de cerrar el aviso, y el pausar desaparece, para no dejar un
  // botón cojo suelto al lado del otro.
  Item {
    id: recCircle
    width: root.circleW
    height: width
    anchors.top: header.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.pad

    readonly property color c: Record.active ? root.recColor : Settings.accent

    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: Qt.alpha(parent.c, area.containsMouse ? 0.24 : 0.14)
      border.color: Qt.alpha(parent.c, area.containsMouse ? 0.85 : 0.5)
      border.width: 2
      Behavior on color { ColorAnimation { duration: 120 } }
      Behavior on border.color { ColorAnimation { duration: 120 } }
    }

    Text {
      anchors.centerIn: parent
      text: Record.active ? Glyphs.close : Glyphs.check
      font.family: Theme.fontPhosphor
      font.pixelSize: Record.active ? 26 : 30
      color: parent.c
      textFormat: Text.PlainText
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: { if (Record.active) Record.stop(); else Record.dismiss() }
    }
  }

  Text {
    anchors.top: recCircle.bottom
    anchors.topMargin: 6
    anchors.horizontalCenter: recCircle.horizontalCenter
    width: 120
    horizontalAlignment: Text.AlignHCenter
    text: Record.active ? Lang.tr("rec.stop") : Lang.tr("rec.discard")
    font.pixelSize: 11
    font.weight: Font.DemiBold
    color: Record.active ? root.recColor : Settings.accent
    textFormat: Text.PlainText
  }

  // ── La letra pequeña, en la MISMA línea que en el panel de configuración ───
  // El motivo del fallo si lo hay, y si no el nombre del fichero: es lo único
  // que identifica el vídeo, y con un directorio de destino configurable no se
  // puede adivinar por la hora. `ElideLeft` y no `ElideRight` porque el
  // principio del nombre es siempre "Recording from " y lo que identifica el
  // vídeo es la FECHA del final, que es justo lo que se pierde si se recorta por
  // la derecha. Con error no sale el nombre: un fichero que no se pudo grabar no
  // existe, así que enseñar su nombre sería enseñar algo que no hay.
  Text {
    id: finePrint
    anchors.top: header.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    text: Record.error !== "" ? Record.error : Record.fileName
    font.pixelSize: 11
    color: Record.error !== "" ? Theme.danger : Settings.muted
    elide: Record.error !== "" ? Text.ElideRight : Text.ElideLeft
    textFormat: Text.PlainText
  }

  // ── La cuenta ─────────────────────────────────────────────────────────────
  // A la IZQUIERDA de su columna y no centrada: el panel de configuración
  // tiene su lista alineada a la izquierda en ese mismo hueco, y al saltar
  // entre los dos paneles la columna no baila de sitio.
  Text {
    id: bigText
    anchors.top: finePrint.bottom
    anchors.topMargin: 8
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    text: Record.displayText
    // 34 y no 30: el panel mide 172 en vez de 150, y el aire que sobra se va
    // en la cifra, que es lo que se mira de reojo a media sesión.
    // "1:00:00" a 34 sigue entrando de sobra en los 178 de la columna.
    font.pixelSize: 34
    font.weight: Font.DemiBold
    color: root.tint
    textFormat: Text.PlainText
    Behavior on color { ColorAnimation { duration: 220 } }
  }

  // Cursor pegado a los dígitos: late mientras corre, para que se note que la
  // grabación avanza aunque el segundo no haya cambiado. Es el cursor de una
  // terminal, y para una cuenta que se mira de reojo dice lo mismo.
  Rectangle {
    anchors.left: bigText.right
    anchors.leftMargin: 6
    anchors.verticalCenter: bigText.verticalCenter
    width: 3
    height: 26
    radius: 1.5
    color: root.tint
    visible: Record.recording && !Record.paused
    SequentialAnimation on opacity {
      running: visible
      loops: Animation.Infinite
      NumberAnimation {
        to: 0.15
        duration: 520
        easing.type: Easing.InOutSine
      }
      NumberAnimation {
        to: 1
        duration: 520
        easing.type: Easing.InOutSine
      }
    }
    opacity: 1
  }

  // ── Pausar ────────────────────────────────────────────────────────────────
  // Secondary y pequeño, a diferencia de parar: es la acción de turno, no la
  // que corta. Solo con una grabación en marcha —parado no hay nada que
  // pausar— y con etiqueta, porque a esta distancia hay que leer cuál de los
  // dos botones es cuál y no adivinar por el glifo.
  Item {
    id: pauseBtn
    visible: Record.recording
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 22
    anchors.left: parent.left
    anchors.leftMargin: root.colX
    width: pauseRow.implicitWidth + 32
    height: 26

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Qt.alpha(Settings.foreground, pauseArea.containsMouse ? 0.10 : 0.05)
      border.color: Qt.alpha(Settings.foreground, pauseArea.containsMouse ? 0.18 : 0.10)
      border.width: 1
      Behavior on color { ColorAnimation { duration: 120 } }
      Behavior on border.color { ColorAnimation { duration: 120 } }
    }
    Row {
      id: pauseRow
      anchors.centerIn: parent
      spacing: 6

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Record.paused ? Glyphs.play : Glyphs.pause
        font.family: Theme.fontPhosphor
        font.pixelSize: 12
        color: pauseArea.containsMouse ? Settings.foreground : Settings.muted
        textFormat: Text.PlainText
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Record.paused ? Lang.tr("rec.resume") : Lang.tr("rec.pause")
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: pauseArea.containsMouse ? Settings.foreground : Settings.muted
        textFormat: Text.PlainText
      }
    }
    MouseArea {
      id: pauseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: Record.togglePause()
    }
  }

  // ── El micrófono ────────────────────────────────────────────────────────
  // Al lado de pausar, en la otra esquina de la misma línea, porque es la otra
  // cosa que se puede hacer con la grabación en marcha: el micro va en un
  // ffmpeg aparte, así que apagarlo lo para en el acto y el fichero que se
  // está escribiendo no se toca (ver Record.qml). Por eso está AQUÍ y no solo en
  // el panel de configuración: ese panel no se ve mientras se graba, y si el
  // interruptor solo estuviera allí, apagar la voz no se podría hacer sin tirar
  // del IPC.
  //
  // Sin etiqueta, a diferencia de «Pausar»: es el glifo del panel de
  // configuración, que el usuario ya conoce de ahí, y aquí no hay sitio para
  // más. Puesto y apagado se distinguen por el mismo par de siempre (normal y
  // tachado), no por el color, que lo usa el resto del panel para decir si graba.
  Item {
    id: micBtn
    visible: Record.recording
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 22
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    width: 26
    height: 26

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Qt.alpha(Settings.foreground, micArea.containsMouse ? 0.10 : 0.05)
      border.color: Qt.alpha(Settings.foreground, micArea.containsMouse ? 0.18 : 0.10)
      border.width: 1
      Behavior on color { ColorAnimation { duration: 120 } }
      Behavior on border.color { ColorAnimation { duration: 120 } }
    }
    Text {
      anchors.centerIn: parent
      text: Record.mic ? Glyphs.mic : Glyphs.micOff
      font.family: Theme.fontPhosphor
      font.pixelSize: 13
      color: Record.mic
        ? (micArea.containsMouse ? Settings.foreground : Settings.muted)
        : Qt.alpha(Settings.foreground, 0.32)
      textFormat: Text.PlainText
    }
    MouseArea {
      id: micArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: Record.toggleMic()
    }
  }
}
