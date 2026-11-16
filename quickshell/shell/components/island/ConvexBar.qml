import QtQuick
import QtQuick.Shapes
import qs.components.widgets
import qs.services

// Barra CONVEXA: una cápsula a todo el ancho con dos "alas" que se curvan
// hacia los bordes, abrazando el contorno de la pantalla (estilo minflair).
// Reutiliza exactamente las piezas de ExtendedBar; solo cambia el fondo.
Item {
  id: root

  property bool shown: true
  property string outputName: ""

  readonly property bool hovered: root.shown && barHover.hovered
  HoverHandler { id: barHover }

  // Fondo convexo: barra recta en el centro + alas que caen en los extremos.
  // El protocolo de niri solo entiende rectángulos para el blur, así que el
  // blur se pide como una unión de rectángulos (ver glassBlur en IslandWindow).
  Shape {
    id: bg
    anchors.fill: parent
    layer.enabled: true
    layer.samples: 4

    ShapePath {
      strokeWidth: 1
      strokeColor: Settings.glassActive ? Settings.glassEdge : Theme.silhouette(Settings.foreground)
      fillColor: Settings.surface
      // Ala izquierda (curva hacia abajo) + tramo recto + ala derecha.
      startX: 0
      startY: 0
      // Top recto
      PathLine { x: parent.width; y: 0 }
      // Bajada derecha con curva
      PathQuad { x: parent.width; y: parent.height; controlX: parent.width; controlY: parent.height }
      // Tramo inferior recto
      PathLine { x: 0; y: parent.height }
      // Subida izquierda con curva
      PathQuad { x: 0; y: 0; controlX: 0; controlY: parent.height }
    }

    GlassOverlay {
      anchors.fill: parent
      cornerRadius: Math.min(Settings.islandRadius, height / 2)
    }

    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic }
    }
  }

  MouseArea {
    anchors.fill: parent
    enabled: BarLayout.popoverOpen
    acceptedButtons: Qt.LeftButton
    onClicked: Surfaces.closeActive()
  }

  WorkspaceOverview {
    id: ws
    x: BarMetrics.inset
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, Math.min(root.width - BarMetrics.inset * 2, ws.cellsWidth))
    height: Math.min(root.height, 24)
    outputName: root.outputName
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic } }
  }

  BarMedia {
    id: media
    anchors.right: tray.left
    anchors.rightMargin: 8
    anchors.verticalCenter: parent.verticalCenter
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic } }
  }

  BarStatus {
    id: tray
    anchors.right: parent.right
    anchors.rightMargin: BarMetrics.inset
    anchors.verticalCenter: parent.verticalCenter
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic } }
  }

  BarClock {
    id: clock
    anchors.centerIn: parent
    width: Math.max(0, Math.min(240,
      root.width - BarMetrics.inset * 4 - ws.width - media.width - tray.width - 48))
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01 && width > 40
    Behavior on opacity { NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic } }
  }

  Rectangle {
    id: notifBadge
    visible: Notifications.unreadCount > 0 && clock.visible
    anchors.top: clock.top
    anchors.right: clock.right
    anchors.topMargin: -4
    anchors.rightMargin: -2
    height: 16
    width: badgeRow.implicitWidth + 10
    radius: 8
    color: Settings.accent
    border.color: Settings.background
    border.width: 1.5
    opacity: root.shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Settings.gamingMode ? 0 : 160; easing.type: Easing.OutCubic } }

    Row {
      id: badgeRow
      anchors.centerIn: parent
      spacing: 3
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Glyphs.mdBell
        font.family: Theme.fontSymbols
        font.pixelSize: 9
        color: Settings.background
        textFormat: Text.PlainText
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Notifications.unreadCount > 99 ? "99+" : Notifications.unreadCount
        color: Settings.background
        font.pixelSize: 9
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
      }
    }
  }
}
