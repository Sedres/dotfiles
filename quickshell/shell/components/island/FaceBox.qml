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
