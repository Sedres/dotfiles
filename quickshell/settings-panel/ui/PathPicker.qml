import QtQuick
import qs.services

// Ruta de una carpeta o archivo: se muestra y se elige con el selector del sistema.
Item {
  id: root

  property string value: ""
  property string picker: "dir"
  property string title: ""
  property string defId: ""
  implicitWidth: 360
  implicitHeight: 40
  width: implicitWidth
  height: implicitHeight

  Rectangle {
    anchors.left: parent.left
    anchors.right: btn.left
    anchors.rightMargin: 8
    height: 40
    radius: height / 2
    color: Theme.surface(Theme.sBase)
    border.color: Qt.alpha(Theme.foreground, Theme.outlineVariant)
    border.width: Theme.hairline

    Text {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      text: root.value !== "" ? root.value : Lang.tr("row.noPath")
      textFormat: Text.PlainText
      elide: Text.ElideMiddle
      color: root.value !== "" ? Theme.foreground : Qt.alpha(Theme.muted, 0.8)
      font.pixelSize: Theme.tBodyM
    }
  }

  Btn {
    id: btn
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    variant: "tonal"
    enabled: !Picker.busy
    text: Picker.busy ? Lang.tr("wp.looking") : Lang.tr("row.choose")
    onClicked: {
      if (root.picker === "dir") Picker.pickDir(root.defId, root.title, root.value)
      else Picker.pickFile(root.defId, root.title, root.value)
    }
  }
}
