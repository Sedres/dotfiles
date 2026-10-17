import QtQuick

import qs.services

// Botón cuadrado del menú de energía: chip con solo el glifo en una fila.
// El estado `selected` — marcado por la navegación del menú (flechas o hover
// del ratón) — ilumina el borde en acento (el "anillo"), sube la intensidad
// del fondo y crece un poco. `destructive` (Apagar) mantiene los acentos rojos.
// Emite `hovered` al entrar el ratón para que el menú sincronice la selección;
// el clic ejecuta `actionName` directamente.
Item {
  id: root

  signal hovered()

  // Glifo FontAwesome (Symbols Nerd Font). Por defecto apagar; el menú de
  // energía pasa el suyo. Vive en Glyphs, donde está el resto.
  property string glyph: Glyphs.faPower
  property string actionName: "poweroff"
  // OJO: `destructive` es el SENTIDO (esta acción rompe algo) y `Theme.danger`
  // es el color. No son lo mismo y por eso no comparten nombre.
  property bool destructive: false  // Apagar: acentos en Theme.danger
  property bool selected: false
  property string fontFamily: Theme.fontSymbols

  // implicit*, no width/height fijos: los otros tres botones (CircleButton,
  // IconButton, TextButton) se dimensionan así, y así este también.
  implicitWidth: 58
  implicitHeight: 58

  Rectangle {
    id: bg
    anchors.fill: parent
    radius: 12
    color: root.selected
      ? Qt.alpha(root.destructive ? Theme.danger : Settings.accent, 0.32)
      : Qt.alpha(root.destructive ? Theme.danger : Settings.accent, 0.12)
    // Borde tenue como el de la cápsula; al seleccionar se ilumina con el
    // acento y engorda (efecto "anillo").
    border.width: root.selected ? 1.5 : 1
    border.color: root.selected
      ? Qt.alpha(root.destructive ? Theme.danger : Settings.accent, 0.9)
      : Theme.silhouette(Settings.foreground)
    Behavior on color { ColorAnimation { duration: 140 } }
    Behavior on border.color { ColorAnimation { duration: 140 } }
    Behavior on border.width { NumberAnimation { duration: 140 } }
  }

  Text {
    anchors.centerIn: parent
    text: root.glyph
    // Apagar siempre en rojo; el resto pasa de foreground (chip) a acento.
    color: root.destructive ? Theme.danger
      : (root.selected ? Settings.accent : Settings.foreground)
    font.family: root.fontFamily
    font.pixelSize: 22
    Behavior on color { ColorAnimation { duration: 140 } }
  }

  MouseArea {
    id: hover
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onHoveredChanged: if (hover.containsMouse) root.hovered()
    onClicked: Power.perform(root.actionName)
  }

  scale: root.selected ? 1.05 : 1
  Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
}