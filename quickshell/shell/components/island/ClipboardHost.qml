import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.clipboard && island.door
    ClipboardPanel {
      id: clipboardContent
      anchors.fill: parent
    }
  }
}
