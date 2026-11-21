import QtQuick
import qs.services

// Barra lateral: plegar, buscar, los apartados (con sus secciones cuando están
// abiertos) y el pie con el estado de guardado y «Deshacer».
//
// Plegada queda solo el icono de cada apartado. Un clic en él pide el
// desplegable con sus secciones (`flyoutRequested`), que lo pinta la ventana.
Rectangle {
  id: root

  property bool collapsed: false
  property string currentSection: ""

  signal sectionPicked(string id)
  signal flyoutRequested(string groupId)
  signal toggleCollapsed()
  signal closeRequested()

  readonly property int expandedWidth: 300
  readonly property int railWidth: 76

  width: collapsed ? railWidth : expandedWidth
  color: Theme.surface(Theme.sLow)
  clip: true
  Behavior on width { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }

  // ── Plegar + buscar ───────────────────────────────────────────────────────
  Rectangle {
    id: foldBtn
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.topMargin: Theme.pageMargin + 8
    anchors.leftMargin: 18
    width: 40
    height: 40
    radius: height / 2
    color: foldArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent"

    Icon {
      anchors.centerIn: parent
      kind: "caret-right"
      size: 16
      rotation: root.collapsed ? 0 : 180
      color: foldArea.containsMouse ? Theme.foreground : Qt.alpha(Theme.muted, 0.95)
      Behavior on rotation { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }
    }

    MouseArea {
      id: foldArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggleCollapsed()
    }
  }

  Rectangle {
    id: searchBox
    visible: !root.collapsed
    anchors.top: parent.top
    anchors.left: foldBtn.right
    anchors.right: parent.right
    anchors.leftMargin: 8
    anchors.rightMargin: 16
    anchors.topMargin: Theme.pageMargin
    height: 56
    radius: height / 2
    color: Theme.surface(Theme.sHigh)
    border.color: input.activeFocus ? Theme.accent : Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: input.activeFocus ? 2 : Theme.hairline

    Icon {
      anchors.left: parent.left
      anchors.leftMargin: 18
      anchors.verticalCenter: parent.verticalCenter
      kind: "magnifying-glass"
      size: 20
      color: input.activeFocus ? Theme.accent : Qt.alpha(Theme.muted, 0.95)
    }

    TextInput {
      id: input
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: 48
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      color: Theme.foreground
      selectionColor: Qt.alpha(Theme.accent, 0.4)
      selectedTextColor: Theme.foreground
      font.pixelSize: Theme.tBodyL
      clip: true
      text: ConfigPanel.query
      onTextChanged: ConfigPanel.query = text
      Keys.onEscapePressed: {
        if (text !== "") text = ""
        else root.closeRequested()
      }
    }

    Text {
      anchors.left: input.left
      anchors.verticalCenter: parent.verticalCenter
      visible: input.text === "" && !input.activeFocus
      text: Lang.tr("search.placeholder")
      textFormat: Text.PlainText
      color: Qt.alpha(Theme.muted, 0.9)
      font.pixelSize: Theme.tBodyL
    }
  }

  // Altura de la fila de un apartado dentro de la barra: ahí sale su desplegable.
  function groupY(groupId: string): real {
    for (var i = 0; i < groupRep.count; i++) {
      var it = groupRep.itemAt(i)
      if (it && it.groupId === groupId) return it.mapToItem(root, 0, 0).y
    }
    return 0
  }

  // ── Apartados ─────────────────────────────────────────────────────────────
  Flickable {
    id: nav
    anchors.top: foldBtn.bottom
    anchors.topMargin: 12
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: footer.top
    anchors.leftMargin: root.collapsed ? 10 : 8
    anchors.rightMargin: root.collapsed ? 10 : 8
    contentWidth: width
    contentHeight: navCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
      id: navCol
      width: nav.width
      spacing: 6

      Repeater {
        id: groupRep
        model: ConfigPanel.groups

        delegate: Item {
          id: group
          required property var modelData
          readonly property string groupId: String(modelData.id)
          readonly property bool expanded: ConfigPanel.openGroup === groupId
          readonly property var secs: ConfigPanel.visibleSections(groupId)
          // Cuántas secciones tiene el apartado en total, sin contar el modo
          // simple: la flecha depende de esto, para que un apartado con
          // avanzadas se vea igual que los demás aunque hoy solo tenga una visible.
          readonly property int totalSecs: modelData.sections.length
          readonly property bool holdsCurrent: secs.some(function(s) { return s.id === root.currentSection })

          width: navCol.width
          height: head.height + (expanded && !root.collapsed ? secCol.implicitHeight + 4 : 0)
          clip: true

          Rectangle {
            id: head
            width: parent.width
            height: root.collapsed ? 52 : 60
            radius: Theme.radiusL
            color: group.expanded && !root.collapsed ? Theme.surface(Theme.sBase)
                 : (headArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
            Behavior on color { ColorAnimation { duration: Theme.motionShort } }

            Rectangle {
              id: iconBox
              width: 40
              height: 40
              radius: Theme.radiusM
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: root.collapsed ? undefined : parent.left
              anchors.horizontalCenter: root.collapsed ? parent.horizontalCenter : undefined
              anchors.leftMargin: 10
              color: group.expanded || group.holdsCurrent ? Theme.accentSoft : Theme.surface(Theme.sBase)

              Icon {
                anchors.centerIn: parent
                kind: String(group.modelData.icon)
                size: 20
                color: group.expanded || group.holdsCurrent ? Theme.accent
                     : (headArea.containsMouse ? Theme.foreground : Qt.alpha(Theme.muted, 0.95))
              }
            }

            Text {
              visible: !root.collapsed
              anchors.left: iconBox.right
              anchors.leftMargin: 14
              anchors.right: caret.left
              anchors.rightMargin: 8
              anchors.verticalCenter: parent.verticalCenter
              text: String(group.modelData.title)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: group.expanded ? Theme.foreground : Qt.alpha(Theme.foreground, 0.92)
              font.pixelSize: Theme.tTitleM
              font.weight: Font.DemiBold
            }

            Icon {
              id: caret
              visible: !root.collapsed && group.totalSecs > 1
              anchors.right: parent.right
              anchors.rightMargin: 16
              anchors.verticalCenter: parent.verticalCenter
              kind: "caret-down"
              size: 14
              rotation: group.expanded ? -90 : 0
              color: Qt.alpha(Theme.muted, 0.9)
              Behavior on rotation { NumberAnimation { duration: Theme.motionMed; easing.type: Easing.OutCubic } }
            }

            MouseArea {
              id: headArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (root.collapsed) {
                  root.flyoutRequested(group.groupId)
                  return
                }
                if (group.totalSecs === 1 && group.secs.length > 0) {
                  ConfigPanel.openGroup = group.groupId
                  root.sectionPicked(group.secs[0].id)
                  return
                }
                ConfigPanel.openGroup = group.expanded ? "" : group.groupId
              }
            }
          }

          Column {
            id: secCol
            visible: group.expanded && !root.collapsed
            anchors.top: head.bottom
            anchors.topMargin: 4
            width: parent.width
            spacing: 2

            Repeater {
              model: group.expanded ? group.secs : []

              delegate: Rectangle {
                id: secRow
                required property var modelData
                readonly property bool active: modelData.id === root.currentSection
                width: secCol.width
                height: 44
                radius: height / 2
                color: active ? Theme.accentSoft
                     : (secArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
                Behavior on color { ColorAnimation { duration: Theme.motionShort } }

                Rectangle {
                  visible: secRow.active
                  anchors.left: parent.left
                  anchors.leftMargin: -6
                  anchors.verticalCenter: parent.verticalCenter
                  width: 4
                  height: 22
                  radius: 2
                  color: Theme.accent
                }

                Icon {
                  id: secIcon
                  anchors.left: parent.left
                  anchors.leftMargin: 26
                  anchors.verticalCenter: parent.verticalCenter
                  kind: String(secRow.modelData.icon)
                  size: 18
                  color: secRow.active ? Theme.accent
                       : (secArea.containsMouse ? Theme.foreground : Qt.alpha(Theme.muted, 0.95))
                }

                Text {
                  anchors.left: secIcon.right
                  anchors.leftMargin: 12
                  anchors.right: parent.right
                  anchors.rightMargin: 14
                  anchors.verticalCenter: parent.verticalCenter
                  text: String(secRow.modelData.title)
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: secRow.active ? Theme.accent : Qt.alpha(Theme.foreground, 0.92)
                  font.pixelSize: Theme.tBodyM
                  font.weight: secRow.active ? Font.DemiBold : Font.Normal
                }

                MouseArea {
                  id: secArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.sectionPicked(String(secRow.modelData.id))
                }
              }
            }
          }
        }
      }
    }
  }

  // ── Pie: estado de guardado y «Deshacer» ──────────────────────────────────
  Item {
    id: footer
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: root.collapsed ? 14 : 20
    anchors.rightMargin: root.collapsed ? 14 : 20
    anchors.bottomMargin: 20
    height: root.collapsed ? 40 : 96

    Row {
      id: stateRow
      visible: !root.collapsed
      anchors.top: parent.top
      spacing: 8
      Icon {
        anchors.verticalCenter: parent.verticalCenter
        kind: "check-circle"
        size: 16
        color: ConfigPanel.modifiedTotal() > 0 ? Theme.accent : Qt.alpha(Theme.muted, 0.75)
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: ConfigPanel.modifiedTotal() === 0 ? Lang.tr("foot.autosave")
            : ConfigPanel.modifiedTotal() === 1 ? Lang.tr("foot.saved1")
            : Lang.trf("foot.savedN", { n: ConfigPanel.modifiedTotal() })
        textFormat: Text.PlainText
        color: ConfigPanel.modifiedTotal() > 0 ? Theme.accent : Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tBodyM
      }
    }

    Btn {
      id: undoBtn
      visible: !root.collapsed
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      variant: "filled"
      enabled: ConfigPanel.modifiedTotal() > 0
      text: ConfigPanel.modifiedTotal() > 0
        ? Lang.trf("foot.undoN", { n: ConfigPanel.modifiedTotal() }) : Lang.tr("foot.undo")
      onClicked: ConfigPanel.restoreAll()
    }

    Rectangle {
      id: undoRail
      visible: root.collapsed
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      width: 40
      height: 40
      radius: 20
      color: ConfigPanel.modifiedTotal() > 0
        ? (railArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
        : Theme.surface(Theme.sBase)
      Icon {
        anchors.centerIn: parent
        kind: "arrow-counter-clockwise"
        size: 16
        color: ConfigPanel.modifiedTotal() > 0 ? Theme.onAccent : Qt.alpha(Theme.muted, 0.45)
      }
      MouseArea {
        id: railArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: ConfigPanel.modifiedTotal() > 0
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: ConfigPanel.restoreAll()
      }
    }
  }
}
