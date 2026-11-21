import QtQuick
import qs.services

// Desplegable de muchas opciones. El menú sale bajo el botón y se cierra al
// elegir o al pulsar fuera (la tarjeta no recorta, así que sale completo).
Item {
  id: root

  property var options: []
  property var labels: []
  property string value: ""
  property bool open: false
  signal picked(string value)

  width: 240
  height: 40

  function labelOf(i: int): string {
    var l = root.labels[i]
    return l !== undefined && l !== null && String(l) !== "" ? String(l) : String(root.options[i])
  }

  function currentLabel(): string {
    for (var i = 0; i < root.options.length; i++)
      if (String(root.options[i]) === root.value) return root.labelOf(i)
    return root.value
  }

  Rectangle {
    id: face
    anchors.fill: parent
    radius: height / 2
    color: faceArea.containsMouse || root.open ? Theme.surface(Theme.sHigh) : Theme.surface(Theme.sBase)
    border.color: root.open ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: root.open ? 2 : Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }

    Text {
      anchors.left: parent.left
      anchors.leftMargin: 16
      anchors.right: chevron.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      elide: Text.ElideRight
      text: root.currentLabel()
      textFormat: Text.PlainText
      color: Theme.foreground
      font.pixelSize: Theme.tBodyM
    }

    Icon {
      id: chevron
      anchors.right: parent.right
      anchors.rightMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      kind: "caret-down"
      size: 14
      rotation: root.open ? 180 : 0
      color: Qt.alpha(Theme.muted, 0.95)
      Behavior on rotation { NumberAnimation { duration: Theme.motionShort } }
    }

    MouseArea {
      id: faceArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.open = !root.open
    }
  }

  Rectangle {
    id: menu
    visible: root.open
    z: 30
    x: 0
    y: root.height + 6
    width: root.width
    height: Math.min(menuCol.implicitHeight + 12, 280)
    radius: Theme.radiusM
    color: Theme.panelFill
    border.color: Theme.outlineColor(Theme.outlineVariant)
    border.width: Theme.hairline
    clip: true

    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      color: Theme.surface(Theme.sHigh)
    }

    Flickable {
      anchors.fill: parent
      anchors.margins: 6
      contentHeight: menuCol.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: menuCol
        width: parent.width
        spacing: 2

        Repeater {
          model: root.options

          delegate: Rectangle {
            id: item
            required property var modelData
            required property int index
            readonly property bool on: String(modelData) === root.value
            width: menuCol.width
            height: 36
            radius: Theme.pill(height)
            color: on ? Theme.accentSoft
                 : (itemArea.containsMouse ? Theme.surface(Theme.sHighest) : "transparent")

            Text {
              anchors.left: parent.left
              anchors.leftMargin: 14
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
              text: root.labelOf(item.index)
              textFormat: Text.PlainText
              color: item.on ? Theme.accent : Theme.foreground
              font.pixelSize: Theme.tBodyM
              font.weight: item.on ? Font.DemiBold : Font.Normal
            }

            MouseArea {
              id: itemArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.open = false
                root.picked(String(item.modelData))
              }
            }
          }
        }
      }
    }
  }
}
