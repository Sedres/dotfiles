import QtQuick
import qs.services

// Fondo y piezas de la barra EXTENDIDA: una sola cápsula a todo el ancho de la
// pantalla (menos un pequeño aire en los lados).
//
// La barra es PERSISTENTE: ya no se retira al abrir una superficie. Lo que
// cuelga de ella (popovers, modales, toasts) vive en ExtendedSurfaces, encima y
// debajo, pero la barra sigue en su sitio y sigue siendo clicable. Solo se va
// con la auto-ocultación, la pantalla completa o el modo captura.
//
// Reparto horizontal:
//   espacios (izquierda) · reloj + fecha (centro) · medios + tray (derecha)
//
// Las medidas vienen de BarMetrics: la misma fuente que usan IslandWindow,
// ExtendedSurfaces y PanelCatcher para dibujar y para recortar la entrada de
// clics. Si alguna se calculara aquí a mano, la silueta clicable y la dibujada
// acabarían separándose.
Item {
  id: root

  // Lo controla IslandWindow: se apaga en el modo captura para que el overlay
  // se quede solo. Abrir una superficie NO lo apaga.
  property bool shown: true

  // Output del que se enseñan los espacios. Cada pantalla tiene los suyos.
  property string outputName: ""

  // Ratón encima de la barra. IslandWindow lo suma al hover de las burbujas
  // (modo "Con el ratón") y al auto-ocultado.
  readonly property bool hovered: root.shown && barHover.hovered
  HoverHandler {
    id: barHover
  }

  Rectangle {
    id: bg
    anchors.fill: parent
    // Mismo lenguaje que la cápsula del island: el radio del ajuste, acotado a
    // media altura para que una barra baja siga leyéndose como una píldora. En
    // notch las esquinas de arriba se pegan al borde (radio 0) y solo las de
    // abajo se redondean, igual que la cápsula del island con forma de copa.
    readonly property int barRadius: Math.min(Settings.islandRadius, height / 2)
    topLeftRadius: Settings.islandShape === "notch" ? 0 : barRadius
    topRightRadius: Settings.islandShape === "notch" ? 0 : barRadius
    bottomLeftRadius: barRadius
    bottomRightRadius: barRadius
    color: Settings.background
    // El borde se queda neutro: el aviso de notificaciones sin leer ya no
    // recorre toda la barra (demasiado aparatoso en una barra persistente) y
    // se reduce a un punto de acento anclado al reloj, que es quien abre
    // «Hoy» y donde se limpia el contador.
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
    Behavior on topLeftRadius {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
    Behavior on topRightRadius {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
    Behavior on bottomLeftRadius {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
    Behavior on bottomRightRadius {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
  }

  // Clic en el FONDO de la barra (no en un módulo): cierra el popover abierto.
  // Va por detrás de todo lo demás; los módulos y el reloj lo tapan y consumen
  // sus propios clics. En un modal no llega aquí: el atenuado cubre la barra y
  // su clic lo cierra antes.
  MouseArea {
    anchors.fill: parent
    enabled: BarLayout.popoverOpen
    acceptedButtons: Qt.LeftButton
    onClicked: Surfaces.closeActive()
  }

  // Espacios de trabajo a la izquierda. Es la MISMA pieza que usa el aviso
  // transitorio del pill (WorkspaceOverview): círculos con la app enfocada y el
  // anillo-contador. En la barra es persistente, así que el aviso interno del
  // island se desactiva (ver `wsIndicator` en Island.qml).
  WorkspaceOverview {
    id: ws
    x: BarMetrics.inset
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, Math.min(root.width - BarMetrics.inset * 2, ws.cellsWidth))
    height: Math.min(root.height, 24)
    outputName: root.outputName
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
  }

  // Módulos del extremo derecho: medios y tray. Se declaran antes del reloj
  // porque el ancho de este último depende de lo que ocupan.
  BarMedia {
    id: media
    anchors.right: tray.left
    anchors.rightMargin: 8
    anchors.verticalCenter: parent.verticalCenter
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
  }

  BarStatus {
    id: tray
    anchors.right: parent.right
    anchors.rightMargin: BarMetrics.inset
    anchors.verticalCenter: parent.verticalCenter
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
  }

  // Reloj + fecha, siempre centrado. El ancho se recorta con lo que dejan los
  // espacios y el bloque de la derecha: en pantallas estrechas se cae la fecha
  // (BarClock.showDate) antes que dejar que se pisen.
  BarClock {
    id: clock
    anchors.centerIn: parent
    width: Math.max(0, Math.min(240,
      root.width - BarMetrics.inset * 4 - ws.width - media.width - tray.width - 48))
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01 && width > 40
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
  }

  // Aviso de notificaciones sin leer: una pequeña insignia anclada al reloj
  // (que abre «Hoy» y limpia el contador), con icono y recuento, en lugar de
  // teñir todo el borde de la barra. Se oculta con el resto de la barra.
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
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }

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
