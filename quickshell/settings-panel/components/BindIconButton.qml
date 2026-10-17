import QtQuick
import qs.services
import qs.components

// Botón redondo de icono, para las acciones de una fila del editor de atajos
// (editar, borrar, añadir). Un `TextButton` no sirve aquí: es una píldora con
// texto y en una fila de atajo el sitio lo ocupa la combinación y la acción.
Item {
  id: root

  property string kind: ""
  property color color: Theme.muted
  signal clicked()

  implicitWidth: 36
  implicitHeight: 36
  width: 36
  height: 36

  Rectangle {
    anchors.fill: parent
    radius: Theme.pill(height)
    color: area.containsMouse ? Theme.surface(Theme.sBase) : "transparent"
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
  }

  Icon {
    anchors.centerIn: parent
    kind: root.kind
    size: 18
    color: area.containsMouse ? root.color : Qt.alpha(root.color, 0.85)
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
