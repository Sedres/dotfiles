import QtQuick

import qs.services

// Control de la grabación: contexto y estado arriba, tiempo en el centro y
// controles con prioridad visual abajo. No hereda la composición de RecordPanel.
Item {
  id: root

  readonly property int pad: 16
  readonly property int contentW: width - 2 * pad
  readonly property color tint: Record.error !== "" ? Theme.danger
    : (Record.recording ? Theme.recording : Settings.accent)

  width: Settings.surfaceSizes.record.width
  height: Settings.surfaceSizes.record.height
  anchors.centerIn: parent

  focus: Record.expanded
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: Record.expanded && root.visible
    onTriggered: {
      if (Record.expanded && root.visible && !root.activeFocus)
        root.forceActiveFocus()
    }
  }
  Keys.onEscapePressed: (e) => {
    if (Record.expanded) { e.accepted = true; Record.closeOptions() }
  }

  Item {
    id: header
    anchors.top: parent.top
    anchors.topMargin: 13
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    height: 20

    Text {
      id: title
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Lang.tr("rec.title") + " / " + Record.modeLabel
      font.pixelSize: 12
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }
    Item {
      id: statusTag
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: statusRow.implicitWidth + 16
      height: 20
      Rectangle {
        anchors.fill: parent
        radius: 7
        color: Qt.alpha(root.tint, 0.13)
        border.width: 1
        border.color: Qt.alpha(root.tint, 0.35)
      }
      Row {
        id: statusRow
        anchors.centerIn: parent
        spacing: 6
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: 6
          height: 6
          radius: 3
          color: root.tint
          SequentialAnimation on opacity {
            running: Record.recording && !Record.paused
            loops: Animation.Infinite
            NumberAnimation { to: 0.25; duration: 420; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 420; easing.type: Easing.InOutSine }
          }
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Record.hintText
          font.pixelSize: 10
          font.weight: Font.DemiBold
          color: root.tint
          textFormat: Text.PlainText
        }
      }
    }
  }

  Item {
    id: body
    anchors.top: header.bottom
    anchors.topMargin: 4
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: controls.top
    anchors.bottomMargin: 4

    Column {
      width: root.contentW
      anchors.centerIn: parent
      spacing: 4
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Record.displayText
        font.pixelSize: 48
        font.weight: Font.DemiBold
        color: root.tint
        textFormat: Text.PlainText
      }
      Text {
        width: root.contentW
        horizontalAlignment: Text.AlignHCenter
        text: Record.error !== "" ? Record.error : Record.fileName
        font.pixelSize: 10
        color: Record.error !== "" ? Theme.danger : Settings.muted
        elide: Record.error !== "" ? Text.ElideRight : Text.ElideLeft
        textFormat: Text.PlainText
      }
    }
  }

  Item {
    id: controls
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 13
    height: 32

    // Voz: un interruptor pequeño y explícito, modificable durante la captura.
    Item {
      id: micControl
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: micLabel.implicitWidth + 46
      height: parent.height
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: Qt.alpha(Settings.foreground, 0.045)
        border.width: 1
        border.color: Qt.alpha(Settings.foreground, 0.1)
      }
      Text {
        id: micLabel
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: Lang.tr("rec.sound.mic")
        font.pixelSize: 10
        color: Record.mic ? Settings.foreground : Settings.muted
        textFormat: Text.PlainText
      }
      ToggleSwitch {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        checked: Record.mic
        tint: Settings.accent
        onToggled: Record.toggleMic()
      }
      visible: Record.recording
    }

    Item {
      id: pauseButton
      x: parent.width - stopButton.width - 10 - 82
      anchors.verticalCenter: parent.verticalCenter
      width: 82
      height: parent.height
      visible: Record.recording
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: pauseArea.containsMouse ? Qt.alpha(Settings.foreground, 0.11)
                                       : Qt.alpha(Settings.foreground, 0.045)
        border.width: 1
        border.color: Qt.alpha(Settings.foreground, 0.11)
      }
      Row {
        anchors.centerIn: parent
        spacing: 5
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Record.paused ? Glyphs.play : Glyphs.pause
          font.family: Theme.fontPhosphor
          font.pixelSize: 12
          color: pauseArea.containsMouse ? Settings.foreground : Settings.muted
          textFormat: Text.PlainText
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Record.paused ? Lang.tr("rec.resume") : Lang.tr("rec.pause")
          font.pixelSize: 10
          font.weight: Font.DemiBold
          color: pauseArea.containsMouse ? Settings.foreground : Settings.muted
          textFormat: Text.PlainText
        }
      }
      MouseArea {
        id: pauseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Record.togglePause()
      }
    }

    Item {
      id: stopButton
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 88
      height: parent.height
      visible: Record.recording
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: stopArea.containsMouse ? Theme.recording : Qt.alpha(Theme.recording, 0.82)
        Behavior on color { ColorAnimation { duration: 120 } }
      }
      Row {
        anchors.centerIn: parent
        spacing: 5
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Glyphs.close
          font.family: Theme.fontPhosphor
          font.pixelSize: 12
          color: Settings.background
          textFormat: Text.PlainText
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("rec.stop")
          font.pixelSize: 10
          font.weight: Font.DemiBold
          color: Settings.background
          textFormat: Text.PlainText
        }
      }
      MouseArea {
        id: stopArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Record.stop()
      }
    }

    Item {
      id: dismissButton
      anchors.fill: parent
      visible: !Record.recording && (Record.finished || Record.error !== "")
      Rectangle {
        anchors.fill: parent
        radius: 8
        color: dismissArea.containsMouse ? Qt.alpha(Settings.accent, 0.22)
                                         : Qt.alpha(Settings.accent, 0.12)
        border.width: 1
        border.color: Qt.alpha(Settings.accent, 0.35)
      }
      Text {
        anchors.centerIn: parent
        text: Glyphs.check + "  " + Lang.tr("rec.discard")
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: Settings.accent
        textFormat: Text.PlainText
      }
      MouseArea {
        id: dismissArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Record.dismiss()
      }
    }

    Text {
      anchors.centerIn: parent
      visible: !Record.recording && !Record.finished && Record.error === ""
      text: Record.hintText
      font.pixelSize: 10
      color: Settings.muted
      textFormat: Text.PlainText
    }
  }
}
