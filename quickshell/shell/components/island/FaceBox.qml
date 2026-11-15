import QtQuick
import QtQuick.Layouts
import qs.services

Item {
  id: root
  property var island: null

  // Modo barra: el mismo contenido (hora / grabación / temporizador) pero
  // centrado en el alto de la barra en vez de en el del pill. La isla no cambia
  // porque el valor por defecto es false.
  property bool barMode: false

  // Modo compacto: muestra batería, red y espectro musical dentro del pill.
  property bool compact: false

  // Ancho del contenido compacto: lo que ocupan sus hijos en fila, con 12 px de
  // aire a cada lado. Sin espectro (no suena nada) la fila es más corta y el
  // pill se encoge con ella, sin hueco vacío a la izquierda.
  // Lo que ocupa cada lado del centro: el mayor de los dos grupos.
  readonly property real compactSide: Math.max(compactSpectrum.visible ? compactSpectrum.width : compactNet.width, compactRight.implicitWidth)
  // Ancho del pill: la fila compacta con 8 px de aire a cada lado.
  readonly property int compactStep: Math.max(0, Math.min(10, Math.floor(Battery.level / 10)))
  readonly property real compactMinWidth: root.compact
    ? Math.ceil(compactRow.width + 30)
    : 0

  readonly property real faceHeight: root.barMode
    ? root.height : Settings.surfaceSizes.collapsed.height
  readonly property real faceSize: root.barMode
    ? Math.min(18, root.height * 0.46)
    : Math.min(19, island.height * 0.44)

  anchors.top: parent.top
  width: parent.width
  height: root.barMode ? parent.height : Settings.surfaceSizes.collapsed.height
  opacity: root.barMode ? 1
    : (island.door && (island.osd || island.wsIndicator || island.power || island.wallpaper || island.launcherMorph || island.clipboard || island.emoji || island.calc || island.timer || island.record || island.keybinds || island.system) ? 0 : 1)
  scale: root.barMode ? 1
    : (island.door && (island.osd || island.wsIndicator || island.power || island.wallpaper || island.launcherMorph || island.clipboard || island.emoji || island.calc || island.timer || island.record || island.system) ? 0.7 : 1)
  Behavior on opacity { NumberAnimation { duration: 140 } }
  Behavior on scale { NumberAnimation { duration: 140 } }

  // Cara de la HORA. `Behavior on y` porque no está de adorno: el tamaño de
  // la letra depende de la ALTURA del island (Math.min(19, island.height *
  // 0.44)), así que al crecer el pill por la vista "hoy" los dígitos se
  // hacen más altos y esta y los recentra; sin el Behavior darían un salto.
  Text {
    id: clock
    visible: !root.compact
    anchors.horizontalCenter: parent.horizontalCenter
    y: (root.faceHeight - height) / 2
    text: Time.time
    color: Settings.foreground
    font.pixelSize: root.faceSize
    font.weight: Font.DemiBold
    opacity: island.faceOn ? 0 : 1
    scale: island.faceOn ? 0.8 : 1
    Behavior on y { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }
  }

  // ── Modo compacto ───────────────────────────────────────────────────────
  // La hora va en el centro exacto del pill. A la izquierda, el espectro cuando
  // suena música. A la derecha, el mismo conjunto que la burbuja de estado: el
  // wifi dentro de un anillo que marca la batería, y el porcentaje al lado.
  Item {
    id: compactRow
    visible: root.compact && !island.faceOn
    anchors.centerIn: parent
    height: root.faceHeight
    width: root.compactSide * 2 + compactClock.implicitWidth + 36

    // Sin música, el wifi va a la izquierda y la batería a la derecha. Con
    // música, la izquierda es el espectro y la derecha el conjunto del anillo.
    NetIcon {
      id: compactNet
      opacity: !Media.available ? 1 : 0
      scale: !Media.available ? 1 : 0.5
      visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
      anchors.right: compactClock.left
      anchors.rightMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      width: 16
      height: 16
    }

    MediaSpectrum {
      id: compactSpectrum
      opacity: Media.available ? 1 : 0
      scale: Media.available ? 1 : 0.5
      visible: opacity > 0.01
      Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
      anchors.right: compactClock.left
      anchors.rightMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      width: 22
      height: 14
      tint: Settings.accent
      active: Media.available
      live: true
      count: 4
      from: 1
      to: 8
    }

    Text {
      id: compactClock
      anchors.centerIn: parent
      text: Time.time
      color: Settings.foreground
      font.pixelSize: 15
      font.letterSpacing: 0.4
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    Row {
      id: compactRight
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: 26
      spacing: 5

      // Sin música: solo la batería (el wifi ya está a la izquierda).
      Text {
        opacity: !Media.available ? 1 : 0
        scale: !Media.available ? 1 : 0.5
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
        height: parent.height
        verticalAlignment: Text.AlignVCenter
        text: Battery.charging || Battery.acOnline
          ? Glyphs.mdBatteryCharging[root.compactStep]
          : Glyphs.mdBattery[root.compactStep]
        font.family: Theme.fontSymbols
        font.pixelSize: 16
        color: Battery.level < 20 ? Theme.danger : Settings.foreground
        textFormat: Text.PlainText
      }

      Item {
        opacity: Media.available ? 1 : 0
        scale: Media.available ? 1 : 0.5
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 460; easing.type: Easing.OutBack } }
        width: 28
        height: 28

        BatteryArc {
          anchors.fill: parent
        }

        // El glifo del NetIcon es de 16 px fijos: se reduce con `scale` para
        // que quepa dentro del anillo sin sobresalir.
        NetIcon {
          anchors.centerIn: parent
          width: 16
          height: 16
          scale: 0.8
        }

        // Rayo de carga en el hueco del anillo, igual que en la burbuja.
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          font.family: Theme.fontPhosphor
          font.pixelSize: 8
          text: Glyphs.lightning
          color: Settings.foreground
          z: 3
          opacity: (Battery.acOnline || Battery.charging) ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
          textFormat: Text.PlainText
        }
      }
    }
  }

  // (Badge eliminado: ahora el pill muestra un borde de acento cuando hay
  // notificaciones no leídas, ver `capsule.border` en Island.qml.)

  // Cara de la GRABACIÓN: el punto rojo a la izquierda del todo y la cuenta a
  // su lado, como un grupo centrado. Es la misma cuenta que llevaba su
  // burbuja y con el mismo formateador que el cronómetro, para que se lea
  // igual sin mirar cuál de los dos es.
  Row {
    id: recFace
    x: (parent.width - width) / 2
    y: (root.faceHeight - height) / 2
    spacing: 9
    opacity: island.faceRec ? 1 : 0
    scale: island.faceRec ? 1 : 0.8
    Behavior on opacity { NumberAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }

    // Tinta de la cuenta y del punto: roja mientras graba, y el rojo de
    // aviso cuando algo falló. Lo que avisa se pinta con ella, todo con
    // ella, para que no haya un color "de alarma" solo en una parte.
    readonly property color tint: Record.error !== "" ? Theme.danger
        : (Record.recording ? Theme.recording : Settings.foreground)

    // El punto de grabación: DIBUJADO, no un icono, y por tres motivos. El
    // punto rojo es el signo más universal que hay y se ve igual en
    // cualquier fuente y a cualquier tamaño; no depende de que un glifo
    // concreto exista en la fuente instalada, cosa que no hay forma de
    // comprobar desde aquí; y late con una animación de `scale`, que es lo
    // que un `Text` con un glifo dentro no puede hacer bien porque el glifo
    // no escala desde su centro.
    //
    // Tres estados y no tres colores, porque un punto que cambia de color
    // entre rojo y gris se lee mal a ese tamaño: relleno rojo grabando, aro
    // rojo en pausa (sigue en marcha pero no avanza, y el hueco se lee sin
    // tener que saber que el rojo apagado significa pausa) y aro con ✓ en
    // accent recién parado.
    Item {
      id: dot
      width: 20
      height: 20
      // El latido va en `dot` y no sobre el `scale` de la fila, que ese ya
      // lo maneja el Behavior del cambio de cara (dos animaciones sobre la
      // misma propiedad se pelearían).
      scale: 1
      SequentialAnimation on scale {
        running: Record.recording && !Record.paused && island.faceRec
        loops: Animation.Infinite
        NumberAnimation {
          to: 1.14
          duration: 500
          easing.type: Easing.InOutSine
        }
        NumberAnimation {
          to: 1
          duration: 500
          easing.type: Easing.InOutSine
        }
      }

      Rectangle {
        anchors.centerIn: parent
        width: 18
        height: 18
        radius: 9
        color: "transparent"
        border.color: recFace.tint
        border.width: Record.paused || !Record.recording ? 2 : 0
        Behavior on border.color { ColorAnimation { duration: 220 } }
      }

      // El relleno: el punto rojo de verdad. Oculto en pausa y tras parar,
      // donde lo que hay es el aro o el ✓.
      Rectangle {
        anchors.centerIn: parent
        width: 16
        height: 16
        radius: 8
        color: recFace.tint
        visible: Record.recording && !Record.paused
      }

      Text {
        anchors.centerIn: parent
        visible: Record.finished && !Record.recording
        text: Glyphs.check
        font.family: Theme.fontPhosphor
        font.pixelSize: 13
        color: Settings.accent
        textFormat: Text.PlainText
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: Record.displayText
      font.pixelSize: root.faceSize
      font.weight: Font.DemiBold
      color: recFace.tint
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 220 } }
    }
  }

  // Cara del TEMPORIZADOR/CRONÓMETRO: el anillo y la cuenta a su lado, el
  // mismo grupo con el mismo formateador que la grabación, para que las dos
  // se lean igual sin mirar cuál de los dos es. Antes esto era una píldora
  // con su propia burbuja al lado de la de medios; aquí es una cara más del
  // pill, y por eso el anillo va a 22 px en vez de los 28 que llevaba: no
  // tiene que compartir la fila con nadie más y sí el alto con los dígitos.
  Row {
    id: chronoFace
    x: (parent.width - width) / 2
    y: (root.faceHeight - height) / 2
    spacing: 9
    opacity: island.faceTime ? 1 : 0
    scale: island.faceTime ? 1 : 0.8
    Behavior on opacity { NumberAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }

    // Tinta de la cuenta y del anillo: roja mientras el aviso de fin sigue
    // sin descartar, como la cara de la grabación. Lo que avisa, se pinta
    // con ella entera, para que el color de alarma no esté solo en una parte.
    readonly property color tint: Chrono.finished ? Theme.danger : Settings.foreground

    // El anillo: el MISMO componente que la batería y la pista (anillo =
    // "cuánto queda"), con `Chrono.progress` —lo que queda en cuenta atrás,
    // lo que ha corrido en el cronómetro—. Va al tamaño del punto de
    // grabación para que las dos caras midan lo mismo, y no se pinta
    // cuando la cara está apagada (el `fraction` llega vivo del reloj y no
    // hace falta repintar un arco que nadie ve).
    Item {
      id: chronoRing
      width: 22
      height: 22

      MediaArc {
        anchors.fill: parent
        fraction: Chrono.progress
        fillColor: chronoFace.tint
        present: island.faceTime
      }

      // El glifo del modo dentro del anillo, como lo llevaba la burbuja: con
      // la cuenta al lado, el anillo solo no dice si cuenta hacia abajo o
      // mide hacia arriba. Sale a 12 px porque el hueco libre del anillo de
      // 22 es de unos 14 de ancho y un glifo mayor se saldría.
      //
      // El latido NUEVO: la línea de tiempo (el anillo) se queda QUIETA y es
      // solo este "reloj" el que se mueve: medias vueltas de 180°, una cada
      // ~4,4 s y TODAS separadas por el mismo reposo (3,5 s parado + 0,9 s
      // de giro, más suave InOutCubic), no dos giros pegados con un respiro
      // corto. Antes pulsaba
      // el anillo entero con `scale` —el avance de la línea de tiempo se
      // movía junto con ella—; ahora el progreso se lee quieto y el
      // movimiento queda reducido al interior. Gira con la cuenta en marcha
      // y también al terminar: girar = está vivo, el mismo idioma que el
      // punto rojo, pero sin mover la pista.
      Text {
        anchors.centerIn: parent
        text: Chrono.stopwatch ? String.fromCodePoint(0xE492) : String.fromCodePoint(0xE2B2)
        font.family: Theme.fontPhosphor
        font.pixelSize: 12
        color: chronoFace.tint
        textFormat: Text.PlainText
        // Va sobre el `rotation` del propio glifo y no en un `transform`
        // aparte: gira en su centro —el del anillo— y no toca el `scale` de
        // la fila, que es el que el Behavior del cambio de cara sigue usando
        // para que el grupo entre y salga.
        SequentialAnimation on rotation {
          running: island.faceTime && (Chrono.running || Chrono.finished)
          loops: Animation.Infinite
          PauseAnimation { duration: 3500 }
          // Giro de 180 y otro de 180, cada uno con su MISMO reposo
          // delante: los dos giros caen espaciados por igual y no pegados
          // (antes el segundo llegaba a 400 ms del primero). `from`
          // explícito en cada tramo para que el ciclo se repita idéntico
          // —al terminar la secuencia en 360°, sin `from` el primer tramo
          // arrancaría desde 360 y rotaría hacia atrás—, y el salto
          // 360°→0° entre ciclos es invisible.
          NumberAnimation {
            from: 0
            to: 180
            duration: 900
            easing.type: Easing.InOutCubic
          }
          PauseAnimation { duration: 3500 }
          NumberAnimation {
            from: 180
            to: 360
            duration: 900
            easing.type: Easing.InOutCubic
          }
        }
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: Chrono.displayText
      font.pixelSize: root.faceSize
      font.weight: Font.DemiBold
      color: chronoFace.tint
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 220 } }
    }
  }
}
