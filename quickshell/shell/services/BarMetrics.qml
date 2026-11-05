pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Geometría de la barra EXTENDIDA, en un solo sitio.
//
// Antes estas medidas vivían repartidas —y duplicadas— entre IslandWindow,
// ExtendedBar y PanelCatcher. Eso funcionaba mientras la barra era un adorno de
// la isla, pero con una barra persistente la silueta clicable y la dibujada
// tienen que ser la MISMA: cualquier cambio de margen, aire o alto que se
// olvidara en uno de los tres dejaba el capturador de clics comiéndose los
// módulos o dejándolos pasar al escritorio. Aquí están las constantes y las
// funciones de anclaje, y todos leen de aquí.
//
// No guarda nada por pantalla: la anchura y la altura se pasan como argumento.
// Un singleton no sabe en qué output está dibujando cada ventana.
Singleton {
  id: root

  // Aire a los lados de la pantalla: la barra no toca los bordes.
  readonly property int sideMargin: 8

  // Distancia al borde superior. Es el mismo margen del island para que el
  // cambio de estilo no mueva la barra de sitio. En notch la cosa se pega al
  // borde superior (y = 0) y el ajuste `islandTopMargin` no se aplica; en isla
  // se usa el ajuste de siempre. Toda la geometría vertical (barra, toasts,
  // popovers, posición de la isla) sale por aquí.
  readonly property int top: Settings.islandShape === "notch" ? 0 : Settings.islandTopMargin

  // Aire horizontal interior: los módulos no tocan el borde redondeado.
  readonly property int inset: 14

  // Hueco entre la barra y lo que cuelga de ella (popover, OSD).
  readonly property int gap: 8

  // Radio de las tarjetas (popovers y modales): el mismo del panel de
  // notificaciones, que ya era el lenguaje de las tarjetas de la shell.
  readonly property int cardRadius: Settings.islandNotifRadius

  // El alto nunca baja del pill en reposo: debajo, la hora y los módulos se
  // saldrían por abajo del fondo.
  readonly property real height: Math.max(
    Settings.extendedBarHeight,
    Settings.surfaceSizes.collapsed.height)

  // Alto útil de un módulo dentro de la barra (deja aire arriba y abajo).
  readonly property real moduleHeight: Math.max(24, root.height - 10)

  // ── «Tray» de módulos de la derecha ────────────────────────────────────────
  // Los mismos números que usa BarStatus. El ancho es FIJO para que el panel de
  // medios pueda anclarse a su izquierda sin esperar a medir la fila.
  readonly property int trayGap: 2
  readonly property int simpleW: 34
  readonly property int batteryW: 78
  readonly property bool showBattery: Battery.present
  readonly property int trayWidth: root.simpleW * 3 + root.trayGap * 2
    + (root.showBattery ? root.batteryW + root.trayGap : 0)

  // ── Anclajes ───────────────────────────────────────────────────────────────
  function barX(width: real): real {
    return root.sideMargin
  }

  function barY(): real {
    return root.top
  }

  function barWidth(screenWidth: real): real {
    return Math.max(0, screenWidth - root.sideMargin * 2)
  }

  // Borde derecho interior: donde termina el aire de la barra. Los popovers de
  // la derecha alinean su borde derecho con esta línea.
  function rightInner(screenWidth: real): real {
    return screenWidth - root.sideMargin - root.inset
  }

  // Y de un desplegable: justo debajo de la barra, con su hueco.
  function popoverY(): real {
    return root.top + root.height + root.gap
  }

  // Alto máximo que puede ocupar algo colgado de la barra sin salirse por
  // abajo de la pantalla.
  function maxDropHeight(screenHeight: real): real {
    return Math.max(0, screenHeight - root.popoverY() - 12)
  }
}
