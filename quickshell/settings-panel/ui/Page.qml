import QtQuick
import qs.services

// Contenido de una sección: las tarjetas de grupo (en dos columnas si la ventana
// da para ello) y debajo los ajustes sueltos, en una tarjeta propia.
Flickable {
  id: root

  property string sectionId: ""

  readonly property var clusters: ConfigPanel.clustersOf(root.sectionId)
  readonly property var loose: ConfigPanel.looseOf(root.sectionId)
  readonly property bool twoColumns: width > 900 && clusters.length > 1
  readonly property var leftCards: clusters.filter(function(c, i) { return !twoColumns || i % 2 === 0 })
  readonly property var rightCards: clusters.filter(function(c, i) { return twoColumns && i % 2 === 1 })
  readonly property bool binds: sectionId === "shell-binds"
  readonly property bool empty: !binds && clusters.length === 0 && loose.length === 0

  contentWidth: width
  contentHeight: col.implicitHeight + Theme.pageMargin * 2
  clip: true
  boundsBehavior: Flickable.StopAtBounds

  Column {
    id: col
    x: Theme.pageMargin
    y: Theme.pageMargin
    width: root.width - Theme.pageMargin * 2
    spacing: Theme.cardGap

    Row {
      width: parent.width
      spacing: Theme.cardGap
      visible: root.clusters.length > 0

      Column {
        width: root.twoColumns ? (parent.width - Theme.cardGap) / 2 : parent.width
        spacing: Theme.cardGap
        Repeater {
          model: root.leftCards
          delegate: Card {
            width: parent.width
          }
        }
      }

      Column {
        visible: root.twoColumns
        width: (parent.width - Theme.cardGap) / 2
        spacing: Theme.cardGap
        Repeater {
          model: root.rightCards
          delegate: Card {
            width: parent.width
          }
        }
      }
    }

    Rectangle {
      id: loosePanel
      visible: root.loose.length > 0
      width: parent.width
      radius: Theme.radiusXxl
      color: Theme.surface(Theme.sBase)
      border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
      border.width: Theme.hairline
      implicitHeight: looseCol.implicitHeight + 8

      Column {
        id: looseCol
        width: parent.width
        y: 4

        Repeater {
          model: root.loose
          delegate: SettingRow {
            required property int index
            width: looseCol.width
            grouped: true
            last: index === root.loose.length - 1
          }
        }
      }
    }

    BindsPage {
      sectionId: root.sectionId
    }

    Column {
      visible: root.empty
      width: parent.width
      topPadding: 48
      spacing: 8

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: ConfigPanel.searching ? Lang.tr("empty.searchTitle")
            : ConfigPanel.onlyModified ? Lang.tr("empty.modTitle")
            : Lang.tr("empty.sectionTitle")
        textFormat: Text.PlainText
        color: Theme.foreground
        font.pixelSize: Theme.tTitleM
        font.weight: Font.DemiBold
      }

      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        text: ConfigPanel.searching ? Lang.tr("empty.searchHint")
            : ConfigPanel.onlyModified ? Lang.tr("empty.modHint1")
            : Lang.tr("empty.sectionHint")
        textFormat: Text.PlainText
        color: Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tBodyM
      }

      Btn {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: ConfigPanel.searching || ConfigPanel.onlyModified
        variant: "tonal"
        text: ConfigPanel.searching ? Lang.tr("empty.clearSearch") : Lang.tr("empty.clearFilter")
        onClicked: {
          ConfigPanel.query = ""
          ConfigPanel.onlyModified = false
        }
      }
    }
  }
}
