import QtQuick
// Para teñir un icono que es imagen (la luna) con el mismo color que un glifo.
import Qt5Compat.GraphicalEffects
import qs.services

// Cabecera de una hoja: un chip con el icono, el título y un subtítulo de
// estado, y un interruptor opcional a la derecha. Es la misma pieza en todas
// las hojas, para que el primer vistazo sea igual en Wi‑Fi, cable, sonido…
Item {
  id: root

  property string glyph: ""
  property string glyphFont: Theme.fontPhosphor
  // Icono en imagen (SVG) en vez de glifo; se tiñe igual que el glifo.
  property string iconSource: ""
  // `on` pinta el chip con el color de estado (tint); apagado va neutro.
  property bool on: false
  property color tint: Settings.accent
  property string title: ""
  property string subtitle: ""
  property bool showSwitch: false
  property bool switchChecked: false
  property bool switchEnabled: true
  property color switchTint: Settings.accent
  signal toggled()

  width: parent ? parent.width : 0
  height: 72

  Rectangle {
    id: chip
    width: 44
    height: 44
    radius: 16
    anchors.left: parent.left
    anchors.leftMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    color: root.on ? Qt.alpha(root.tint, Theme.selectBg) : Qt.alpha(Settings.foreground, 0.08)
    Behavior on color { ColorAnimation { duration: 150 } }

    Image {
      id: iconImg
      visible: root.iconSource !== ""
      anchors.centerIn: parent
      width: 20
      height: 20
      source: root.iconSource
      sourceSize.width: 20
      sourceSize.height: 20
      smooth: true
    }

    ColorOverlay {
      visible: root.iconSource !== ""
      anchors.fill: iconImg
      source: iconImg
      color: root.on ? root.tint : Settings.foreground
    }

    Text {
      visible: root.iconSource === ""
      anchors.centerIn: parent
      text: root.glyph
      font.family: root.glyphFont
      font.pixelSize: 20
      color: root.on ? root.tint : Settings.foreground
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 150 } }
    }
  }

  Column {
    anchors.left: chip.right
    anchors.leftMargin: 14
    anchors.right: root.showSwitch ? sw.left : parent.right
    anchors.rightMargin: root.showSwitch ? 12 : 16
    anchors.verticalCenter: parent.verticalCenter
    spacing: 2

    Text {
      width: parent.width
      text: root.title
      font.pixelSize: 15
      font.weight: Font.DemiBold
      color: Settings.foreground
      elide: Text.ElideRight
      textFormat: Text.PlainText
    }

    Text {
      width: parent.width
      visible: root.subtitle !== ""
      text: root.subtitle
      font.pixelSize: 12
      color: root.on ? Qt.alpha(root.tint, 0.95) : Settings.muted
      elide: Text.ElideRight
      textFormat: Text.PlainText
    }
  }

  ToggleSwitch {
    id: sw
    visible: root.showSwitch
    anchors.right: parent.right
    anchors.rightMargin: 16
    anchors.verticalCenter: parent.verticalCenter
    checked: root.switchChecked
    enabled: root.switchEnabled
    tint: root.switchTint
    onToggled: root.toggled()
  }
}
