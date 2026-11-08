import QtQuick
import qs.services

// Botón circular de icono (Phosphor-Bold) con hover: chip redondo tenue que se
// intensifica al pasar el cursor. Usado en los controles del reproductor
// (anterior / play‑pausa / siguiente). El botón principal pasa `tint` (accent)
// para el relleno suave y `color` accent para el glifo.
Item {
  id: root

  signal clicked()
  property string glyph: ""
  property real glyphSize: 20
  property int diameter: 40
  property color color: Settings.foreground
  property color tint: "transparent"    // relleno accent suave (acción principal)
  // Fuente del glifo. Por defecto Phosphor-Bold (el idioma de la shell), pero
  // "" para los que son un signo de texto y no un icono de Phosphor (↺ ✕ ✓) —
  // así no se relyan de la sustitución de glifos de la fuente de iconos.
  property string fontFamily: Theme.fontPhosphor
  // Crecimiento opcional al pasar el ratón. Apagado por defecto: los botones
  // de los paneles no cambian; el reproductor lo enciende para dar vida a los
  // controles sin mover el layout (scale no ocupa sitio).
  property bool grow: false
  property real growScale: 1.06

  implicitWidth: root.diameter
  implicitHeight: root.diameter
  scale: root.grow && hoverArea.containsMouse ? root.growScale : 1
  Behavior on scale {
    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
  }

  Rectangle {
    anchors.fill: parent
    radius: width / 2
    color: root.tint.a > 0
      ? Qt.alpha(root.tint, hoverArea.containsMouse ? 0.40 : 0.28)
      : Qt.alpha(Settings.foreground, hoverArea.containsMouse ? 0.10 : 0.05)
    border.color: root.tint.a > 0 ? Qt.alpha(root.tint, 0.5) : "transparent"
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
  }

  Text {
    anchors.centerIn: parent
    text: root.glyph
    font.family: root.fontFamily
    font.pixelSize: root.glyphSize
    color: root.color
    textFormat: Text.PlainText
  }

  MouseArea {
    id: hoverArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}