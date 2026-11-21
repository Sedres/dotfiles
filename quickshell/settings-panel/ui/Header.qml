import QtQuick
import qs.services

// Cabecera de la página: de dónde viene la sección, su título, su descripción,
// cuántos ajustes hay y los chips de filtro y de modo avanzado.
Item {
  id: root

  property string sectionId: ""
  property bool advanced: false
  property bool onlyModified: false
  property bool changesOpen: false
  signal toggleAdvanced()
  signal toggleModified()
  signal toggleChanges()
  signal close()

  readonly property var sec: ConfigPanel.sectionById(root.sectionId)
  readonly property bool bindsSection: !!sec && sec.world === "binds"

  implicitHeight: Theme.pageMargin + col.implicitHeight + 24

  Column {
    id: col
    anchors.left: parent.left
    anchors.right: chips.left
    anchors.leftMargin: Theme.pageMargin
    anchors.rightMargin: 16
    anchors.top: parent.top
    anchors.topMargin: Theme.pageMargin
    spacing: 6

    Text {
      width: parent.width
      visible: text !== ""
      elide: Text.ElideRight
      textFormat: Text.PlainText
      color: Theme.accent
      font.pixelSize: Theme.tLabelM
      font.weight: Font.DemiBold
      font.capitalization: Font.AllUppercase
      text: {
        if (!root.sec) return ""
        if (root.sec.world === "binds") return Lang.tr("head.world.binds")
        if (root.sec.world === "shell") return Lang.tr("head.world.shell")
        var f = ConfigPanel.fileOf(root.sectionId)
        return f ? Lang.trf("head.world.niriFile", { f: f }) : Lang.tr("head.world.niri")
      }
    }

    Text {
      width: parent.width
      text: root.sec ? String(root.sec.title) : Lang.tr("head.fallback")
      textFormat: Text.PlainText
      color: Theme.foreground
      font.pixelSize: Theme.tTitleL
      font.weight: Font.DemiBold
      elide: Text.ElideRight
    }

    Text {
      width: parent.width
      visible: text !== ""
      text: root.sec && root.sec.desc ? String(root.sec.desc) : ""
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      color: Qt.alpha(Theme.muted, 0.9)
      font.pixelSize: Theme.tBodyM
    }

    Text {
      width: parent.width
      visible: root.sec !== null
      textFormat: Text.PlainText
      color: Qt.alpha(Theme.muted, 0.7)
      font.pixelSize: Theme.tLabelM
      text: {
        if (!root.sec) return ""
        if (root.bindsSection) {
          var n = BindsConfig.binds.length
          return n + " " + (n === 1 ? Lang.tr("head.bind1") : Lang.tr("head.bindN"))
        }
        var total = ConfigPanel.defsOf(root.sectionId).length
        var shown = ConfigPanel.visibleDefs(root.sectionId).length
        var mod = ConfigPanel.modifiedIn(root.sectionId)
        var s = shown === total
          ? shown + " " + (shown === 1 ? Lang.tr("head.set1") : Lang.tr("head.setN"))
          : shown + " " + Lang.tr("head.of") + " " + total
        return mod > 0 ? s + " · " + mod + " " + (mod === 1 ? Lang.tr("head.mod1") : Lang.tr("head.modN")) : s
      }
    }
  }

  Row {
    id: chips
    anchors.right: parent.right
    anchors.rightMargin: Theme.pageMargin
    anchors.top: parent.top
    anchors.topMargin: Theme.pageMargin + 4
    spacing: 8

    Btn {
      visible: true
      variant: root.advanced ? "tonal" : "text"
      tint: root.advanced ? Theme.accent : Qt.alpha(Theme.foreground, 0.85)
      text: Lang.tr("chip.advanced")
      onClicked: root.toggleAdvanced()
    }

    Btn {
      visible: !root.bindsSection
      variant: root.changesOpen ? "tonal" : "text"
      tint: root.changesOpen ? Theme.accent : Qt.alpha(Theme.foreground, 0.85)
      text: ConfigPanel.modifiedTotal() > 0
        ? Lang.trf("chip.modifiedN", { n: ConfigPanel.modifiedTotal() }) : Lang.tr("chip.modified")
      onClicked: root.toggleChanges()
    }

    Btn {
      width: 40
      text: ""
      tint: Qt.alpha(Theme.foreground, 0.85)
      onClicked: root.close()
      Icon {
        anchors.centerIn: parent
        kind: "x"
        size: 15
        color: Qt.alpha(Theme.foreground, 0.85)
      }
    }
  }
}
