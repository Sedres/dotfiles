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

  implicitWidth: root.diameter
  implicitHeight: root.diameter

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