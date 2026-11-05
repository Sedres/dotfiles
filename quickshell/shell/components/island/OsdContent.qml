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
      visible: !KeyboardLocks.osdActive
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
      visible: !KeyboardLocks.osdActive
    }

    Text {
      Layout.preferredWidth: 40
      Layout.alignment: Qt.AlignVCenter
      horizontalAlignment: Text.AlignRight
      text: island.osdLevel + "%"
      color: Settings.foreground
      font.pixelSize: 12
      font.weight: Font.DemiBold
      visible: !KeyboardLocks.osdActive
    }

    // OSD de bloqueos de teclado: icono + etiqueta + estado.
    RowLayout {
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      spacing: 10
      visible: KeyboardLocks.osdActive

      Rectangle {
        width: 32
        height: 32
        radius: 8
        color: KeyboardLocks.osdOn ? Qt.alpha(Settings.accent, 0.25) : Qt.alpha(Settings.foreground, 0.08)

        Text {
          anchors.centerIn: parent
          text: KeyboardLocks.osdKind === "caps" ? "\uf023" : "\uf11c"
          color: KeyboardLocks.osdOn ? Settings.accent : Settings.muted
          font.family: Theme.fontSymbols
          font.pixelSize: 16
        }
      }

      ColumnLayout {
        spacing: 0
        Layout.fillWidth: true

        Text {
          text: KeyboardLocks.osdKind === "caps" ? "Caps Lock" : "Num Lock"
          color: Settings.foreground
          font.pixelSize: 12
          font.weight: Font.DemiBold
        }
        Text {
          text: KeyboardLocks.osdOn ? "Activado" : "Desactivado"
          color: KeyboardLocks.osdOn ? Settings.accent : Settings.muted
          font.pixelSize: 11
        }
      }
    }
  }
}
    }
