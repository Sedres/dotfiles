import QtQuick
import Qt5Compat.GraphicalEffects
import qs.components.widgets
import qs.services

// Burbuja de medios (espejo IZQUIERDO de la burbuja de estado, junto al pill):
//  - Reposo: círculo compacto con la miniatura de la pista (o glifo de música
//    sin portada) y un anillo de progreso alrededor — como el indicador de
//    batería, pero para el tiempo reproducido de la canción/vídeo.
//  - Clic → morf EN SITU al panel del reproductor (igual que el panel de
//    ajustes): portada pixelada de fondo y controles (anterior, play/pausa,
//    siguiente, barra de progreso con tiempos).
//  - Se oculta sin reproductor (Media.available) o cuando el island deja el
//    estado pill (IslandWindow); al volver aparece ya recogida.
//  - NO se cierra solo: clic fuera (PanelCatcher) o Escape.
Item {
  id: root

  // Fuente de verdad: el servicio Media (IPC / clic / clic fuera / Escape).
  property bool expanded: Media.expanded

  // ¿El ratón está sobre la burbuja? Ver `StatusBubble.hovered`: es lo que la
  // mantiene a la vista al pasar el ratón por el pill en el modo "Con el ratón".
  readonly property bool hovered: area.containsMouse

  width: root.expanded ? Media.panelWidth : 36
  height: root.expanded ? Media.panelHeight : 36

  Behavior on width {
    NumberAnimation {
      duration: Settings.osdMorphDuration
      easing.type: Easing.OutCubic
    }
  }
  Behavior on height {
    NumberAnimation {
      duration: Settings.osdMorphDuration
      easing.type: Easing.OutCubic
    }
  }

  // ── API ────────────────────────────────────────────────────────────────────
  function open(): void {
    Media.open();
  }
  function collapse(): void {
    Media.close();
  }

  // ── Escape cierra (requiere focus de teclado del island, que IslandWindow
  // concede mientras Media.expanded). Sin QML Shortcut: su destructor
  // segfaulta en el teardown de Qt 6.11 (QShortcutMap al cerrar la shell);
  // el foco + Keys es el patrón ya usado en StatusBubble / captura.
  focus: root.expanded
  Keys.onEscapePressed: {
    if (root.expanded) { e.accepted = true; root.collapse() }
  }
  // Atajos mientras la tarjeta tiene el foco: espacio reproduce/pausa y las
  // flechas buscan ±5 s, como en cualquier reproductor de escritorio.
  Keys.onSpacePressed: {
    if (root.expanded) { e.accepted = true; Media.playPause() }
  }
  Keys.onLeftPressed: {
    if (root.expanded && Media.lengthMs > 0) {
      e.accepted = true
      Media.seekTo(Math.max(0, Media.elapsedMs - 5000))
    }
  }
  Keys.onRightPressed: {
    if (root.expanded && Media.lengthMs > 0) {
      e.accepted = true
      Media.seekTo(Math.min(Media.lengthMs, Media.elapsedMs + 5000))
    }
  }

  // Radio real de la silueta (disco en reposo, panel al expandir). La máscara
  // de blur de IslandWindow lo lee: si no coincide con el dibujo, el blur se
  // sale de las esquinas o se queda como elipse.
  readonly property real silhouetteRadius: shell.radius

  // ── Silueta: disco en reposo, panel al expandir (morph como el pill) ────────
  Rectangle {
    id: shell
    anchors.fill: parent
    radius: root.expanded ? 32 : width / 2
    color: Settings.surface
    border.color: Settings.glassActive ? Settings.glassEdge : Theme.silhouette(Settings.foreground)
    border.width: 1
    clip: true
    GlassOverlay {
      anchors.fill: parent
      cornerRadius: shell.radius
    }
    Behavior on radius {
      NumberAnimation {
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    }
  }

  // ── Capa círculo (reposo) ───────────────────────────────────────────────────
  // Anclada a la DERECHA (junto al pill): al expandir NO se mueve de sitio —
  // se desvanece (con escala desde su centro) mientras el panel nace de ella
  // hacia la izquierda, como la burbuja de estado.
  Item {
    id: circleLayer
    width: 36
    height: 36
    anchors.top: parent.top
    anchors.right: parent.right
    opacity: root.expanded ? 0 : 1
    scale: root.expanded ? 0.8 : 1
    Behavior on opacity {
      NumberAnimation {
        duration: 170
      }
    }
    Behavior on scale {
      NumberAnimation {
        duration: 280
        easing.type: Easing.OutCubic
      }
    }

    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      enabled: !root.expanded
      onClicked: root.open()
    }

    // Luz de hover ligera sobre la burbuja.
    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: Qt.alpha(Settings.foreground, area.containsMouse && !root.expanded ? 0.07 : 0)
      Behavior on color {
        ColorAnimation {
          duration: 140
        }
      }
    }

    // Anillo de progreso de la pista (como la batería, para el tiempo).
    MediaArc {
      anchors.fill: parent
      fraction: Media.progress
      z: 1
    }

    // Miniatura de la pista CIRCULAR de verdad (OpacityMask; `clip` de Rectangle
    // recorta al cuadrado, por eso la imagen se asomaba cuadrada).
    Rectangle {
      id: thumbBox
      anchors.centerIn: parent
      width: 22
      height: 22
      radius: width / 2
      color: Qt.alpha(Settings.foreground, 0.06)
      z: 2
    }
    Item {
      id: thumbMask
      anchors.centerIn: parent
      width: 22
      height: 22
      visible: Media.artUrl !== ""
      z: 2
      layer.enabled: true
      layer.effect: OpacityMask {
        maskSource: Rectangle {
          width: thumbMask.width
          height: thumbMask.height
          radius: width / 2
        }
      }
      Image {
        anchors.fill: parent
        source: Media.artUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
      }
    }
    Text {
      anchors.centerIn: parent
      text: Glyphs.music
      font.family: Theme.fontPhosphor
      font.pixelSize: 12
      color: Qt.alpha(Settings.foreground, 0.85)
      visible: Media.artUrl === ""
      textFormat: Text.PlainText
      z: 2
    }
  }

  // ── Capa panel (expandido) ──────────────────────────────────────────────────
  MediaPanel {
    // El contenido crece DENTRO del morph, IGUAL que el fondo: su rect sigue
    // el tamaño de la burbuja con el mismo binding (anchors.fill) y la misma
    // curva que el shell (380 ms OutCubic), sin transform de escala — la card
    // se transforma por su propio tamaño, como antes. El OpacityMask recorta
    // el contenido a la forma redondeada mientras crece y la opacidad hace el
    // cruce corto (200 ms) con el círculo compacto.
    anchors.fill: parent
    radius: root.expanded ? 32 : width / 2
    opacity: root.expanded ? 1 : 0
    enabled: root.expanded
    Behavior on opacity {
      NumberAnimation {
        duration: 200
        easing.type: Easing.OutCubic
      }
    }
  }
}
