import QtQuick
import qs.services

// Botón de texto (`text`), tonal o relleno. Un solo componente para todo el panel.
Item {
  id: root

  property string text: ""
  property string variant: "text"
  property bool enabled: true
  property color tint: Theme.accent

  signal clicked()

  readonly property bool filled: variant === "filled"
  readonly property bool tonal: variant === "tonal"

  implicitWidth: Math.min(lbl.implicitWidth + 32, 240)
  implicitHeight: 40

  Rectangle {
    anchors.fill: parent
    radius: Theme.pill(height)
    color: !root.enabled ? Theme.surface(Theme.sBase)
         : root.filled ? (area.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
         : root.tonal ? (area.containsMouse ? Theme.accentMild : Theme.accentSoft)
         : (area.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
  }

  Text {
    id: lbl
    anchors.centerIn: parent
    width: Math.min(implicitWidth, Math.max(0, root.width - 24))
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideRight
    text: root.text
    textFormat: Text.PlainText
    color: !root.enabled ? Qt.alpha(Theme.muted, 0.45)
         : root.filled ? Theme.onAccent : root.tint
    font.pixelSize: Theme.tLabelL
    font.weight: Font.DemiBold
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.clicked()
  }
}
