import QtQuick
import qs.services

// Selector de pocas opciones: una píldora con un tramo por opción.
Rectangle {
  id: root

  property var options: []
  property var labels: []
  property string value: ""
  signal picked(string value)

  height: 40
  radius: height / 2
  color: Theme.surface(Theme.sLow)
  border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
  border.width: Theme.hairline

  Row {
    anchors.fill: parent
    anchors.margins: 3

    Repeater {
      model: root.options

      delegate: Rectangle {
        id: seg
        required property var modelData
        required property int index

        readonly property bool on: String(modelData) === root.value
        width: root.options.length > 0 ? (root.width - 6) / root.options.length : 0
        height: parent.height
        radius: height / 2
        color: seg.on ? Theme.accent
             : (segArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.motionShort } }

        Text {
          anchors.centerIn: parent
          width: parent.width - 12
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          text: root.labels[seg.index] !== undefined ? String(root.labels[seg.index]) : String(seg.modelData)
          textFormat: Text.PlainText
          color: seg.on ? Theme.onAccent : Qt.alpha(Theme.foreground, 0.9)
          font.pixelSize: Theme.tLabelL
          font.weight: seg.on ? Font.DemiBold : Font.Normal
        }

        MouseArea {
          id: segArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(String(seg.modelData))
        }
      }
    }
  }
}
