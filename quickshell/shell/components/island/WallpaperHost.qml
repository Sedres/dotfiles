import QtQuick
import qs.services

Item {
  id: root
  property var island: null
  anchors.fill: parent

  MorphHost {
    anchors.fill: parent
    active: island.wallpaper && island.door
    WallpaperMenu {
      id: wallpaperContent
      anchors.fill: parent
    }
  }
}
