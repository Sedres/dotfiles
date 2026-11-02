import QtQuick
import qs.services

Item {
  id: root
  property var island: null

  width: Settings.surfaceSizes.launcher.width
  height: Settings.surfaceSizes.launcher.height
  anchors.horizontalCenter: parent.horizontalCenter
  y: parent.height - height
  transformOrigin: Item.Bottom
  visible: island.launcher && island.door
  opacity: island.launcher && island.door && island.panelOpen ? 1 : 0
  scale: island.panelOpen ? 1 : 0.94
  Behavior on opacity { NumberAnimation { duration: Theme.durFade } }
  Behavior on scale { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }

  LauncherMenu {
    id: launcherContent
    anchors.fill: parent
  }
}