import QtQuick

import qs.services

// Mezclador de aplicaciones de la hoja Sonido. Una fila por ejecutable; Audio
// agrupa sus sink-inputs y aplica volumen/mute al grupo completo.
Item {
  id: root

  property color surface: Qt.alpha(Settings.foreground, 0.08)
  property color surfaceFaint: Qt.alpha(Settings.foreground, 0.09)
  property color divider: Qt.alpha(Settings.foreground, 0.10)
  property bool expanded: true
  signal toggleRequested()

  readonly property int headerH: 36
  readonly property int contentTop: 16 + headerH + 10
  readonly property int contentH: !root.expanded ? 0
    : Audio.appsModel.count > 0 ? Audio.appsModel.count * 88 : 54
  implicitHeight: 16 + headerH + (root.contentH > 0 ? 10 + root.contentH : 0) + 16
  height: implicitHeight
  clip: true
  Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

  Rectangle {
    anchors.fill: parent
    radius: 22
    color: root.surface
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
      width: 30
      height: 30
      radius: 15
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      color: root.surfaceFaint
      Text {
        anchors.centerIn: parent
        text: Glyphs.music
        font.family: Theme.fontPhosphor
        font.pixelSize: 15
        color: Settings.foreground
        textFormat: Text.PlainText
      }
    }

    Text {
      id: title
      anchors.left: parent.left
      anchors.leftMargin: 42
      anchors.verticalCenter: parent.verticalCenter
      text: Lang.tr("snd.apps")
      font.pixelSize: 13
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }
    Text {
      anchors.left: title.right
      anchors.leftMargin: 10
      anchors.right: chevron.left
      anchors.rightMargin: 8
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignRight
      text: Audio.appsModel.count > 0
        ? Lang.trf("snd.appsCount", { n: Audio.appsModel.count }) : ""
      font.pixelSize: 11
      color: Settings.muted
      elide: Text.ElideLeft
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
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggleRequested()
    }
  }

  Item {
    id: emptyState
    x: 16
    y: root.contentTop
    width: parent.width - 32
    height: 54
    visible: root.expanded && Audio.appsModel.count === 0
    Column {
      anchors.centerIn: parent
      spacing: 3
      Text {
        width: emptyState.width
        horizontalAlignment: Text.AlignHCenter
        text: Lang.tr("snd.noApps")
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: Settings.foreground
        textFormat: Text.PlainText
      }
      Text {
        width: emptyState.width
        horizontalAlignment: Text.AlignHCenter
        text: Lang.tr("snd.noAppsHint")
        font.pixelSize: 10
        color: Settings.muted
        elide: Text.ElideRight
        textFormat: Text.PlainText
      }
    }
  }

  Item {
    id: appRows
    x: 16
    y: root.contentTop
    width: parent.width - 32
    height: Audio.appsModel.count * 88
    visible: root.expanded && Audio.appsModel.count > 0

    // Modelo ListModel vivo (ver Audio.applyApps): los roles se inyectan como
    // propiedades required y las filas conservan identidad entre refrescos,
    // así que arrastrar un slider no se interrumpe aunque el mezclador se
    // actualice a mitad de gesto.
    Repeater {
      model: Audio.appsModel
      delegate: Item {
        id: appRow
        required property int index
        required property string name
        required property var ids
        required property int volumePct
        required property bool muted
        required property bool mixedMute
        required property int streamCount
        x: 0
        y: index * 88
        width: appRows.width
        height: 88

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: 1
          visible: appRow.index < Audio.appsModel.count - 1
          color: root.divider
        }

        Text {
          id: appName
          anchors.left: parent.left
          anchors.leftMargin: 10
          anchors.right: parent.right
          anchors.rightMargin: 10
          anchors.top: parent.top
          anchors.topMargin: 5
          text: appRow.name
          font.pixelSize: 12
          font.weight: Font.DemiBold
          color: appRow.muted ? Settings.muted : Settings.foreground
          elide: Text.ElideRight
          textFormat: Text.PlainText
        }
        Text {
          anchors.left: appName.left
          anchors.top: appName.bottom
          anchors.topMargin: 1
          text: appRow.muted ? Lang.tr("snd.appMuted")
            : appRow.mixedMute ? Lang.tr("snd.appMixed")
            : appRow.streamCount > 1
              ? Lang.trf("snd.appStreamsCount", { n: appRow.streamCount })
              : Lang.tr("snd.appPlaying")
          font.pixelSize: 9
          color: Settings.muted
          textFormat: Text.PlainText
        }

        LevelSlider {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: 52
          value: Math.max(0, Math.min(100, appRow.volumePct))
          iconGlyph: appRow.muted ? Glyphs.mdMute
            : appRow.volumePct <= 0 ? Glyphs.mdOff
            : appRow.volumePct <= 33 ? Glyphs.mdLow
            : appRow.volumePct <= 66 ? Glyphs.mdMedium : Glyphs.mdHigh
          iconColor: appRow.muted ? Settings.muted : Settings.foreground
          accent: appRow.muted ? Settings.muted : Settings.accent
          onChanged: (v) => Audio.setAppGroupVolume(appRow.ids, v)
          onIconClicked: Audio.setAppGroupMuted(appRow.ids, !appRow.muted)
        }
      }
    }
  }
}
