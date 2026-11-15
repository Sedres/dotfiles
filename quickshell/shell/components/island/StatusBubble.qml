import QtQuick
import qs.components.widgets
import qs.services

// Burbuja de estado satélite (estilo "status circle" del iPhone Duo) que se
// transforma EN SITU en el panel de ajustes rápidos, igual que el pill central:
//  - Reposo: círculo compacto junto al pill; la batería es un anillo completo
//    alrededor del icono de red central (wi‑fi o ethernet según lo conectado).
//  - Clic izquierdo → la burbuja se expande en el panel (botones redondos).
//    Clic derecho → se expande directamente en los ajustes de Wi‑Fi.
//  - En el panel, los botones redondos alternan con clic izquierdo y abren sus
//    ajustes con clic derecho. NO se cierra por tiempo: se cierra con un clic
//    fuera (PanelCatcher), con Escape o con el ✕.
//  - La visibilidad durante los morphs del island la gestiona IslandWindow
//    (cuando se oculta, la burbuja se recoge sola con collapse()).
Item {
  id: root

  // Fuente de verdad: el servicio Panel (Mod+P / clic / clic fuera / Escape).
  property bool expanded: Panel.expanded
  property string view: Panel.view  // "toggles" | "wifi" | "bluetooth" | "power" | "brillo" | "sonido"

  // ¿El ratón está sobre la burbuja? Lo usa IslandWindow para su modo "Con el
  // ratón": revelada al pasar por el pill, se queda mientras el puntero siga
  // encima, para poder pulsarla (si desapareciera al ir hacia ella, no habría
  // forma de hacerle clic).
  readonly property bool hovered: area.containsMouse

  width: root.expanded ? Panel.panelWidth : 36
  height: root.expanded ? Panel.expandedHeight : 36

  // Misma duración y curva que la forma de la isla (ver Island `radius`): la
  // burbuja y la isla se transforman a la vez, no cada una a su ritmo.
  Behavior on width { NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic } }
  Behavior on height { NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic } }

  // ── API ────────────────────────────────────────────────────────────────────
  function open(initialView: string): void {
    Panel.open(initialView)
  }

  function collapse(): void {
    Panel.close()
    qsPanel.stopScan()
  }

  function setView(newView: string): void {
    Panel.setView(newView)
  }

  // ── Escape cierra el panel. Sin QML Shortcut: su destructor segfaulta en el
  // teardown de Qt 6.11, así que usamos foco + propagación por la cadena.
  focus: root.expanded
  Keys.onEscapePressed: event => {
    if (!root.expanded)
      return
    event.accepted = true
    root.collapse()
  }

  // Radio real de la silueta (disco en reposo, panel al expandir). La máscara
  // de blur de IslandWindow lo lee: si no coincide con el dibujo, el blur se
  // sale de las esquinas o se queda como elipse.
  readonly property real silhouetteRadius: shell.radius

  // ── Silueta: disco en reposo, panel al expandir (morph como el pill) ────────
  Rectangle {
    id: shell
    anchors.fill: parent
    radius: root.expanded ? Settings.islandNotifRadius : width / 2
    color: Settings.surface
    border.color: Settings.glassActive ? Settings.glassEdge : Theme.silhouette(Settings.foreground)
    border.width: 1
    clip: true
    GlassOverlay {
      anchors.fill: parent
      cornerRadius: shell.radius
    }
    Behavior on radius { NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic } }
  }

  // ── Capa círculo (reposo) ───────────────────────────────────────────────────
  // Se queda anclada arriba‑izquierda: al expandir se desvanece (con escala)
  // mientras el panel crece, como la píldora cuando cambia de estado.
  Item {
    id: circleLayer
    width: 36
    height: 36
    anchors.top: parent.top
    anchors.left: parent.left
    opacity: root.expanded ? 0 : 1
    scale: root.expanded ? 0.8 : 1
    Behavior on opacity { NumberAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    MouseArea {
      id: area
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      enabled: !root.expanded
      onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) root.open("wifi")
        else root.open("toggles")
      }
    }

    // Luz de hover ligera sobre la burbuja.
    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: Qt.alpha(Settings.foreground, area.containsMouse && !root.expanded ? 0.07 : 0)
      Behavior on color { ColorAnimation { duration: 140 } }
    }

    // Anillo alrededor del icono de red. Con batería es su nivel; en un
    // sobremesa (sin batería) va LLENO (BatteryArc.shownLevel = 100 %), para no
    // perder el aro del círculo de estado. Por eso ya no se oculta.
    BatteryArc {
      anchors.fill: parent
      z: 1
    }

    // Icono de red central.
    NetIcon {
      anchors.centerIn: parent
      width: 20
      height: 20
      z: 2
    }

    // Rayo de carga: glifo ph-lightning a las 6 h, CENTRADO en el hueco que
    // BatteryArc abre abajo al asomar el rayo (gapAngle), así que queda sobre
    // interior limpio: el anillo NO le pasa por detrás y el trazo ya no cruza
    // su zigzag (que es lo que hacía que no se viera bien con el anillo
    // cerrado). Por encima de todo (z:3).
    //  - Va sin contorno: al caer en el hueco no hay línea debajo, y el
    //    contorno de 1 px no cabría entre las puntas redondeadas del anillo.
    //  - Sin `horizontalCenterOffset`: con −1 la tinta caía en x≈20.5, 1 px a
    //    la izquierda del eje (21.5), y eso cargaba el hueco a la izquierda
    //    —justo el "pegado a la izquierda" original—. Sin offset el centroide
    //    cae en x≈21.5, centrado en el hueco.
    //  - 9 px de alto: con el wifi a 16 la tinta de arriba acaba en y≈25 y el
    //    rayo arranca en y≈27 (≈2 px de aire); a 12 px se solapaban ~3 px.
    // Sale con el ENCHUFE CONECTADO (acOnline), no solo al cargar: así aparece
    // a la vez que el flash de NetIcon y no depende de que la batería haya
    // reportado aún "Charging" (o esté llena y se quede en "Full").
    Text {
      id: bolt
      visible: Battery.present
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 0
      font.family: Theme.fontPhosphor
      font.pixelSize: 9
      text: Glyphs.lightning
      color: Settings.foreground
      z: 3
      opacity: (Battery.acOnline || Battery.charging) ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
  }

  // ── Capa panel (expandido) ──────────────────────────────────────────────────
  // El contenido vuela RECORTADO a la silueta de la burbuja: durante el morph
  // de apertura/cierre el panel se REVELA desde arriba-izquierda (como el pill
  // con la cápsula clip) en vez de asomar por la derecha/abajo. Sin el corte
  // el panel (tamaño FIJO 440 de ancho, anclado arriba-izquierda) iba SIEMPRE a
  // tamaño final mientras la burbuja crecía: solo la opacidad lo amortiguaba,
  // y a medio morph (opacidad ~50%, burbuja ~88% crecida) se veía un
  // rectángulo del contenido sobresaliendo por el borde derecho de la burbuja
  // — con la card clara del rediseño, imposible de no ver. El wrapper (clip)
  // sigue la geometría de la burbuja y el panel conserva su tamaño fijo, tal
  // como exige el morph (sin re-compresión de tiles/sliders por frame).
  Item {
    id: panelLayer
    anchors.fill: parent
    clip: true

    QuickSettingsPanel {
      id: qsPanel
      width: Panel.panelWidth
      height: Panel.expandedHeight
      anchors.top: parent.top
      // En compacta la burbuja crece desde el centro del pill: el contenido va
      // centrado dentro de ella para que no se deslice al crecer.
      x: Settings.shellStyle === "compact" ? (parent.width - width) / 2 : 0
      host: root
      view: root.view
      opacity: root.expanded ? 1 : 0
      scale: root.expanded ? 1 : 0.95
      enabled: root.expanded
      Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
  }
}