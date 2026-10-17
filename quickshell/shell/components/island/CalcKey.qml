import QtQuick

import qs.services

// Botón del teclado de la calculadora. Jerarquía visual en tres niveles:
// número (tinta normal), operador (tinta de acento sobre acento tenue) y
// acción (AC/⌫ en segundo plano, "=" relleno de acento).
Rectangle {
  id: key

  property string text: ""
  property bool num: false
  property bool op: false
  property bool accent: false
  property bool equals: false

  signal pressed()

  radius: 14
  color: {
    if (equals) return Settings.accent
    if (op) return Qt.alpha(Settings.accent, 0.14)
    if (accent) return Qt.alpha(Settings.foreground, 0.10)
    return Qt.alpha(Settings.foreground, 0.05)
  }
  border.color: equals ? Qt.alpha(Settings.accent, 0.9) : Theme.silhouette(Settings.foreground)
  border.width: 1

  Text {
    anchors.centerIn: parent
    text: key.text
    font.pixelSize: key.equals ? 24 : (key.op ? 22 : 19)
    font.weight: Font.DemiBold
    color: {
      if (equals) return Settings.background
      if (op) return Settings.accent
      if (accent) return Settings.muted
      return Settings.foreground
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: parent.opacity = 0.9
    onExited: parent.opacity = 1.0
    onPressed: { parent.scale = 0.96 }
    onReleased: { parent.scale = 1.0; key.pressed() }
    onCanceled: { parent.scale = 1.0 }
  }

  Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
  Behavior on opacity { NumberAnimation { duration: 90 } }
}
