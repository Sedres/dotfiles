import QtQuick
import qs.services

// Slider de nivel de Material 3 Expressive, construido sobre la barra
// COMPARTIDA `LevelBar` (el MISMO deslizador que el OSD y el de la luz
// nocturna) para que todo el sistema vaya en sintonía:
//  - Icono incrustado en una tapa circular que da inicio al track (fondo
//    sutil tipo burbuja, glifo tintado según estado).
//  - Pista de 16 con los extremos de semicírculo, relleno accent y manija fina
//    de 4 px que se ensancha al pulsarla, con halo al arrastrar.
//  - `value` viene ligado del servicio (Audio.volumePct, Brightness.level…);
//    al arrastrar (o clicar en la pista) emite `changed(v)` con el 0..100.
//    Tras soltar, la manija se queda en el último valor pedido hasta que el
//    servicio confirma (sin rebote ni animación); solo si el hardware recorta
//    el valor (clamp) cae al valor real al poco rato.
Item {
  id: root

  implicitHeight: 52

  // Hueco icono → barra: la barra arranca con este margen desde el borde
  // izquierdo (tras la tapa del icono). En el rediseño Android 16 la tapa
  // creció a 40 px y 62 px dejan 22 px de aire entre la tapa y el track
  // (antes 48 px con tapa de 30: el relleno quedaba pegado al icono).
  readonly property int iconCapWidth: 62

  property int value: 0                       // 0..100 (desde el servicio)
  property string iconGlyph: ""               // glifo Symbols Nerd Font del icono
  property color iconColor: Settings.foreground
  property color accent: Settings.accent
  property bool interactive: true
  property string suffix: "%"

  signal changed(int amount)
  signal settingsRequested()
  // Clic izquierdo en el ICONO (tapa): acción rápida del dueño. En el panel,
  // brillo → mínimo y volumen → silenciar/activar; el que no la conecte no
  // hace nada. La tapa se ilumina en hover (pista de que es clicable) y el
  // clic derecho sigue abriendo la hoja (settingsRequested).
  signal iconClicked()

  opacity: root.interactive ? 1 : 0.45
  Behavior on opacity { NumberAnimation { duration: 140 } }

  // Tamaño del icono normalizado por glifo: los glifos MD de volumen tienen
  // menos "tinta" (h ~26-30) que los de brillo (h ~38) a igual pixelSize, y a
  // pixelSize se ve enano. Se mide la altura de tinta de cada glifo a
  // pixelSize 40 y se escala para igualar ~19 px de tinta (el brillo a 20).
  // La tabla vive en `Glyphs.mdInk`, la única fuente.
  readonly property real iconPixelSize: {
    var ink = Glyphs.mdInk(root.iconGlyph.codePointAt(0))
    if (!ink) return 20
    var target = 20 * 38 / 40          // tinta objetivo del brillo a 20 px
    return Math.round(40 * target / ink * 10) / 10
  }

  // ── Porcentaje (derecha) ───────────────────────────────────────────────────
  Text {
    id: pctText
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: 42
    horizontalAlignment: Text.AlignRight
    // La lectura viene de la barra compartida (sigue al dedo mientras se
    // arrastra y espera la confirmación del servicio al soltar).
    text: bar.display + root.suffix
    font.pixelSize: 12
    font.weight: Font.DemiBold
    color: Settings.muted
    textFormat: Text.PlainText
  }

  // ── Tapa-icono + barra compartida ──────────────────────────────────────────
  Item {
    id: track
    anchors.left: parent.left
    anchors.right: pctText.left
    anchors.rightMargin: 10
    anchors.verticalCenter: parent.verticalCenter
    height: 44                     // zona de agarre generosa

    // Tapa circular con el icono (da inicio al track, como el OSD). Se
    // ilumina al pasar el ratón: es clicable (clic izquierdo = acción rápida
    // del dueño, p. ej. brillo mínimo/máximo o silenciar volumen).
    Rectangle {
      id: iconCap
      width: 40
      height: 40
      radius: 20
      x: 0
      y: (parent.height - height) / 2
      color: Qt.alpha(Settings.foreground, iconArea.containsMouse ? 0.14 : 0.06)
      border.width: 1
      border.color: Qt.alpha(Settings.foreground, 0.10)
      Behavior on color { ColorAnimation { duration: 130 } }

      Text {
        anchors.centerIn: parent
        text: root.iconGlyph
        color: root.iconColor
        font.family: Theme.fontSymbols
        font.pixelSize: root.iconPixelSize
      }
    }

    // Clic izquierdo en el icono (acción rápida). Solo acepta el izquierdo:
    // el derecho lo coge `settingsArea` (hoja) y el arrastre de la barra no
    // se toca (la barra arranca tras este margen).
    MouseArea {
      id: iconArea
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: root.iconCapWidth
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton
      onClicked: root.iconClicked()
    }

    // La barra compartida, con la figura de M3 Expressive: pista de 16 con los
    // extremos de semicírculo y la manija fina de 4 px. La zona de agarre de
    // arriba mide 44, que es justo la manija de la ficha, así que la barra la
    // llena entera y no hay ninguna medida escrita aquí.
    LevelBar {
      id: bar
      anchors.left: parent.left
      anchors.leftMargin: root.iconCapWidth
      anchors.right: parent.right
      // Ocupa TODA la zona de agarre en vez de medir 44: aquí la zona mide 44 y
      // la manija sale justa, sin tener el número escrito en dos sitios.
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      value: root.value
      barColor: root.accent
      interactive: root.interactive
      onChanged: (v) => root.changed(v)
    }
  }

  // Clic derecho = hoja de ajustes (brillo → Pantalla, sonido → Sonido),
  // igual que el clic derecho de las tarjetas de la cuadrícula. Solo acepta
  // el botón derecho: los clics y arrastres con el izquierdo pasan intactos
  // a la barra (LevelBar) de debajo, así que el slider NO cambia de diseño.
  MouseArea {
    id: settingsArea
    anchors.fill: parent
    acceptedButtons: Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: root.settingsRequested()
  }
}