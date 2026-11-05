import QtQuick

import qs.services
import "../../util/Dates.js" as Dates

// Panel de CONTROL del temporizador: el segundo contenido del estado "timer"
// del pill (Island.qml), el mismo caso que el grabador con RecordPanel y
// RecordOptions. No lleva silueta propia —la aporta el propio island— ni se
// cierra solo: clic fuera (PanelCatcher) o Escape (el `focus` + `Keys` de aquí,
// con IslandWindow concesiónndole el teclado mientras `Chrono.expanded`).
//  - Cabecera: nombre del modo + chip de estado (En marcha / En pausa /
//    ¡Tiempo!, en rojo).
//  - La cuenta en grande: lo que QUEDA en cuenta atrás, lo que HA pasado en el
//    cronómetro (Chrono.displayText), con el punto de los centisimas debajo
//    mientras corre, para que se note que está vivo.
//  - Barra: la MISMA LevelBar del OSD/brillo/volumen. En cuenta atrás es
//    ARRASTRABLE = Delay (mueve el plazo a mano, y el reloj sigue desde ahí); en
//    cronómetro no se toca y hace de barrido de segundos dentro del minuto.
//  - Controles: reiniciar / pausa-reanudar / cancelar, en el idioma de los
//    controles del reproductor (Phosphor).
//
// Todo lo que ancla al panel es un `anchors` contra un BORDE (arriba, abajo o
// lados), nunca una y suelta con un topMargin: así los tres bloques —cabecera,
// cuenta y controles— se reparten el alto sobrante solos y el panel respira
// igual de bien a 200 que a 250 de alto.
Item {
  id: root

  // Tamaño y sitio FIJOS, los del estado "timer" (Island.qml), como el panel de
  // configuración que tiene al lado: el contenido no se relaea durante el
  // morph, lo va revelando la cápsula con su clip.
  width: Settings.surfaceSizes.timer.width
  height: Settings.surfaceSizes.timer.height
  anchors.centerIn: parent

  readonly property color tint: Chrono.finished ? Theme.danger : Settings.accent
  readonly property int pad: 16

  // Glifos de Phosphor-Bold (el idioma de iconos de la shell, el mismo que
  // el reproductor). Antes reiniciar/cancelar/descartar eran signos de texto
  // sueltos (↺ ✕ ✓) en la fuente de la interfaz: se veían más finos y con
  // otra forma que el play/pausa de al lado, y no escalaban igual.
  readonly property string resetGlyph: String.fromCodePoint(0xE038)  // ph-arrow-counter-clockwise
  // El resto de glifos de este panel están en Glyphs: los comparten con
  // MediaPanel y RecordOptions, y antes cada uno tenía su copia.

  // ── Foco de teclado ────────────────────────────────────────────────────────
  // IslandWindow concede el teclado exclusive mientras Chrono.expanded, así que
  // Escape cierra en cuanto abre, sin clic previo. El patrón (foco + Keys, con
  // el Timer que lo reengancha) es el de RecordOptions; sin QML Shortcut porque
  // su destructor segfaulta en el teardown de Qt 6.11.
  focus: Chrono.expanded
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: Chrono.expanded && root.visible
    onTriggered: {
      if (Chrono.expanded && root.visible && !root.activeFocus)
        root.forceActiveFocus()
    }
  }
  Keys.onEscapePressed: (e) => { if (Chrono.expanded) { e.accepted = true; Chrono.closeOptions() } }

  // ── Cabecera ──────────────────────────────────────────────────────────────
  Item {
    id: header
    anchors.top: parent.top
    anchors.topMargin: 14
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 22

    Text {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Chrono.modeLabel
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    // Chip de estado: el punto de color es el que dice si corre.
    Item {
      id: chip
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: stateLabel.implicitWidth + 26
      height: 22

      readonly property color c: root.tint

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.alpha(parent.c, 0.14)
        border.color: Qt.alpha(parent.c, 0.4)
        border.width: 1
        Behavior on color {
          ColorAnimation {
            duration: 220
          }
        }
        Behavior on border.color {
          ColorAnimation {
            duration: 220
          }
        }
      }
      Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        width: 6
        height: 6
        radius: 3
        color: parent.c
        // Late con el aviso de fin; fijo en reposo.
        SequentialAnimation on opacity {
          running: Chrono.finished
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
        text: Chrono.hintText
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: parent.c
        textFormat: Text.PlainText
      }
    }
  }

  // ── La cuenta en grande ───────────────────────────────────────────────────
  // Va con la barra PEGADA a su bajo (bloque `readout` + `barRow` + `ctrlRow`,
  // anclados a bordes opuestos) para que el punto de los centisimas quede
  // siempre a 3 px de los dígitos, tanto si el texto es "09:59" como "1:00:00".
  //
  // El bloque ABSORBE el alto sobrante (se estira entre la cabecera y la barra,
  // el mismo truco que el `bigRow` de ChronoPanel) en vez de dejar el número
  // pegado arriba: al living en el pill, este panel comparte alto con la
  // configuración (172 en vez de los 200 de la burbuja) y es el ABSORBER el
  // que garantiza que el número quede centrado y sin pisar la barra, sin tener
  // que ir ajustando márgenes cada vez que cambia el alto del panel.
  Item {
    id: readout
    anchors.top: header.bottom
    anchors.topMargin: 8
    anchors.bottom: barRow.top
    anchors.bottomMargin: 10
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad

    Text {
      id: bigText
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      text: Chrono.displayText
      font.pixelSize: 34
      font.weight: Font.DemiBold
      color: root.tint
      textFormat: Text.PlainText
      Behavior on color {
        ColorAnimation {
          duration: 220
        }
      }
    }

    // Punto de los centisimas bajo los dígitos: late mientras corre, para que
    // se note que la cuenta avanza aunque el segundo no haya cambiado. En
    // cuenta atrás solo aparece en el último minuto (antes es ruido).
    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: bigText.bottom
      anchors.topMargin: 3
      width: 4
      height: 4
      radius: 2
      color: root.tint
      visible: Chrono.running
        && (Chrono.stopwatch || Chrono.remainingMs < 60000)
      SequentialAnimation on opacity {
        running: visible
        loops: Animation.Infinite
        NumberAnimation {
          to: 0.15
          duration: 500
          easing.type: Easing.InOutSine
        }
        NumberAnimation {
          to: 1
          duration: 500
          easing.type: Easing.InOutSine
        }
      }
      opacity: 1
    }
  }

  // ── Barra de progreso / Delay ─────────────────────────────────────────────
  // Anclada al BORDE INFERIOR y por encima de los controles: así el espacio
  // que sobra en el panel se abre entre la cuenta y la barra, y la barra
  // siempre cae en el mismo sitio sea cual sea el alto.
  Item {
    id: barRow
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: ctrlRow.top
    anchors.bottomMargin: 12
    height: 20

    // Extremos de la barra: lo que QUEDA (izquierda) y el total de la ronda
    // (derecha). Los dos rótulos aparecen cuando la barra tiene final, que
    // ahora incluye el cronómetro CON objetivo: sin objetivo sigue sin
    // haberlos (la barra es el barrido de segundos y no mide nada), y la
    // bandera es la misma que usa el arrastre, para que no puedan aparecer
    // los rótulos en una barra que no se puede mover.
    Text {
      id: leftLabel
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      visible: Chrono.barHasTotal
      text: root.pad2(Chrono.remainingMs)
      font.pixelSize: 11
      color: Settings.muted
      textFormat: Text.PlainText
    }
    Text {
      id: rightLabel
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      horizontalAlignment: Text.AlignRight
      visible: Chrono.barHasTotal
      // `barTotalMs`, no el total configurado: la barra mide la ronda en
      // curso, así que su extremo derecho tiene que rotular SU total.
      text: root.pad2(Chrono.barTotalMs)
      font.pixelSize: 11
      color: Settings.muted
      textFormat: Text.PlainText
    }

    LevelBar {
      id: bar
      anchors.left: leftLabel.visible ? leftLabel.right : parent.left
      anchors.right: rightLabel.visible ? rightLabel.left : parent.right
      anchors.leftMargin: 8
      anchors.rightMargin: 8
      // Se estira a la tira en vez de medir 20: la tira ya tiene el alto que le
      // corresponde en su panel, y así la barra no vuelve a decidirlo.
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      value: Math.round(Chrono.progress * 100)
      barColor: root.tint
      // Delay: arrastrar mueve el final. En cuenta atrás es lo de siempre
      // (el plazo se acerca o se aleja); en cronómetro mueve el FINAL de la
      // sesión, que es lo único que se puede mover hacia atrás sin
      // inventarse un tiempo que no pasó. Ya terminado no tiene sentido
      // tocarlo, y sin final no hay Delay (ver `Chrono.draggable`).
      interactive: Chrono.draggable
      onChanged: v => {
        if (!Chrono.draggable) return
        Chrono.setRemaining(Math.round(v / 100 * Chrono.barTotalMs))
      }
    }
  }

  // ── Controles ─────────────────────────────────────────────────────────────
  Row {
    id: ctrlRow
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 12
    spacing: 20

    // Reiniciar: vuelve al principio sin borrar la cuenta (la cara del pill
    // sigue ahí para poder volver a pulsar ▶).
    CircleButton {
      diameter: 30
      glyph: root.resetGlyph
      glyphSize: 15
      onClicked: Chrono.reset()
    }
    // Centro: pausa/reanudar. Con el aviso de fin sin descartar, la acción
    // pasa a ser DESCARTAVIR (un ✓): volver a pulsar ▶ con la cuenta a 0 no
    // arrancaría nada (Chrono.start() recoloca el plazo al total).
    CircleButton {
      diameter: 36
      glyph: Chrono.finished ? Glyphs.check : (Chrono.running ? Glyphs.pause : Glyphs.play)
      glyphSize: Chrono.finished ? 16 : 19
      tint: root.tint
      color: root.tint
      onClicked: {
        if (Chrono.finished) Chrono.dismiss()
        else Chrono.toggleRun()
      }
    }
    // Cancelar: borra la cuenta y la cara del pill vuelve a la hora.
    CircleButton {
      diameter: 30
      glyph: Glyphs.close
      glyphSize: 14
      onClicked: Chrono.cancel()
    }
  }

  // Extremos de la barra (util/Dates.js, `fmtShort`): total y resto como
  // duraciones recortadas a minutos. `real` porque son marcas en ms (el `int`
  // de QML son 32 bits y no las aguanta).
  function pad2(ms: real): string { return Dates.fmtShort(ms) }
}
