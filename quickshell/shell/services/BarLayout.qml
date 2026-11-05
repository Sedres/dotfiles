pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Tabla de colocación de las superficies del estilo EXTENDIDO.
//
// Una sola pregunta —«¿qué hay abierto y de qué tipo es?»— y una sola respuesta
// para la geometría. IslandWindow, ExtendedSurfaces y PanelCatcher leen de aquí
// en vez de repetir cada uno su lista de `if`. Eso es lo que evita el fallo
// clásico de este tipo de refactor: que el panel se dibuje en un sitio y el
// capturador de clics lo excluya en otro.
//
// Tipos:
//   - popover: cuelga de la barra. La barra sigue viva y clicable.
//   - modal:   tarjeta centrada con fondo atenuado. La barra queda debajo.
//   - "":      no hay superficie (o es la captura, que va aparte).
Singleton {
  id: root

  // Qué superficie está puesta. Es la misma fuente que usa el island: abrir una
  // cierra las demás, así que aquí nunca hay que decidir entre dos.
  readonly property string active: Surfaces.active

  readonly property string kind: root.kindOf(root.active)
  readonly property bool surfaceOpen: root.kind !== ""
  readonly property bool popoverOpen: root.kind === "popover"
  readonly property bool modalOpen: root.kind === "modal"

  // La salida donde se dibujan popovers, modales y toasts. Todas las pantallas
  // tienen barra, pero el contenido flotante solo se abre en la activa (la del
  // espacio enfocado). Si niri todavía no ha dicho cuál es, se usa la primera.
  readonly property string activeOutput: {
    for (var i = 0; i < Workspaces.list.length; i++) {
      if (Workspaces.list[i].focused)
        return String(Workspaces.list[i].output)
    }
    return Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
  }

  function kindOf(name: string): string {
    if (name === "today" || name === "panel" || name === "media"
        || name === "chrono" || name === "record" || name === "system"
        || name === "clipboard" || name === "emoji" || name === "calc"
        || name === "power")
      return "popover"
    if (name === "wallpaper" || name === "launcher" || name === "keybinds")
      return "modal"
    return ""
  }

  // De qué borde de la barra cuelga. Los modales no usan esto: van centrados.
  function anchorOf(name: string): string {
    if (name === "panel" || name === "record" || name === "system")
      return "right"
    if (name === "media")
      return "tray"
    return "center"
  }

  // Medidas de cada superficie. Las que ya viven en Settings se leen de ahí
  // para no tener dos fuentes; las que no (hoy, ajustes, medios, monitor y
  // atajos) se declaran aquí, que es su sitio natural.
  function sizeOf(name: string): var {
    if (name === "today")
      // En la barra no hay banda de reloj dentro de la tarjeta (ver barMode en
      // TodayContent): se descuenta el alto del pill para no dejar un hueco
      // vacío arriba. Today.openHeight sigue siendo la fuente única del resto.
      return {
        width: Today.todayWidth,
        height: Today.openHeight - Settings.surfaceSizes.collapsed.height
      }
    if (name === "panel")
      return { width: Panel.panelWidth, height: Panel.expandedHeight }
    if (name === "media")
      return { width: Media.panelWidth, height: Media.panelHeight }
    if (name === "system")
      return { width: 440, height: 340 }
    if (name === "keybinds")
      return { width: 520, height: 480 }
    var sizes = Settings.surfaceSizes
    if (name === "chrono")
      return sizes.timer
    if (name === "record")
      return sizes.record
    if (sizes[name] !== undefined)
      return sizes[name]
    return { width: 0, height: 0 }
  }

  function xFor(name: string, screenWidth: real): real {
    var size = root.sizeOf(name)
    var w = Math.min(size.width, Math.max(0, screenWidth - BarMetrics.sideMargin * 2))
    var x = 0
    var anchor = root.anchorOf(name)
    if (root.kindOf(name) === "modal")
      x = Math.round((screenWidth - w) / 2)
    else if (anchor === "right")
      x = BarMetrics.rightInner(screenWidth) - w
    else if (anchor === "tray")
      x = BarMetrics.rightInner(screenWidth) - BarMetrics.trayWidth
        - BarMetrics.gap - w
    else
      x = Math.round((screenWidth - w) / 2)
    return Math.max(BarMetrics.sideMargin,
      Math.min(x, Math.max(BarMetrics.sideMargin, screenWidth - BarMetrics.sideMargin - w)))
  }

  function yFor(name: string, screenWidth: real, screenHeight: real): real {
    var size = root.sizeOf(name)
    if (root.kindOf(name) === "modal") {
      var h = Math.min(size.height, Math.max(0, screenHeight - 24))
      return Math.max(BarMetrics.popoverY(), Math.round((screenHeight - h) / 2))
    }
    return BarMetrics.popoverY()
  }

  // Geometría completa. El alto de un popover se recorta a lo que cabe bajo la
  // barra: un panel de 748 px en una pantalla de 768 no puede salirse.
  function geometry(name: string, screenWidth: real, screenHeight: real): var {
    var size = root.sizeOf(name)
    var kind = root.kindOf(name)
    var maxH = kind === "modal"
      ? Math.max(0, screenHeight - 24)
      : BarMetrics.maxDropHeight(screenHeight)
    var h = Math.min(size.height, maxH)
    var w = Math.min(size.width, Math.max(0, screenWidth - BarMetrics.sideMargin * 2))
    return {
      x: root.xFor(name, screenWidth),
      y: root.yFor(name, screenWidth, screenHeight),
      width: w,
      height: h
    }
  }

  // ── Toasts ─────────────────────────────────────────────────────────────────
  // El OSD es un aviso corto centrado; la notificación es una tarjeta a la
  // derecha, bajo el tray. Los dos viven DEBAJO de la barra, no dentro de ella.
  //
  // En la barra solo hay UN aviso a la vez: al llegar uno nuevo, el dueño llama
  // a `Surfaces.dismissToasts()` (no a `supersede()`), así que la notificación
  // sustituye al OSD y viceversa sin cerrar la superficie que esté abierta. El
  // orden deja ganar a la notificación si por un fotograma hubiera las dos.
  readonly property string toastKind: Notifications.osdActive ? "notif"
    : ((Audio.osdActive || Brightness.osdActive || KeyboardLocks.osdActive) ? "osd" : "")
  function toastGeometry(kind: string, screenWidth: real, screenHeight: real): var {
    var w = kind === "notif"
      ? Settings.islandNotificationWidth : 250
    var h = kind === "notif"
      ? Settings.islandNotificationHeight : 54
    // Las notificaciones también van centradas bajo la barra: así no tapan el
    // tray ni los medios y se leen igual que el OSD.
    var x = Math.round((screenWidth - w) / 2)
    x = Math.max(BarMetrics.sideMargin,
      Math.min(x, Math.max(BarMetrics.sideMargin, screenWidth - BarMetrics.sideMargin - w)))
    return {
      x: x,
      y: BarMetrics.popoverY(),
      width: w,
      height: h
    }
  }
}
