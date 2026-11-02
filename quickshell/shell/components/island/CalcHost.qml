import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.calc && island.door
    CalcPanel {
      id: calcContent
      anchors.fill: parent
    }
  }
}
