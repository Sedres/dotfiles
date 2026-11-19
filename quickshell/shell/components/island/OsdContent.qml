import QtQuick
import QtQuick.Layouts
import qs.services
import qs.components.widgets

    Item {
  id: root
  property var island: null
  property int fadeDuration: Theme.durFade
anchors.fill: parent
anchors.topMargin: 8
anchors.bottomMargin: 8
opacity: island.osd && island.door && !island.notif ? 1 : 0
scale: island.osd && island.door && !island.notif ? 1 : 0.95
visible: island.osd && island.door && !island.notif
Behavior on opacity { NumberAnimation { duration: root.fadeDuration } }
Behavior on scale { NumberAnimation { duration: Theme.durMorph; easing.type: Easing.OutCubic } }

// Bloque [icono + barra + %] centrado: el aire queda igual a ambos lados.
Item {
  id: osdGroup
  anchors.centerIn: parent
  width: Math.min(parent.width, 200)
  // El alto que queda dentro de la píldora, que son 38 con la de serie: el
  // grupo no pone su propia medida, se la deja al aire que hay. La manija
  // sale de ahí, y por eso el ajuste «Alto del aviso» del panel mueve la
  // barra sin tocar una línea de código.
  height: parent.height
  visible: island.osdIconKind !== "caps"

  RowLayout {
    anchors.fill: parent
    spacing: 8

    OsdIcon {
      Layout.preferredWidth: 20
      Layout.preferredHeight: 20
      Layout.alignment: Qt.AlignVCenter
      kind: island.osdIconKind
      color: island.osdColor
      level: island.osdLevel
      osdOpen: island.osd
      fontFamily: Settings.osdIconFont
      iconSet: Settings.osdIconSet
      snap: island.snapContent
      visible: island.osdIconKind !== "caps"
    }

    // La MISMA barra que los sliders de brillo, volumen y luz nocturna, y
    // sin altura propia: se estira a la que queda en la píldora. Con la
    // píldora de 54 son 38 de manija, y asoma 11 por encima y por debajo
    // de la pista. Si el aviso se pone más alto, la manija crece con él
    // hasta los 44 de la ficha; si se encoge, se acerca a la pista sin
    // llegar a tocarla nunca.
    LevelBar {
      Layout.fillWidth: true
      Layout.fillHeight: true
      Layout.alignment: Qt.AlignVCenter
      value: island.osdLevel
      barColor: island.osdColor
      interactive: false
      snap: island.snapContent
      visible: island.osdIconKind !== "caps"
    }

    Text {
      Layout.preferredWidth: 40
      Layout.alignment: Qt.AlignVCenter
      horizontalAlignment: Text.AlignRight
      text: island.osdLevel + "%"
      color: Settings.foreground
      font.pixelSize: 12
      font.weight: Font.DemiBold
      visible: island.osdIconKind !== "caps"
    }

    Text {
      Layout.preferredWidth: 40
      Layout.alignment: Qt.AlignVCenter
      horizontalAlignment: Text.AlignRight
      text: CapsLock.capsLock ? "ON" : "OFF"
      color: CapsLock.capsLock ? Settings.accent : Theme.muted
      font.pixelSize: 11
      font.weight: Font.DemiBold
      visible: false
    }
  }
}

// OSD independiente para Caps Lock: icono grande centrado + texto.
Item {
  id: capsOsdGroup
  anchors.centerIn: parent
  width: Math.min(parent.width, 120)
  height: parent.height
  visible: island.osdIconKind === "caps"

  Column {
    anchors.centerIn: parent
    spacing: 2

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: String.fromCodePoint(0xF023)
      color: CapsLock.capsLock ? Settings.accent : Theme.muted
      font.family: Theme.fontSymbols
      font.pixelSize: 24
      textFormat: Text.PlainText
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: CapsLock.capsLock ? "ON" : "OFF"
      color: CapsLock.capsLock ? Settings.accent : Theme.muted
      font.pixelSize: 11
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }
  }
}
    }
