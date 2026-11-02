import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.recShown && island.door && Record.menuOpen
    RecordPanel {
      id: recordContent
    }
  }
}
