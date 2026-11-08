import QtQuick
import qs.services

// Espectro compacto del panel de medios: seis barras que suben desde una línea
// base común, con el degradado del acento (más claro arriba) y caída suave.
//
// - Se enciende solo mientras la tarjeta está abierta (`active`): retiene Cava
//   al aparecer y lo suelta al desaparecer, igual que los medidores del shell.
// - En pausa las barras quedan como puntos (3 px) en vez de congelarse a media
//   altura: se lee "hay reproductor, pero no suena".
// - Si Cava aún no ha entregado datos, las barras se quedan en el mínimo y no
//   dejan un hueco vacío.
Item {
  id: root

  property color tint: Settings.accent
  property int count: 6
  // Índices de Cava que se muestrean: de graves (1) a agudos (10) de 12.
  property int from: 1
  property int to: 10
  property bool active: true
  property bool live: true

  readonly property bool onScreen: root.active && root.live && root.visible

  // `holding` es estado interno: no se expone como binding para no depender de
  // que el padre lo mantenga sincronizado.
  property bool _holding: false

  function sync(): void {
    var want = root.onScreen
    if (want === root._holding) return
    root._holding = want
    if (want) Cava.hold()
    else Cava.release()
  }

  onOnScreenChanged: root.sync()
  Component.onCompleted: {
    root.sync()
    root.rebuild()
  }
  Component.onDestruction: if (root._holding) Cava.release()

  // Interpola el array de Cava en la posición `t` (0..1) del widget.
  function levelAt(t: real): real {
    var s = Cava.smooth
    var n = s ? s.length : 0
    if (n === 0) return 0
    var f = root.from + (root.to - root.from) * t
    var i = Math.floor(f)
    var a = s[Math.max(0, Math.min(n - 1, i))] || 0
    var b = s[Math.max(0, Math.min(n - 1, i + 1))] || 0
    return a + (b - a) * (f - i)
  }

  // Niveles ya muestreados para las barras del widget. Se recalcula en cada
  // fotograma de Cava con un Connections (y no con un binding que llame a
  // levelAt) para que la dependencia sea explícita y el Repeater no tenga que
  // reevaluar la función por cada barra.
  property var lv: []
  function rebuild(): void {
    var out = new Array(root.count)
    for (var i = 0; i < root.count; i++)
      out[i] = root.levelAt(root.count > 1 ? i / (root.count - 1) : 0)
    root.lv = out
  }
  onCountChanged: root.rebuild()
  onFromChanged: root.rebuild()
  onToChanged: root.rebuild()

  Connections {
    target: Cava
    enabled: root.onScreen
    function onSmoothChanged() { root.rebuild() }
  }

  // 1 con música, 0 en pausa; animado para que las barras no salten.
  property real alive: Media.playing ? 1 : 0
  Behavior on alive {
    NumberAnimation { duration: 320; easing.type: Easing.OutCubic }
  }

  readonly property real barW: Math.max(2.5, width / (count * 1.7))
  readonly property real step: count > 1 ? (width - barW) / (count - 1) : 0

  Repeater {
    model: root.count

    Rectangle {
      required property int index

      readonly property real t: root.count > 1 ? index / (root.count - 1) : 0
      // Forma de arco: las barras de los extremos quedan algo más bajas, para
      // que el grupo se lea como un ecualizador y no como un bloque.
      readonly property real shape: 0.68 + 0.32 * Math.sin(Math.PI * (0.12 + 0.76 * t))
      readonly property real v: (root.lv[index] || 0) * root.alive * shape

      x: Math.round(index * root.step)
      width: root.barW
      height: Math.max(root.barW, root.height * (0.12 + 0.88 * v))
      anchors.verticalCenter: parent.verticalCenter
      radius: width / 2
      antialiasing: true

      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.lighter(root.tint, 1.18) }
        GradientStop { position: 1.0; color: Qt.darker(root.tint, 1.10) }
      }

      Behavior on height {
        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
      }
    }
  }
}
