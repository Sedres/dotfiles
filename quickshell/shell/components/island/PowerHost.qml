import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.power && island.door
    PowerMenu {
      id: powerContent
      anchors.fill: parent
    }
  }
}