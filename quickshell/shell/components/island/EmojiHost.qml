import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.emoji && island.door
    EmojiPanel {
      id: emojiContent
      anchors.fill: parent
    }
  }
}
