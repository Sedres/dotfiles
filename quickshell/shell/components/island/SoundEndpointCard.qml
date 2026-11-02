import QtQuick

import qs.services

// Acordeón para un endpoint de audio (salida o entrada). El encabezado siempre
// queda visible; nivel y dispositivos aparecen solo al desplegarlo.
Item {
  id: root

  property string title: ""
  property string activeLabel: ""
  property string levelLabel: ""
  property string headerGlyph: ""
  property string sliderGlyph: ""
  property int value: 0
  property bool muted: false
  property bool input: false
  property bool expanded: false
  property string defaultName: ""
  property var devices: []

  signal toggleRequested()
  signal levelChanged(int value)
  signal muteToggled()
  signal deviceSelected(string name)

  readonly property int headerH: 36
  readonly property int detailH: root.devices.length > 0
    ? 90 + root.devices.length * 40 : 104
  implicitHeight: 32 + headerH + (root.expanded ? 12 + root.detailH : 0)
  height: implicitHeight
  clip: true
  Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

  Rectangle {
    anchors.fill: parent
    radius: 22
    color: Qt.alpha(Settings.foreground, 0.08)
    border.width: 1
    border.color: Qt.alpha(Settings.foreground, 0.06)
  }

  Item {
    id: header
    x: 16
    y: 16
    width: parent.width - 32
    height: root.headerH

    Rectangle {
      anchors.fill: parent
      radius: 12
      color: headerArea.containsMouse ? Qt.alpha(Settings.foreground, 0.07) : "transparent"
      Behavior on color { ColorAnimation { duration: 120 } }
    }

    Rectangle {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 30
      height: 30
      radius: 15
      color: Qt.alpha(Settings.foreground, 0.09)
      Text {
        anchors.centerIn: parent
        text: root.headerGlyph
        font.family: Theme.fontSymbols
        font.pixelSize: 15
        color: Settings.foreground
        textFormat: Text.PlainText
      }
    }

    Text {
      id: heading
      anchors.left: parent.left
      anchors.leftMargin: 42
      anchors.verticalCenter: parent.verticalCenter
      text: root.title
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }
    Text {
      anchors.left: heading.right
      anchors.leftMargin: 10
      anchors.right: levelStatus.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      text: root.activeLabel
      font.pixelSize: 10
      color: Settings.muted
      elide: Text.ElideLeft
      textFormat: Text.PlainText
    }
    Text {
      id: levelStatus
      anchors.right: chevron.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      text: root.levelLabel
      font.pixelSize: 10
      font.weight: Font.DemiBold
      color: root.muted ? Settings.muted : Settings.accent
      textFormat: Text.PlainText
    }
    Text {
      id: chevron
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: "›"
      rotation: root.expanded ? 90 : 0
      font.pixelSize: 16
      color: Settings.muted
      textFormat: Text.PlainText
      Behavior on rotation { NumberAnimation { duration: 160 } }
    }
    MouseArea {
      id: headerArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggleRequested()
    }
  }

  Item {
    id: details
    x: 16
    y: 16 + root.headerH + 12
    width: parent.width - 32
    height: root.detailH
    visible: root.expanded

    LevelSlider {
      id: levelSlider
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: 52
      value: root.value
      iconGlyph: root.sliderGlyph
      iconColor: root.muted ? Settings.muted : Settings.foreground
      onChanged: (v) => root.levelChanged(v)
      onIconClicked: root.muteToggled()
    }

    // Sin dispositivos: mensaje bajo el control de nivel.
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: levelSlider.bottom
      anchors.topMargin: 12
      height: 40
      visible: root.devices.length === 0
      Text {
        anchors.fill: parent
        verticalAlignment: Text.AlignVCenter
        text: root.input ? Lang.tr("snd.noInput") : Lang.tr("snd.noOutput")
        font.pixelSize: 11
        color: Settings.muted
        textFormat: Text.PlainText
      }
    }

    Text {
      id: deviceHeading
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: levelSlider.bottom
      anchors.topMargin: 12
      height: 14
      visible: root.devices.length > 0
      text: root.input ? Lang.tr("snd.chooseInput") : Lang.tr("snd.chooseOutput")
      font.pixelSize: 10
      font.weight: Font.DemiBold
      color: Settings.muted
      textFormat: Text.PlainText
    }

    Item {
      id: deviceRows
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: deviceHeading.bottom
      anchors.topMargin: 12
      height: root.devices.length * 40
      visible: root.devices.length > 0

      Repeater {
        model: root.devices
        delegate: Item {
          id: deviceRow
          required property var modelData
          required property int index
          readonly property bool active: modelData.name === root.defaultName
          x: 0
          y: index * 40
          width: deviceRows.width
          height: 40

          Rectangle {
            anchors.fill: parent
            radius: 13
            color: rowArea.containsMouse
              ? Qt.alpha(Settings.foreground, 0.1)
              : deviceRow.active ? Qt.alpha(Settings.accent, 0.15) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
          }
          Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.input ? root.headerGlyph
              : String.fromCodePoint(modelData.muted ? 0xF04C4
                : (modelData.name.indexOf("bluez") >= 0 ? 0xF09A2 : 0xF04C3))
            font.family: Theme.fontSymbols
            font.pixelSize: 15
            color: deviceRow.active ? Settings.accent
              : (modelData.muted ? Settings.muted : Settings.foreground)
            textFormat: Text.PlainText
          }
          Text {
            anchors.left: parent.left
            anchors.leftMargin: 36
            anchors.right: parent.right
            anchors.rightMargin: 64
            anchors.verticalCenter: parent.verticalCenter
            text: modelData.description
            font.pixelSize: 12
            font.weight: deviceRow.active ? Font.DemiBold : Font.Normal
            color: deviceRow.active ? Settings.accent : Settings.foreground
            elide: Text.ElideRight
            textFormat: Text.PlainText
          }
          Text {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: deviceRow.active ? Lang.tr("snd.active")
              : (!root.input && modelData.muted ? Lang.tr("snd.muted")
                : (!root.input && modelData.volumePct >= 0 ? modelData.volumePct + " %" : ""))
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: deviceRow.active ? Settings.accent : Settings.muted
            textFormat: Text.PlainText
          }
          MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.deviceSelected(modelData.name)
          }
        }
      }
    }
  }
}
