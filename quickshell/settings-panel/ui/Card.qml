import QtQuick
import qs.services

// Tarjeta de un grupo de ajustes que van juntos: icono, título, descripción,
// cuántos están cambiados y las filas. Se puede plegar.
Rectangle {
  id: root

  required property var modelData
  readonly property string groupId: String(root.modelData.id)
  readonly property bool collapsed: ConfigPanel.isCollapsed(root.groupId)
  readonly property bool linkable: root.modelData.link === true
  readonly property int changed: {
    var n = 0
    var ms = root.modelData.members || []
    for (var i = 0; i < ms.length; i++)
      if (ConfigPanel.isModified(String(ms[i]))) n++
    return n
  }

  width: parent ? parent.width : 0
  radius: Theme.radiusXxl
  color: Theme.surface(Theme.sBase)
  border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
  border.width: Theme.hairline
  implicitHeight: head.height + (root.collapsed ? 0 : body.implicitHeight + 12)

  Item {
    id: head
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: 84

    Rectangle {
      id: iconBox
      anchors.left: parent.left
      anchors.leftMargin: Theme.cardPadX
      anchors.verticalCenter: parent.verticalCenter
      width: 40
      height: 40
      radius: Theme.radiusM
      color: Theme.accentSoft

      Icon {
        anchors.centerIn: parent
        kind: String(root.modelData.icon)
        size: 20
        color: Theme.accent
      }
    }

    Column {
      anchors.left: iconBox.right
      anchors.leftMargin: 14
      anchors.right: actions.left
      anchors.rightMargin: 12
      anchors.verticalCenter: parent.verticalCenter
      spacing: 4

      Text {
        width: parent.width
        text: String(root.modelData.title)
        textFormat: Text.PlainText
        color: Theme.foreground
        font.pixelSize: Theme.tTitleM
        font.weight: Font.DemiBold
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        visible: text !== ""
        text: root.modelData.desc ? String(root.modelData.desc) : ""
        textFormat: Text.PlainText
        color: Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tBodyM
        elide: Text.ElideRight
      }
    }

    Row {
      id: actions
      anchors.right: parent.right
      anchors.rightMargin: Theme.cardPadX
      anchors.verticalCenter: parent.verticalCenter
      spacing: 8

      Rectangle {
        visible: root.changed > 0 && !root.collapsed
        height: 26
        width: chipTxt.implicitWidth + 20
        radius: height / 2
        color: Theme.accentSoft
        anchors.verticalCenter: parent.verticalCenter
        Text {
          id: chipTxt
          anchors.centerIn: parent
          text: root.changed === 1 ? Lang.tr("group.changed1") : Lang.trf("group.changedN", { n: root.changed })
          textFormat: Text.PlainText
          color: Theme.accent
          font.pixelSize: Theme.tLabelM
          font.weight: Font.DemiBold
        }
      }

      Rectangle {
        visible: root.linkable
        width: 40
        height: 40
        radius: 20
        anchors.verticalCenter: parent.verticalCenter
        color: ConfigPanel.isLinked(root.groupId) ? Theme.accentSoft
             : (linkArea.containsMouse ? Theme.surface(Theme.sHigh) : "transparent")
        Icon {
          anchors.centerIn: parent
          kind: ConfigPanel.isLinked(root.groupId) ? "swap" : "link-simple"
          size: 18
          color: ConfigPanel.isLinked(root.groupId) ? Theme.accent : Qt.alpha(Theme.muted, 0.95)
        }
        MouseArea {
          id: linkArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: ConfigPanel.toggleLink(root.groupId)
        }
      }

      Rectangle {
        width: 40
        height: 40
        radius: 20
        anchors.verticalCenter: parent.verticalCenter
        color: foldArea.containsMouse ? Theme.surface(Theme.sHigh) : "transparent"
        Icon {
          anchors.centerIn: parent
          kind: root.collapsed ? "caret-right" : "caret-down"
          size: 16
          color: Qt.alpha(Theme.muted, 0.95)
        }
        MouseArea {
          id: foldArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: ConfigPanel.setCollapsed(root.groupId, !root.collapsed)
        }
      }
    }
  }

  Column {
    id: body
    visible: !root.collapsed
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: head.bottom
    spacing: 0

    Repeater {
      model: root.modelData.members

      delegate: SettingRow {
        required property int index
        grouped: true
        last: index === root.modelData.members.length - 1
        width: body.width
      }
    }
  }
}
