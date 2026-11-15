import QtQuick
import Quickshell
import Quickshell.Wayland._WlrLayerShell

import qs.services

// Capturador de clics «fuera de la shell». Ventana transparente a pantalla
// completa que solo existe mientras hay una superficie abierta.
//
//   - La región de entrada (mask) es la pantalla MENOS la silueta de lo
//     abierto: los botones del panel, la tarjeta del popover o el modal siguen
//     recibiendo clics.
//   - Cualquier clic en el resto lo recibe este capturador y cierra lo que esté
//     puesto («clic fuera»). El clic no se propaga a las ventanas de debajo
//     (capa Overlay).
//
// En el estilo ISLA se conserva la lista de siempre (panel, medios, hoy,
// temporizador, grabador, portapapeles y calculadora): energía, fondos y
// lanzador tienen su propio capturador/fondo.
//
// En el estilo EXTENDIDO todas las superficies menos la captura pasan por aquí,
// porque son popovers o modales de la barra:
//   - popover: se excluyen la tarjeta, la BARRA (sus módulos siguen vivos) y los
//     toasts;
//   - modal:   solo se excluyen la tarjeta y los toasts. La barra queda debajo
//     del atenuado y un clic sobre ella cae aquí y cierra, como el resto del
//     fondo.
//
// La geometría sale de BarLayout/BarMetrics, la misma fuente que usa
// ExtendedSurfaces para pintar: si se calculara otra vez aquí, la silueta
// dibujada y la clicable acabarían separándose.
//
// La ventana solo existe en la salida ACTIVA en extendido (las demás pantallas
// tienen barra, pero no capa flotante).
Scope {
  id: root

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: window
      required property var modelData
      screen: modelData

      readonly property bool extended: Settings.extendedBar
      readonly property bool onActiveOutput: !window.extended
        || BarLayout.activeOutput === modelData.name

      visible: Surfaces.caught && window.onActiveOutput
      color: "transparent"

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      // No reserva espacio ni estorba al exclusiveZone del island.
      exclusionMode: ExclusionMode.Ignore
      exclusiveZone: 0

      // Encima del escritorio (el island, en la capa Top, queda debajo; su
      // zona sigue clickeable gracias al mask).
      WlrLayershell.layer: WlrLayer.Overlay

      // ── Geometría extendida ────────────────────────────────────────────────
      // Un popover no tapa la barra; un modal sí (el atenuado la cubre). Los
      // toasts se pueden pulsar aunque haya una superficie abierta.
      readonly property bool popoverOpen: window.extended && BarLayout.popoverOpen
      readonly property bool toastLive: window.extended && BarLayout.toastKind !== ""
      readonly property var surfaceGeo: window.extended && BarLayout.surfaceOpen
        ? BarLayout.geometry(BarLayout.active, window.width, window.height)
        : ({ x: 0, y: 0, width: 0, height: 0 })
      readonly property var barGeo: {
        if (!window.popoverOpen)
          return { x: 0, y: 0, width: 0, height: 0 }
        return {
          x: BarMetrics.barX(window.width),
          y: BarMetrics.barY(),
          width: BarMetrics.barWidth(window.width),
          height: BarMetrics.height
        }
      }
      readonly property var toastGeo: window.toastLive
        ? BarLayout.toastGeometry(BarLayout.toastKind, window.width, window.height)
        : ({ x: 0, y: 0, width: 0, height: 0 })

      // Región de entrada: toda la pantalla menos lo abierto. `Subtract` en
      // cada recorte evita que dos zonas solapadas se vuelvan a sumar (lo que
      // haría Xor). El rectángulo base es la ventana entera.
      mask: Region {
        width: window.width
        height: window.height
        Region {
          item: surfaceArea
          intersection: Intersection.Subtract
        }
        Region {
          item: barArea
          intersection: Intersection.Subtract
        }
        Region {
          item: toastArea
          intersection: Intersection.Subtract
        }
      }

      // Clic en cualquier sitio fuera de lo abierto → se cierra.
      MouseArea {
        anchors.fill: parent
        onClicked: {
          // En extendido solo se cierra la superficie: los toasts no son
          // superficies y no deben arrastrarse. En la isla, `closeAll()` es lo
          // mismo que cerrar la única que hay.
          if (window.extended) Surfaces.closeActive()
          else Surfaces.closeAll()
        }
      }

      // ── Silueta de la superficie abierta ──────────────────────────────────
      // Ítem FIJO: la Region siempre apunta a `surfaceArea`; lo que cambia es
      // su geometría. Alternar la referencia dejaba la máscara vacía hasta el
      // siguiente cambio de geometría (ver el comentario de `mask` en
      // IslandWindow.qml).
      Rectangle {
        id: surfaceArea
        color: "transparent"

        // ── Isla: la misma geometría de siempre ─────────────────────────────
        readonly property real islandW: Settings.shellStyle === "compact"
          ? Settings.compactPillWidth : Settings.islandCollapsedWidth
        readonly property int islandX: Math.round(
          (parent.width - islandW)
          * (Settings.islandPositionX / 100))
        readonly property int todayX: Math.round(
          (parent.width - Today.todayWidth)
          * (Settings.islandPositionX / 100))
        readonly property int timerX: Math.round(
          (parent.width - Settings.islandTimerWidth)
          * (Settings.islandPositionX / 100))
        readonly property int clipboardX: Math.round(
          (parent.width - Settings.islandClipboardWidth)
          * (Settings.islandPositionX / 100))
        readonly property int calcX: Math.round(
          (parent.width - Settings.islandCalcWidth)
          * (Settings.islandPositionX / 100))
        readonly property int recordX: Math.round(
          (parent.width - Settings.islandRecordWidth)
          * (Settings.islandPositionX / 100))
        // En compacta el panel sale centrado sobre el pill (ver IslandWindow).
        readonly property int bubblePanelX: Settings.shellStyle === "compact"
          ? Math.max(8, Math.min(parent.width - Panel.panelWidth - 8,
              Math.round(islandX + (islandW - Panel.panelWidth) / 2)))
          : Math.min(
          islandX + Settings.islandCollapsedWidth + 8,
          Math.max(BarMetrics.top,
                   parent.width - Panel.panelWidth - 8))
        readonly property int mediaPanelX: Settings.shellStyle === "compact"
          ? Math.max(8, Math.min(parent.width - Media.panelWidth - 8,
              Math.round(islandX + (islandW - Media.panelWidth) / 2)))
          : Math.max(BarMetrics.top, islandX - Media.panelWidth - 8)

        readonly property bool timerOpen: Chrono.configOpen || Chrono.expanded
        readonly property bool recOpen: !timerOpen
          && (Record.menuOpen || Record.expanded)
        readonly property bool clipOpen: !timerOpen && !recOpen
          && Clipboard.menuActive
        readonly property bool calcOpen: !timerOpen && !recOpen && !clipOpen
          && Calculator.menuActive
        readonly property bool systemOpen: !timerOpen && !recOpen && !clipOpen
          && !calcOpen && !Media.expanded && !Today.active && SystemUsage.menuActive
        readonly property int systemX: Math.round(
          (parent.width - 440) * (Settings.islandPositionX / 100))

        readonly property real islandXPos: Today.active ? todayX
          : (timerOpen ? timerX
            : (recOpen ? recordX
              : (clipOpen ? clipboardX
                : (calcOpen ? calcX
                  : (systemOpen ? systemX
                    : (Media.expanded ? mediaPanelX : bubblePanelX))))))
        readonly property real islandYPos: BarMetrics.top
        readonly property real islandWidth: Today.active ? Today.todayWidth
          : (timerOpen ? Settings.islandTimerWidth
            : (recOpen ? Settings.islandRecordWidth
              : (clipOpen ? Settings.islandClipboardWidth
                : (calcOpen ? Settings.islandCalcWidth
                  : (systemOpen ? 440
                    : (Media.expanded ? Media.panelWidth : Panel.panelWidth))))))
        // `Today.openHeight` (NO todayHeight pelado): es la altura real de la
        // cápsula con la vista abierta, la MISMA propiedad que usa Island.qml
        // para el morph. Si se desincronizaran, el capturador se comería los
        // clics del historial y los leería como «clic fuera», cerrando la vista
        // justo donde el usuario ha pulsado.
        readonly property real islandHeight: Today.active
          ? Today.openHeight
          : (timerOpen ? Settings.islandTimerHeight
            : (recOpen ? Settings.islandRecordHeight
              : (clipOpen ? Settings.islandClipboardHeight
                : (calcOpen ? Settings.islandCalcHeight
                  : (systemOpen ? 340
                    : (Media.expanded ? Media.panelHeight : Panel.expandedHeight))))))

        x: window.extended ? window.surfaceGeo.x : islandXPos
        y: window.extended ? window.surfaceGeo.y : islandYPos
        width: window.extended ? window.surfaceGeo.width : islandWidth
        height: window.extended ? window.surfaceGeo.height : islandHeight
        // En la isla la silueta crece/recoge junto a la cápsula; en extendido
        // la tarjeta la pinta ExtendedSurfaces con su propia geometría.
        Behavior on height {
          enabled: !window.extended
          NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }
      }

      // Barra extendida que queda fuera del capturador mientras hay un popover:
      // sus módulos (red, volumen, ajustes, medios) tienen que seguir vivos.
      // En un modal mide 0×0 a propósito: el atenuado la cubre y un clic en ella
      // cierra, como cualquier otro punto del fondo.
      Rectangle {
        id: barArea
        x: window.barGeo.x
        y: window.barGeo.y
        width: window.barGeo.width
        height: window.barGeo.height
        color: "transparent"
      }

      // Toasts: se pueden pulsar con una superficie abierta. Se sustituyen entre
      // sí (OSD ↔ notificación) sin cerrar la superficie.
      Rectangle {
        id: toastArea
        x: window.toastGeo.x
        y: window.toastGeo.y
        width: window.toastGeo.width
        height: window.toastGeo.height
        color: "transparent"
      }
    }
  }
}
