import QtQuick

// Texto de una línea que, si no cabe, se desliza en bucle en vez de cortarse.
//
// Es la versión sin shader del `Marquee` del shell de referencia: dos copias
// del texto separadas por un hueco (`gap`) que viajan de derecha a izquierda
// con una pausa al principio. La primera copia es la que se ve cuando el texto
// cabe; la segunda solo existe cuando hay desbordamiento.
//
// Se usa en el título del panel de medios. El artista y el resto de líneas
// siguen usando `elide`, que para textos cortos es más discreto.
Item {
  id: root

  property string text: ""
  property color color: "white"
  property string fontFamily: ""
  property int pixelSize: 12
  property int fontWeight: Font.Normal
  property real letterSpacing: 0
  property bool running: true

  // Tiempo que se queda quieto antes de arrancar y velocidad del desplazamiento
  // en píxeles por segundo. El hueco evita que las dos copias se toquen.
  property int hold: 1600
  property real speed: 26
  property real gap: 40

  implicitWidth: metrics.width
  implicitHeight: metrics.height
  clip: true

  TextMetrics {
    id: metrics
    font.family: root.fontFamily
    font.pixelSize: root.pixelSize
    font.weight: root.fontWeight
    font.letterSpacing: root.letterSpacing
    text: root.text
  }

  readonly property bool overflows: metrics.width > root.width + 0.5
  readonly property real lap: metrics.width + root.gap

  property real offset: 0

  Text {
    id: first
    anchors.verticalCenter: parent.verticalCenter
    x: root.overflows ? root.offset : 0
    text: root.text
    textFormat: Text.PlainText
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: root.pixelSize
    font.weight: root.fontWeight
    font.letterSpacing: root.letterSpacing
  }

  Text {
    anchors.verticalCenter: parent.verticalCenter
    visible: root.overflows
    x: root.offset + root.lap
    text: root.text
    textFormat: Text.PlainText
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: root.pixelSize
    font.weight: root.fontWeight
    font.letterSpacing: root.letterSpacing
  }

  SequentialAnimation {
    id: scroll
    running: root.overflows && root.visible && root.running && root.width > 0
    loops: Animation.Infinite
    onStopped: root.offset = 0

    PauseAnimation { duration: root.hold }
    NumberAnimation {
      target: root
      property: "offset"
      from: 0
      to: -root.lap
      duration: Math.max(1, root.lap / root.speed * 1000)
      easing.type: Easing.InOutSine
    }
    PropertyAction { target: root; property: "offset"; value: 0 }
  }

  onTextChanged: {
    root.offset = 0
    if (scroll.running) scroll.restart()
  }

  onOverflowsChanged: if (!root.overflows) root.offset = 0
}
