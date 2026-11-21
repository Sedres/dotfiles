import QtQuick
import qs.services

// Interruptor on/off. `checked` es lo que se pinta; el dueño decide si lo guarda.
Rectangle {
  id: root

  property bool checked: false
  signal toggled(bool value)

  implicitWidth: 52
  implicitHeight: 32
  width: implicitWidth
  height: implicitHeight
  radius: height / 2
  color: checked ? Theme.accent : Theme.surface(Theme.sHighest)
  border.color: checked ? "transparent" : Qt.alpha(Theme.foreground, Theme.outline)
  border.width: checked ? 0 : Theme.hairline
  Behavior on color { ColorAnimation { duration: Theme.motionShort } }

  Rectangle {
    width: 24
    height: 24
    radius: 12
    anchors.verticalCenter: parent.verticalCenter
    x: root.checked ? root.width - width - 4 : 4
    color: root.checked ? Theme.onAccent : Qt.alpha(Theme.muted, 0.95)
    Behavior on x { NumberAnimation { duration: Theme.motionShort; easing.type: Easing.OutCubic } }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggled(!root.checked)
  }
}
