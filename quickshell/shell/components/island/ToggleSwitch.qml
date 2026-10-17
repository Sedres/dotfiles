import QtQuick
import qs.services

// Interruptor de píldora dibujado a mano: pista rellena con `tint` cuando está
// activo y círculo deslizante. El knob usa el background para "recortar"
// visualmente sobre la pista activa.
//
// `tint` por defecto es el accent, que es lo que usan el wifi y el Bluetooth. La
// VPN lo cambia a su verde porque su fila va teñida de ese color: un interruptor
// en accent dentro de una hoja donde todo lo demás es verde lee como un estado
// distinto del que dice el título.
Item {
  id: root

  property bool checked: false
  property color tint: Settings.accent
  // Sin `property bool enabled` propio: se usa el `Item.enabled` heredado. Con
  // una declarada aquí, `enabled: panel.bluetoothPresent` (el interruptor del
  // BT cuando no hay adaptador) escribía en la sombra y no en la de Item, así que
  // el `enabled` de Item se quedaba en `true` para siempre y este componente
  // seguía siendo "encendible" a propósito de su padre.
  signal toggled()

  width: 38
  height: 20

  Rectangle {
    id: track
    anchors.fill: parent
    radius: height / 2
    color: root.enabled
      ? (root.checked ? root.tint : Qt.alpha(Settings.muted, 0.38))
      : Qt.alpha(Settings.muted, 0.22)
    Behavior on color { ColorAnimation { duration: 160 } }

    Rectangle {
      width: 15
      height: 15
      radius: width / 2
      color: Settings.background
      border.color: Qt.alpha(Settings.foreground, root.checked ? 0.9 : 0.28)
      border.width: 1
      x: root.checked ? parent.width - width - 3 : 3
      anchors.verticalCenter: parent.verticalCenter
      Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
  }

  // El `enabled: root.enabled` explícito se puede quitar: un hijo de un Item
  // deshabilitado ya está deshabilitado en Qt (el estado se hereda por el árbol).
  // Se deja la línea fuera para no depender de ese comportamiento.
  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggled()
  }
}