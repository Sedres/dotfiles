import QtQuick
import qs.services

// Fondo de la barra EXTENDIDA: una sola cápsula a todo el ancho de la pantalla
// (menos un pequeño aire en los lados) sobre la que vive el resto de la barra.
//
// No es una ventana ni un panel aparte: se dibuja DENTRO de IslandWindow, por
// detrás del island, y es este último el que sigue aportando la hora (centrada,
// con su cápsula en modo `flat`) y las burbujas de estado/medios (en los
// extremos). Así el estilo extendido reaprovecha todo el motor de morphs y
// servicios de la isla: al abrir una superficie, la barra se retira y el island
// vuelve a su cápsula normal.
Item {
  id: root

  // Lo controla IslandWindow: se apaga al abrir una superficie que hace morph,
  // el OSD o un banner, para que el island recupere su cápsula y su sitio.
  property bool shown: true

  // Output del que se enseñan los espacios. Cada pantalla tiene los suyos.
  property string outputName: ""

  // Aire horizontal interior: la hilera de espacios no toca el borde redondeado.
  readonly property int inset: 14

  // Ancho del «tray» de módulos del extremo derecho (red, volumen, batería y
  // ajustes). Lo necesita IslandWindow para colocar la burbuja de medios a su
  // izquierda sin pisarlo.
  readonly property real trayWidth: tray.width

  // Ratón encima de la barra. IslandWindow lo suma al hover de las burbujas
  // (modo "Con el ratón") y al auto-ocultado: pasar por cualquier punto de la
  // barra descubre el «tray» del extremo derecho y la mantiene a la vista.
  // `shown` es imprescindible: el Item sigue ocupando su franja aunque el fondo
  // esté apagado, y en estilo isla heredaría el hover de toda la banda.
  readonly property bool hovered: root.shown && barHover.hovered
  HoverHandler {
    id: barHover
  }

  Rectangle {
    id: bg
    anchors.fill: parent
    // Mismo lenguaje que la cápsula del island: el radio del ajuste, acotado a
    // media altura para que una barra baja siga leyéndose como una píldora.
    radius: Math.min(Settings.islandRadius, height / 2)
    color: Settings.background
    // El borde de acento por notificaciones sin leer es el mismo aviso que da
    // la cápsula del island, para que el estilo extendido no lo pierda.
    border.color: Notifications.unreadCount > 0
      ? Settings.accent : Theme.silhouette(Settings.foreground)
    border.width: Notifications.unreadCount > 0 ? 2 : 1
    opacity: root.shown ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : 160
        easing.type: Easing.OutCubic
      }
    }
    Behavior on radius {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
  }

  // Espacios de trabajo a la izquierda. Es la MISMA pieza que usa el aviso
  // transitorio del pill (WorkspaceOverview): círculos con la app enfocada y el
  // anillo-contador. En la barra es persistente, así que el aviso interno del
  // island se desactiva (ver `wsIndicator` en Island.qml).
  WorkspaceOverview {
    id: ws
    x: root.inset
    anchors.verticalCenter: parent.verticalCenter
    width: Math.max(0, Math.min(root.width - root.inset * 2, ws.cellsWidth))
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

  // Módulos del extremo derecho. En la isla el estado es una sola burbuja que
  // se transforma en el panel; en la barra se separa en piezas (ver
  // BarStatus.qml). El panel desplegado NO vive aquí: lo sigue alojando la
  // burbuja de IslandWindow, pero cae DEBAJO de la barra para no taparla.
  BarStatus {
    id: tray
    anchors.right: parent.right
    anchors.rightMargin: root.inset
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
}
