import QtQuick
import qs.services

// Botón cuadrado de icono para la cabecera del historial: 36×36 redondeado en
// un cuadro visible (borde accent + relleno tenue, que se intensifica al pasar
// el cursor) con el glifo centrado con aire por los lados (Symbols Nerd Font /
// Material, sin assets). El área de clic es de 46×46 —5 px de margen por cada
// lado— para que sea fácil de acertar; el estado activo se indica desde fuera
// con el color.
Item {
  id: root

  signal clicked()
  property string glyph: ""
  property color color: Settings.muted
  property string fontFamily: Theme.fontSymbols
  // Los glifos Material de Symbols Nerd Font dibujan la tinta ~1.5 px a la
  // IZQUIERDA del centro del em-box (side bearings asimétricos): medido en
  // píxeles, md-plus y md-close quedan cX=52.5 vs caja cX=54. Con este offset
  // la tinta queda ópticamente centrada en el cuadro. Misma familia en todo
  // el shell (historial, panel), así que se aplica por defecto. 1.5 se pasaba
  // (tinta quedaba +0.5 px a la derecha, medido); 1.0 la deja a ~0.
  property real glyphOffsetX: 1.0
  // Lado del cuadro VISIBLE. El Item es 10 px mayor (5 de margen por lado) para
  // que el área de clic sea generosa.
  readonly property real box: 36

  // El área de clic se amplía FÍSICAMENTE, no con `anchors.margins: -5` sobre un
  // Item de 36: el `Row` de NotifHistory (spacing 8) cuenta lo que mida el Item,
  // así que con el margen negativo las áreas se pisaban 2 px. En el solape gana
  // la última declarada —la papelera—, de modo que se pulsaba "silenciar" y se
  // borraba todo el historial.
  implicitWidth: root.box + 10
  implicitHeight: root.box + 10

  Rectangle {
    width: root.box
    height: root.box
    anchors.centerIn: parent
    radius: 12
    color: Qt.alpha(Settings.foreground, area.containsMouse ? 0.10 : 0.04)
    border.color: Qt.alpha(Settings.accent, area.containsMouse ? 0.55 : 0.30)
    border.width: 1
    Behavior on color { ColorAnimation { duration: 120 } }
    Behavior on border.color { ColorAnimation { duration: 120 } }
  }

  Text {
    anchors.centerIn: parent
    anchors.horizontalCenterOffset: root.glyphOffsetX
    text: root.glyph
    color: root.color
    font.family: root.fontFamily
    font.pixelSize: 18
    textFormat: Text.PlainText
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}