import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.timer && island.door && Chrono.configOpen
    ChronoPanel {
      id: chronoContent
    }
  }
}
