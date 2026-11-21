import QtQuick
import qs.services

// Panel de cambios: lo que has tocado en esta sesión, con su valor anterior y el
// nuevo, para volver atrás uno a uno o todo. Debajo, los perfiles guardados.
Rectangle {
  id: root

  property bool open: false
  signal closeRequested()

  width: 380
  radius: Theme.radiusXxl
  color: "transparent"
  border.color: Theme.outlineColor(Theme.outlineVariant)
  border.width: Theme.hairline
  clip: true

  Rectangle {
    anchors.fill: parent
    radius: parent.radius
    color: Theme.surface(Theme.sHigh)
  }

  MouseArea { anchors.fill: parent }

  onOpenChanged: if (open) Profiles.refresh()

  Column {
    id: head
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: 18
    spacing: 12

    Item {
      width: parent.width
      height: 36
      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: Lang.tr("chg.title")
        textFormat: Text.PlainText
        color: Theme.foreground
        font.pixelSize: Theme.tTitleM
        font.weight: Font.DemiBold
      }
      Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 36
        height: 36
        radius: 18
        color: closeArea.containsMouse ? Theme.surface(Theme.sHighest) : "transparent"
        Icon {
          anchors.centerIn: parent
          kind: "x"
          size: 15
          color: Qt.alpha(Theme.foreground, 0.85)
        }
        MouseArea {
          id: closeArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.closeRequested()
        }
      }
    }

    Row {
      spacing: 8
      Btn {
        variant: "tonal"
        enabled: ConfigPanel.undoCount > 0
        text: Lang.tr("foot.undo")
        onClicked: ConfigPanel.undo()
      }
      Btn {
        variant: "text"
        enabled: ConfigPanel.redoCount > 0
        text: Lang.tr("chg.redo")
        onClicked: ConfigPanel.redo()
      }
      Btn {
        variant: "filled"
        enabled: ConfigPanel.modifiedTotal() > 0
        text: ConfigPanel.modifiedTotal() > 0
          ? Lang.trf("foot.undoN", { n: ConfigPanel.modifiedTotal() }) : Lang.tr("foot.undo")
        onClicked: ConfigPanel.restoreAll()
      }
    }
  }

  Flickable {
    id: list
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: head.bottom
    anchors.topMargin: 12
    anchors.bottom: profilesBox.top
    anchors.leftMargin: 12
    anchors.rightMargin: 12
    contentHeight: changesCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: changesCol
      width: list.width
      spacing: 2

      Text {
        visible: changesRep.count === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        topPadding: 24
        text: Lang.tr("chg.none")
        textFormat: Text.PlainText
        color: Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tBodyM
      }

      Repeater {
        id: changesRep
        model: root.open ? ConfigPanel.modifiedList() : []

        delegate: Rectangle {
          id: chg
          required property var modelData
          width: changesCol.width
          height: 56
          radius: Theme.radiusM
          color: rowArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent"

          Column {
            anchors.left: parent.left
            anchors.right: restoreBtn.left
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
              width: parent.width
              text: String(chg.modelData.label)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: Theme.foreground
              font.pixelSize: Theme.tBodyM
              font.weight: Font.DemiBold
            }
            Text {
              width: parent.width
              text: String(chg.modelData.section) + " · " + String(chg.modelData.from) + " → " + String(chg.modelData.to)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: Qt.alpha(Theme.muted, 0.9)
              font.pixelSize: Theme.tLabelM
            }
          }

          Rectangle {
            id: restoreBtn
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36
            radius: 18
            color: restoreArea.containsMouse ? Theme.accentSoft : "transparent"
            Icon {
              anchors.centerIn: parent
              kind: "arrow-counter-clockwise"
              size: 16
              color: Theme.accent
            }
            MouseArea {
              id: restoreArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: ConfigPanel.restore(String(chg.modelData.id))
            }
          }

          MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            z: -1
          }
        }
      }
    }
  }

  // ── Perfiles guardados ─────────────────────────────────────────────────────
  Rectangle {
    id: profilesBox
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: 12
    height: profCol.implicitHeight + 24
    radius: Theme.radiusL
    color: Theme.surface(Theme.sBase)

    Column {
      id: profCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: 12
      spacing: 8

      Text {
        text: Lang.tr("prof.title")
        textFormat: Text.PlainText
        color: Theme.foreground
        font.pixelSize: Theme.tBodyL
        font.weight: Font.DemiBold
      }

      Row {
        spacing: 8
        TextField {
          id: profName
          width: 220
          placeholder: Lang.tr("prof.name")
          onEdited: (v) => profName.value = v
          onCommitted: (v) => profName.value = v
        }
        Btn {
          variant: "tonal"
          enabled: !Profiles.busy
          text: Lang.tr("prof.save")
          onClicked: {
            var n = profName.value.trim()
            if (n === "") return
            Profiles.save(n)
            profName.value = ""
          }
        }
      }

      Text {
        visible: Profiles.list.length === 0
        text: Lang.tr("prof.none")
        textFormat: Text.PlainText
        color: Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tLabelM
      }

      Repeater {
        model: Profiles.list

        delegate: Item {
          required property var modelData
          width: profCol.width
          height: 36
          Text {
            anchors.left: parent.left
            anchors.right: applyBtn.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: String(modelData)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.foreground
            font.pixelSize: Theme.tBodyM
          }
          Btn {
            id: applyBtn
            anchors.right: removeBtn.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            variant: "text"
            enabled: !Profiles.busy
            text: Lang.tr("prof.apply")
            onClicked: Profiles.apply(String(modelData))
          }
          Btn {
            id: removeBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            variant: "text"
            tint: Theme.danger
            enabled: !Profiles.busy
            text: Lang.tr("prof.remove")
            onClicked: Profiles.remove(String(modelData))
          }
        }
      }
    }
  }
}
