import QtQuick
import Quickshell
import Quickshell.Wayland._WlrLayerShell

import qs.services

// Capturador de clics "fuera de la shell expandida" — cubre cuatro cosas:
//   1) el panel de ajustes (la burbuja de estado expandida, Panel.expanded),
//   2) la burbuja de medios (el reproductor expandido, Media.expanded),
//   3) la vista "hoy" del pill central (Today.active, fecha + notificaciones),
//   4) el temporizador: sus dos paneles DENTRO del pill, el de configuración
//      (Chrono.configOpen) o el de control (Chrono.expanded).
//   5) el grabador, igual: el de CONFIGURACIÓN (Record.menuOpen) o el de
//      CONTROL (Record.expanded), los dos dentro del pill y con las mismas
//      medidas, así que la silueta es una.
//   6) el historial del portapapeles (Clipboard.menuActive), también dentro
//      del pill con sus medidas (Settings.islandClipboardWidth/Height, las
//      mismas que el estado "clipboard" de Island).
//   7) la calculadora (Calculator.menuActive), igual: panel del pill con sus
//      medidas (Settings.islandCalcWidth/Height, las del estado "calc").
// Ventana transparente a pantalla completa que solo existe mientras una de
// ellas está abierta.
//   - La región de entrada (mask) con Intersection.Xor deja fuera la silueta
//     correspondiente: los botones del panel / la rueda de fechas siguen
//     recibiendo clics.
//   - Cualquier clic en el resto de la pantalla lo recibe este capturador y
//     cierra lo que esté abierto ("clic fuera", igual que el menú de energía).
// El clic de cierre no se propaga a las ventanas de debajo (capa Overlay).
// Vive en su propio Scope (como PowerCatcher): una ventana por pantalla.
Scope {
  id: root

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: window
      required property var modelData
      screen: modelData

      visible: Surfaces.caught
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

      // ── Estilo extendido ────────────────────────────────────────────────
      // El panel de ajustes y el reproductor caen DEBAJO de la barra. Además
      // la barra entera se excluye del capturador: sus módulos tienen que
      // seguir recibiendo clics con el panel abierto (el de ajustes lo cierra,
      // los de red/volumen cambian de vista). Las medidas son las mismas que
      // usan ExtendedBar/IslandWindow: margen 8, aire interior 14 y alto mínimo
      // del pill (36).
      readonly property bool extended: Settings.shellStyle === "extended"
      readonly property real barHeight: Math.max(
        Settings.extendedBarHeight, Settings.surfaceSizes.collapsed.height)
      readonly property int barMargin: 8
      readonly property int barInset: 14
      // Ancho máximo del tray (BarStatus: 34+34+78+34 + 3 huecos de 2). El
      // panel de medios se pega a su izquierda; usar el máximo deja un margen
      // de más cuando no hay batería, pero nunca de menos (el fantasma tiene
      // que cubrir el panel real entero).
      readonly property int trayMax: 186
      readonly property bool dropdownOpen: window.extended
        && (Panel.expanded || Media.expanded)
      readonly property int dropdownY: Settings.islandTopMargin + window.barHeight + 4

      // Región de entrada: toda la pantalla menos la silueta abierta (Xor
      // invierte: lo que cae en panelArea no captura clics). En extendido se
      // le suma la barra (Combine) para que el tray quede también fuera del
      // capturador; el Xor final se aplica a la unión de las dos.
      mask: Region {
        item: panelArea
        intersection: Intersection.Xor
        Region {
          item: barArea
          intersection: Intersection.Combine
        }
      }

      // Clic en cualquier sitio fuera de lo abierto → se cierra.
      MouseArea {
        anchors.fill: parent
        onClicked: {
          Surfaces.closeAll()
        }
      }

      // Rectángulo "fantasma" que marca la silueta abierta en pantalla; solo lo
      // usa el mask para excluirla de la captura de clics.
      //   - Burbuja expandida (panel): anclada a la derecha del pill (igual que
      //     StatusBubble), desplazándose a la izquierda si no cabe.
      //   - Burbuja de medios: anclada a la IZQUIERDA del pill (como
      //     MediaBubble), pegada al borde si no cabe.
      //   - Vista "hoy": el propio pill expandido, centrado en islandPositionX.
      //   - Temporizador y grabador: el propio pill expandido, cada uno con sus
      //     medidas (Settings.islandTimerWidth/Height y
      //     Settings.islandRecordWidth/Height, las mismas que los estados
      //     "timer" y "record" de Island). Los dos son paneles del pill, igual
      //     que la vista de arriba: no hay silueta en ningún otro sitio.
      //   - Portapapeles: el propio pill expandido, con sus medidas
      //     (Settings.islandClipboardWidth/Height, las del estado "clipboard").
      // La precedencia importa porque, durante el arranque, un panel sigue
      // abierto un instante después de pedir el otro: mientras el que se ve
      // siga abierto manda SU silueta. Nunca hay dos a la vez (los servicios se
      // cierran entre sí con "lo último gana"); si no hay ninguna, la geometría
      // da igual.
      // Todo se calcula con Settings/Panel/Media/Today/Chrono porque esta
      // ventana no ve los ids `bubble`/`mediaBubble`/`island` (las ventanas de
      // distintos scopes no comparten el contexto QML).
      Rectangle {
        id: panelArea

        readonly property int islandX: Math.round(
          (parent.width - Settings.islandCollapsedWidth)
          * (Settings.islandPositionX / 100))
        readonly property int todayX: Math.round(
          (parent.width - Today.todayWidth)
          * (Settings.islandPositionX / 100))
        readonly property int timerX: Math.round(
          (parent.width - Settings.islandTimerWidth)
          * (Settings.islandPositionX / 100))
        // El portapapeles es otro panel del pill: misma fórmula con sus medidas.
        readonly property int clipboardX: Math.round(
          (parent.width - Settings.islandClipboardWidth)
          * (Settings.islandPositionX / 100))
        // La calculadora, igual: panel del pill con sus medidas.
        readonly property int calcX: Math.round(
          (parent.width - Settings.islandCalcWidth)
          * (Settings.islandPositionX / 100))
        // El panel del grabador mide lo mismo que el del temporizador por
        // casualidad, no por contrato: cada uno lee su propia clave de settings.
        // Se calcula con la suya, que es la fuente única, para que cambiar el
        // tamaño de uno no desincronice la silueta del otro.
        readonly property int recordX: Math.round(
          (parent.width - Settings.islandRecordWidth)
          * (Settings.islandPositionX / 100))
        // En extendido los dos paneles son desplegables del extremo derecho:
        // ajustes queda alineado con el aire interior de la barra y medios a
        // la izquierda del tray (con el máximo de ancho para que el fantasma
        // cubra siempre el panel real).
        readonly property int extendedRight: parent.width - window.barMargin - window.barInset
        readonly property int bubblePanelX: window.extended
          ? Math.max(Settings.islandTopMargin, extendedRight - Panel.panelWidth)
          : Math.min(
              islandX + Settings.islandCollapsedWidth + 8,
              Math.max(Settings.islandTopMargin,
                       parent.width - Panel.panelWidth - 8))
        readonly property int mediaPanelX: window.extended
          ? Math.max(Settings.islandTopMargin,
              extendedRight - window.trayMax - 8 - Media.panelWidth)
          : Math.max(Settings.islandTopMargin, islandX - Media.panelWidth - 8)
        // Fantasma de medios en extendido: se extiende hasta el borde interior
        // de la barra porque el tray puede ser más estrecho (sin batería) y el
        // panel real quedaría más a la derecha. De sobra es inofensivo; de
        // menos, el capturador se comería clics DENTRO del panel.
        readonly property int mediaGhostWidth: window.extended
          ? Media.panelWidth + window.trayMax + 8 : Media.panelWidth
        // Ni el temporizador ni el grabador necesitan silueta propia: sus dos
        // paneles (config y control) nacen del pill, con las mismas medidas cada
        // uno, así que cada uno usa la suya —`timerX` y `recordX`— y por eso sus
        // `cfgOpen`/`expanded` se funden en un solo booleano.
        //
        // Precedencia: hoy > temporizador > grabador > portapapeles > medios >
        // panel de ajustes. Los tres del medio van por ese orden porque son
        // paneles del pill y abrir uno siempre recoge al otro ("lo último gana"
        // en los servicios), así que nunca hay dos abiertos a la vez y la
        // precedencia solo sirve para que, en el hueco de un fotograma, mande el
        // que el usuario acaba de pedir.
        readonly property bool timerOpen: Chrono.configOpen || Chrono.expanded
        readonly property bool recOpen: !timerOpen
          && (Record.menuOpen || Record.expanded)
        readonly property bool clipOpen: !timerOpen && !recOpen
          && Clipboard.menuActive
        readonly property bool calcOpen: !timerOpen && !recOpen && !clipOpen
          && Calculator.menuActive

        readonly property bool systemOpen: !timerOpen && !recOpen && !clipOpen && !calcOpen
          && !Media.expanded && !Today.active && SystemUsage.menuActive
        readonly property int systemX: Math.round((parent.width - 440) * (Settings.islandPositionX / 100))
        x: Today.active ? todayX
          : (timerOpen ? timerX
            : (recOpen ? recordX
              : (clipOpen ? clipboardX
                : (calcOpen ? calcX
                : (systemOpen ? systemX : (Media.expanded ? mediaPanelX : bubblePanelX))))))
        y: window.dropdownOpen ? window.dropdownY : Settings.islandTopMargin
        width: Today.active ? Today.todayWidth
          : (timerOpen ? Settings.islandTimerWidth
            : (recOpen ? Settings.islandRecordWidth
              : (clipOpen ? Settings.islandClipboardWidth
                : (calcOpen ? Settings.islandCalcWidth
                : (systemOpen ? 440
                  : (Media.expanded ? mediaGhostWidth : Panel.panelWidth))))))
        // `Today.openHeight` (NO todayHeight pelado): es la altura real de la
        // cápsula con la vista abierta, la MISMA propiedad que usa Island.qml
        // para el morph en vez de repetir la fórmula aquí. Si las dos se
        // desincronizaran, el capturador se comería los clics de la zona de
        // abajo (el historial de notificaciones) y los leería como "clic
        // fuera", cerrando la vista justo donde el usuario ha clicado. Solo la
        // banda del gestor y la previsualización cambian esta altura, y las dos
        // con la misma curva de 240 ms que el Behavior de la cápsula.
        height: Today.active
          ? Today.openHeight
          : (timerOpen ? Settings.islandTimerHeight
            : (recOpen ? Settings.islandRecordHeight
              : (clipOpen ? Settings.islandClipboardHeight
                : (calcOpen ? Settings.islandCalcHeight
                : (systemOpen ? 340 : (Media.expanded ? Media.panelHeight : Panel.expandedHeight))))))
        // Misma duración y curva que el Behavior on height del island, por si
        // la vista volviera a crecer: la silueta crece/se recoge junto a la
        // cápsula en lugar de dar un salto instantáneo.
        Behavior on height {
          NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
        }
        color: "transparent"
      }

      // Franja de la barra extendida que también queda fuera del capturador.
      // Solo se enciende con un desplegable abierto (panel o medios): es
      // cuando el tray tiene que seguir siendo clicable. En cualquier otro
      // estado mide 0×0 y el capturador cubre la pantalla como siempre.
      Rectangle {
        id: barArea
        x: window.barMargin
        y: Settings.islandTopMargin
        width: window.dropdownOpen ? parent.width - window.barMargin * 2 : 0
        height: window.dropdownOpen ? window.barHeight : 0
        color: "transparent"
      }
    }
  }
}