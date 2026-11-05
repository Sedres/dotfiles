import QtQuick

import qs.services

// Config del grabador: selector de modo visible, obturador circular independiente
// y ajustes en una fila propia. El selector y el obturador nunca comparten zona.
Item {
  id: root

  readonly property int pad: 16
  readonly property int contentW: width - 2 * pad
  readonly property int footerH: 31
  readonly property int controlH: 27
  readonly property bool opened: Record.menuOpen
  readonly property bool selecting: Record.isRegion || Record.isWindow
  readonly property bool actionEnabled: Record.active
    ? Record.recording : Record.available
  readonly property string actionText: Record.active
    ? (Record.recording ? Lang.tr("rec.stop") : Record.hintText)
    : (Record.isWindow ? Lang.tr("rec.action.window")
      : Record.isRegion ? Lang.tr("rec.action.region")
      : Lang.tr("rec.action.start"))

  width: Settings.surfaceSizes.record.width
  height: Settings.surfaceSizes.record.height
  anchors.centerIn: parent

  readonly property var modes: [
    { mode: "screen", label: Lang.tr("rec.mode.screen"), glyph: String.fromCodePoint(0xE32E) },
    { mode: "region", label: Lang.tr("rec.mode.region"), glyph: String.fromCodePoint(0xE1D4) },
    { mode: "window", label: Lang.tr("rec.mode.window"), glyph: String.fromCodePoint(0xE5DA) }
  ]
  readonly property var fpsValues: {
    var values = Record.fpsList.slice()
    if (values.indexOf(Record.fps) < 0) values.push(Record.fps)
    return values
  }

  focus: root.opened
  onVisibleChanged: { if (root.visible) root.forceActiveFocus() }
  Timer {
    interval: 60
    repeat: true
    running: root.opened && root.visible
    onTriggered: { if (root.opened && root.visible && !root.activeFocus) root.forceActiveFocus() }
  }
  MouseArea {
    anchors.fill: parent
    onClicked: Record.closeMenu()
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
      text: Lang.tr("rec.title")
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }
    Text {
      anchors.left: title.right
      anchors.leftMargin: 10
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: Record.dir
      font.pixelSize: 10
      color: Settings.muted
      elide: Text.ElideLeft
      textFormat: Text.PlainText
    }
  }

  Item {
    id: body
    anchors.top: header.bottom
    anchors.topMargin: 5
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    anchors.bottomMargin: 5

    Column {
      id: stack
      width: root.contentW
      anchors.centerIn: parent
      spacing: 3

      // Modo: tarjetas pequeñas con icono, nombre y selección inequívoca.
      Item {
        id: modeRow
        width: root.contentW
        height: 27
        Repeater {
          model: root.modes
          delegate: Item {
            id: modeButton
            required property var modelData
            required property int index
            readonly property bool selected: Record.mode === modelData.mode
            width: (modeRow.width - 12) / 3
            height: modeRow.height
            x: index * (width + 6)

            Rectangle {
              anchors.fill: parent
              radius: 8
              color: modeButton.selected ? Qt.alpha(Settings.accent, 0.17)
                : modeArea.containsMouse ? Qt.alpha(Settings.foreground, 0.08)
                                         : Qt.alpha(Settings.foreground, 0.04)
              border.width: modeButton.selected ? 1 : 0
              border.color: Qt.alpha(Settings.accent, 0.75)
              Behavior on color { ColorAnimation { duration: 120 } }
            }
            Row {
              anchors.centerIn: parent
              spacing: 5
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: modeButton.modelData.glyph
                font.family: Theme.fontPhosphor
                font.pixelSize: 13
                color: modeButton.selected ? Settings.accent : Settings.muted
                textFormat: Text.PlainText
              }
              Text {
                anchors.verticalCenter: parent.verticalCenter
                text: modeButton.modelData.label
                font.pixelSize: 10
                font.weight: modeButton.selected ? Font.DemiBold : Font.Medium
                color: modeButton.selected ? Settings.accent : Settings.foreground
                textFormat: Text.PlainText
              }
            }
            MouseArea {
              id: modeArea
              anchors.fill: parent
              hoverEnabled: true
              enabled: !Record.active
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: Record.setMode(modeButton.modelData.mode)
            }
          }
        }
      }

      // Obturador propio: punto rojo para empezar, ✕ para detener. El modo no
      // puede pisarlo porque ocupa una fila distinta, igual que los ajustes.
      Item {
        id: shutter
        width: 68
        height: 68
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property bool hovered: shutterArea.containsMouse
        Rectangle {
          anchors.fill: parent
          radius: width / 2
          color: Record.active
            ? Qt.alpha(Theme.recording, shutter.hovered ? 0.25 : 0.16)
            : Qt.alpha(Theme.recording, shutter.hovered ? 0.2 : 0.1)
          border.width: 2
          border.color: Qt.alpha(Theme.recording, shutter.hovered ? 0.95 : 0.65)
          Behavior on color { ColorAnimation { duration: 120 } }
        }
        Rectangle {
          anchors.centerIn: parent
          width: 22
          height: 22
          radius: 11
          color: Theme.recording
          visible: !Record.active
          opacity: Record.available ? 1 : 0.4
        }
        Text {
          anchors.centerIn: parent
          visible: Record.active
          text: Glyphs.close
          font.family: Theme.fontPhosphor
          font.pixelSize: 23
          color: Theme.recording
          textFormat: Text.PlainText
        }
        MouseArea {
          id: shutterArea
          anchors.fill: parent
          hoverEnabled: true
          enabled: root.actionEnabled
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.activate()
        }
      }

      Text {
        width: root.contentW
        height: 14
        horizontalAlignment: Text.AlignHCenter
        text: root.actionText
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: !root.actionEnabled ? Settings.muted
          : Record.active ? Theme.recording : Settings.foreground
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }
      Text {
        width: root.contentW
        height: 13
        horizontalAlignment: Text.AlignHCenter
        text: !Record.probed ? Lang.tr("rec.checking")
          : !Record.available ? Record.installHint
          : Record.error !== "" ? Record.error
          : root.selecting
            ? (Record.isWindow ? Lang.tr("rec.pickWindow") : Lang.tr("rec.dragRect"))
          : Lang.tr("rec.allScreen")
        font.pixelSize: 9
        color: (!Record.available || Record.error !== "")
          ? Theme.danger : (root.selecting ? Settings.foreground : Settings.muted)
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }
    }
  }

  Item {
    id: footer
    anchors.left: parent.left
    anchors.leftMargin: root.pad
    anchors.right: parent.right
    anchors.rightMargin: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 13
    height: root.footerH

    Rectangle {
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      height: 1
      color: Qt.alpha(Settings.foreground, 0.12)
    }

    Item {
      id: footerRow
      anchors.left: parent.left
      anchors.right: parent.right
      y: 4
      height: root.controlH

      Item {
        id: fpsGroup
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: fpsLabel.implicitWidth + 6 + fpsButtons.width
        height: root.controlH
        Text {
          id: fpsLabel
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: "fps"
          font.pixelSize: 9
          color: Settings.muted
          textFormat: Text.PlainText
        }
        Item {
          id: fpsButtons
          x: fpsLabel.implicitWidth + 6
          width: root.fpsValues.length * 28 + Math.max(0, root.fpsValues.length - 1) * 4
          height: root.controlH
          Repeater {
            model: root.fpsValues
            delegate: Item {
              id: fpsButton
              required property var modelData
              required property int index
              readonly property bool selected: Record.fps === modelData
              x: index * 32
              width: 28
              height: root.controlH
              Rectangle {
                anchors.fill: parent
                radius: 7
                color: fpsButton.selected ? Qt.alpha(Settings.accent, 0.18)
                  : fpsArea.containsMouse ? Qt.alpha(Settings.foreground, 0.08)
                                          : Qt.alpha(Settings.foreground, 0.04)
                border.width: fpsButton.selected ? 1 : 0
                border.color: Qt.alpha(Settings.accent, 0.75)
              }
              Text {
                anchors.centerIn: parent
                text: String(fpsButton.modelData)
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: fpsButton.selected ? Settings.accent : Settings.muted
                textFormat: Text.PlainText
              }
              MouseArea {
                id: fpsArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: !Record.active
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: Record.setFps(fpsButton.modelData)
              }
            }
          }
        }
      }

      Item {
        id: audioGroup
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: systemButton.width + micButton.width + 5
        height: root.controlH

        Item {
          id: systemButton
          anchors.left: parent.left
          width: systemRow.implicitWidth + 16
          height: root.controlH
          opacity: Record.active ? 0.45 : 1
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: systemArea.containsMouse ? Qt.alpha(Settings.foreground, 0.1)
              : Record.audio ? Qt.alpha(Settings.accent, 0.13)
                             : Qt.alpha(Settings.foreground, 0.04)
            border.width: Record.audio ? 1 : 0
            border.color: Qt.alpha(Settings.accent, 0.65)
          }
          Row {
            id: systemRow
            anchors.centerIn: parent
            spacing: 5
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: Record.audio ? Glyphs.speakerHigh : Glyphs.speakerOff
              font.family: Theme.fontPhosphor
              font.pixelSize: 13
              color: Record.audio ? Settings.accent : Settings.muted
              textFormat: Text.PlainText
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: Lang.tr("rec.sound.system")
              font.pixelSize: 9
              font.weight: Font.DemiBold
              color: Record.audio ? Settings.accent : Settings.muted
              textFormat: Text.PlainText
            }
          }
          MouseArea {
            id: systemArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: !Record.active
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: Record.toggleAudio()
          }
        }

        Item {
          id: micButton
          anchors.right: parent.right
          width: micRow.implicitWidth + 16
          height: root.controlH
          Rectangle {
            anchors.fill: parent
            radius: 8
            color: micArea.containsMouse ? Qt.alpha(Settings.foreground, 0.1)
              : Record.mic ? Qt.alpha(Settings.accent, 0.13)
                           : Qt.alpha(Settings.foreground, 0.04)
            border.width: Record.mic ? 1 : 0
            border.color: Qt.alpha(Settings.accent, 0.65)
          }
          Row {
            id: micRow
            anchors.centerIn: parent
            spacing: 5
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: Record.mic ? Glyphs.mic : Glyphs.micOff
              font.family: Theme.fontPhosphor
              font.pixelSize: 13
              color: Record.mic ? Settings.accent : Settings.muted
              textFormat: Text.PlainText
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: Lang.tr("rec.sound.mic")
              font.pixelSize: 9
              font.weight: Font.DemiBold
              color: Record.mic ? Settings.accent : Settings.muted
              textFormat: Text.PlainText
            }
          }
          MouseArea {
            id: micArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Record.toggleMic()
          }
        }
      }
    }
  }

  Keys.onEscapePressed: (e) => {
    if (root.opened) { e.accepted = true; Record.closeMenu() }
  }
  Keys.onReturnPressed: (e) => {
    if (root.opened) { e.accepted = true; root.activate() }
  }
  Keys.onSpacePressed: (e) => {
    if (root.opened) { e.accepted = true; root.activate() }
  }
  Keys.onLeftPressed: (e) => {
    if (root.opened) { e.accepted = true; root.stepFps(-1) }
  }
  Keys.onRightPressed: (e) => {
    if (root.opened) { e.accepted = true; root.stepFps(1) }
  }
  Keys.onPressed: (e) => {
    if (!root.opened) return
    if (e.key === Qt.Key_1) { e.accepted = true; Record.setMode("screen") }
    else if (e.key === Qt.Key_2) { e.accepted = true; Record.setMode("region") }
    else if (e.key === Qt.Key_3) { e.accepted = true; Record.setMode("window") }
  }

  function activate(): void {
    if (Record.active) {
      if (Record.recording) Record.stop()
      return
    }
    if (!Record.available) return
    if (root.selecting) Record.beginSelect()
    else Record.start()
  }

  function stepFps(direction: int): void {
    if (Record.active) return
    var values = Record.fpsList
    var index = values.indexOf(Record.fps)
    if (index < 0) {
      Record.setFps(direction > 0 ? values[0] : values[values.length - 1])
      return
    }
    Record.setFps(values[(index + direction + values.length) % values.length])
  }
}
