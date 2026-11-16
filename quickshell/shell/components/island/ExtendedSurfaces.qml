import QtQuick

import qs.components.widgets
import qs.services

// Capa flotante del estilo EXTENDIDO: popovers, modales y toasts.
//
// La barra (ExtendedBar) es persistente; esto es lo que cuelga de ella. Tres
// capas, de abajo arriba:
//   1. atenuado del modal (solo modales),
//   2. tarjeta de la superficie abierta (popover o modal),
//   3. toasts (OSD centrado y notificación a la derecha).
//
// Solo hay UNA superficie a la vez: la decide `Surfaces.active` y su tipo y
// geometría salen de `BarLayout`, la misma tabla que lee PanelCatcher para
// recortar los clics. Así lo dibujado y lo clicable no pueden separarse.
//
// En el estilo isla este ítem no pinta nada (`activeStyle`): las superficies
// siguen viviendo dentro de Island.qml, con sus morphs de siempre.
Item {
  id: root

  property string outputName: ""

  readonly property bool activeStyle: Settings.extendedBar
  // Todas las pantallas tienen barra, pero popovers, modales y toasts solo se
  // dibujan en la salida activa.
  readonly property bool onThisOutput: BarLayout.activeOutput === root.outputName
  readonly property bool open: root.activeStyle && root.onThisOutput
    && BarLayout.surfaceOpen
  readonly property bool modal: root.open && BarLayout.modalOpen

  // Nombre "retenido": al cerrar, `BarLayout.active` pasa a "" y la geometría
  // a 0×0. Si la tarjeta leyera eso directamente se encogería a la vez que se
  // desvanece. Con el nombre retenido conserva su sitio durante el fundido; el
  // contenido se destruye un poco después (closeTimer).
  property string shownName: ""
  onOpenChanged: {
    if (root.open) {
      root.shownName = BarLayout.active
      closeTimer.stop()
      // El foco tiene que venir a la tarjeta: si otro ítem de la ventana (la
      // copia oculta del island, sin ir más lejos) conserva el foco activo, el
      // `focus: root.open` de abajo no se lo quita y las teclas —Escape en los
      // paneles que no traen su propio manejador— se pierden. Los contenidos
      // con buscador o editor recuperan el suyo en su guardia de 60 ms.
      // Se aplaza al siguiente ciclo: en este instante `visible` todavía puede
      // estar en false (sale de `opacity`), y un ítem invisible no toma foco.
      Qt.callLater(card.forceActiveFocus)
    } else {
      closeTimer.restart()
    }
  }
  // Cambiar de superficie sin pasar por el estado cerrado (p. ej. abrir el
  // reproductor con el panel de ajustes puesto) también actualiza el nombre.
  Connections {
    target: BarLayout
    function onActiveChanged(): void {
      if (root.open) root.shownName = BarLayout.active
    }
  }
  // Un solo `Component.onCompleted` en la raíz: QML no admite dos manejadores
  // para la misma señal en el mismo objeto. Aquí se siembran los dos nombres
  // retenidos (superficie y toast) por si la capa se crea con algo ya puesto.
  Component.onCompleted: {
    if (root.open) root.shownName = BarLayout.active
    if (BarLayout.toastKind !== "") root.toastName = BarLayout.toastKind
    // Sembrar `contentAlive` también: si la capa nace con una superficie ya
    // puesta (recarga en caliente de la shell), `open` no ha cambiado todavía y
    // su `onOpenChanged` no llega a encender el contenido.
    root.contentAlive = root.contentWanted
  }

  // El contenido se destruye 220 ms después de cerrar: lo justo para que el
  // fundido de salida tenga algo que enseñar. Si se vuelve a abrir, se para.
  property bool contentAlive: false
  Timer {
    id: closeTimer
    interval: 220
  }

  // Mantener el contenido vivo mientras haya tarjeta; lo enciende el mismo
  // cambio de `open` que retiene el nombre. Al terminar closeTimer (o al abrir)
  // el binding vuelve a decidir y destruye el contenido en el cierre.
  readonly property bool contentWanted: root.open
    || (root.shownName !== "" && closeTimer.running)
  onContentWantedChanged: root.contentAlive = root.contentWanted

  readonly property var geo: BarLayout.geometry(root.shownName, root.width, root.height)

  // ── 1. Atenuado del modal ─────────────────────────────────────────────────
  // Cubre también la barra: un clic en ella cae aquí y cierra, igual que un
  // clic en el fondo de la pantalla.
  Rectangle {
    id: dim
    anchors.fill: parent
    visible: opacity > 0.001
    opacity: root.modal ? 1 : 0
    color: Qt.rgba(0.02, 0.03, 0.05, 0.45)
    Behavior on opacity {
      NumberAnimation { duration: Settings.gamingMode ? 0 : Theme.durFade }
    }

    MouseArea {
      anchors.fill: parent
      enabled: root.modal
      acceptedButtons: Qt.LeftButton
      onClicked: Surfaces.closeActive()
    }
  }

  // ── 2. Tarjeta de la superficie ───────────────────────────────────────────
  Item {
    id: card
    x: root.geo.x
    y: root.geo.y
    width: root.geo.width
    height: root.geo.height
    visible: opacity > 0.001
    opacity: root.open ? 1 : 0
    scale: root.open ? 1 : 0.985
    transformOrigin: Item.Top
    focus: root.open

    Behavior on opacity {
      NumberAnimation { duration: Settings.gamingMode ? 0 : 150 }
    }
    Behavior on scale {
      NumberAnimation {
        duration: Settings.gamingMode ? 0 : Theme.durMorph
        easing.type: Easing.OutCubic
      }
    }

    // Escape de las superficies que no llevan su propio manejador (ajustes y
    // reproductor) y teclado de «Hoy», que en la isla vive en Island.qml. Si
    // un contenido ya aceptó la tecla, no llega hasta aquí.
    Keys.onEscapePressed: (e) => {
      if (!root.open) return
      e.accepted = true
      if (root.shownName === "today") {
        if (Today.editorOpen) Today.closeEditor()
        else if (Today.dayExpanded) Today.closeDay()
        else if (Today.dayPreview) Today.closePreview()
        else Today.close()
        return
      }
      Surfaces.closeActive()
    }
    Keys.onPressed: (e) => {
      if (root.shownName !== "today") return
      if (Today.editorOpen) return
      if (e.key === Qt.Key_Left) { Today.selectOffset(-1); e.accepted = true }
      else if (e.key === Qt.Key_Right) { Today.selectOffset(1); e.accepted = true }
      else if (e.key === Qt.Key_Up) { Today.selectOffset(-7); e.accepted = true }
      else if (e.key === Qt.Key_Down) { Today.selectOffset(7); e.accepted = true }
      else if (e.key === Qt.Key_PageUp) { Today.prevMonth(); e.accepted = true }
      else if (e.key === Qt.Key_PageDown) { Today.nextMonth(); e.accepted = true }
      else if (e.key === Qt.Key_Home) { Today.goToday(); e.accepted = true }
      else if (e.key === Qt.Key_Space) { Today.togglePreview(); e.accepted = true }
      else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
        Today.openNew()
        e.accepted = true
      }
      else if (e.key === Qt.Key_N) { Today.openNew(); e.accepted = true }
      else if (e.key === Qt.Key_T) { Today.goToday(); e.accepted = true }
    }

    Rectangle {
      id: cardBg
      anchors.fill: parent
      radius: Math.min(BarMetrics.cardRadius, height / 2)
      color: Settings.surface
      border.color: Settings.glassActive ? Settings.glassEdge : Theme.silhouette(Settings.foreground)
      border.width: 1
      GlassOverlay {
        anchors.fill: parent
        cornerRadius: Math.min(BarMetrics.cardRadius, parent.height / 2)
      }
    }

    Item {
      id: contentLayer
      anchors.fill: parent
      clip: true

      Loader {
        id: content
        anchors.fill: parent
        active: root.contentAlive && root.shownName !== ""
        sourceComponent: {
          switch (root.shownName) {
            case "today": return todayComp
            case "panel": return panelComp
            case "media": return mediaComp
            case "chrono": return chronoComp
            case "record": return recordComp
            case "system": return systemComp
            case "clipboard": return clipboardComp
            case "emoji": return emojiComp
            case "calc": return calcComp
            case "power": return powerComp
            case "wallpaper": return wallpaperComp
            case "launcher": return launcherComp
            case "keybinds": return keybindsComp
            default: return null
          }
        }
      }
    }
  }

  // ── 3. Toasts ─────────────────────────────────────────────────────────────
  // Pila de avisos bajo la barra: las notificaciones se acumulan (hasta un
  // límite) y el OSD aparece encima sin retirarlas. Se vacía al abrir una
  // superficie o al llamar a Surfaces.dismissToasts().
  property int toastSeq: 0
  property int currentNotifToastId: 0
  ListModel { id: toastModel }

  function pushToast(kind: string): void {
    if (kind === "osd") root.removeToastsByKind("osd")
    if (toastModel.count >= 4) {
      var oldest = toastModel.get(toastModel.count - 1)
      toastModel.remove(toastModel.count - 1)
      if (oldest.kind === "notif" && Settings.extendedBar
          && Notifications.unreadCount > 0)
        Notifications.unreadCount--
    }
    var entry = { id: ++root.toastSeq, kind: kind }
    if (kind === "notif") {
      entry.appName = Notifications.appName
      entry.appIcon = Notifications.appIcon
      entry.appIconPath = Notifications.appIconPath
      entry.summary = Notifications.summary
      entry.body = Notifications.body
      entry.urgency = Notifications.urgency
      entry.stripeColor = Notifications.stripeColor.toString()
      entry.duration = Notifications.displayMs()
      root.currentNotifToastId = entry.id
    } else {
      entry.osdIconKind = root.osdIconKind
      entry.osdColor = root.osdColor.toString()
      entry.osdLevel = root.osdLevel
    }
    toastModel.insert(0, entry)
  }

  function removeToast(id: int): void {
    for (var i = 0; i < toastModel.count; i++) {
      if (toastModel.get(i).id === id) {
        toastModel.remove(i)
        return
      }
    }
  }

  function removeToastsByKind(kind: string): void {
    for (var i = toastModel.count - 1; i >= 0; i--) {
      if (toastModel.get(i).kind === kind) toastModel.remove(i)
    }
  }

  function clearToasts(): void {
    toastModel.clear()
    root.currentNotifToastId = 0
  }

  // Los mismos valores que Island.qml calcula para el OSD de la isla. Se
  // repiten aquí porque en extendido la isla está apagada (barMode) y este es
  // el único consumidor de OsdContent.
  readonly property string osdIconKind: Audio.osdActive
    ? (Audio.osdMic
        ? (Audio.osdMuted ? "mic-muted" : "mic")
        : (Audio.osdMuted || Audio.osdLevel <= 0 ? "muted" : "volume"))
    : "brightness"
  readonly property color osdColor: Audio.osdActive && (Audio.osdMic ? Audio.osdMuted : (Audio.osdMuted || Audio.osdLevel <= 0))
    ? Theme.danger
    : Settings.accent
  readonly property int osdLevel: Audio.osdActive ? Audio.osdLevel : Brightness.osdLevel

  Connections {
    target: Notifications
    function onOsdActiveChanged(): void {
      if (Notifications.osdActive) root.pushToast("notif")
      else if (toastModel.count > 0 && toastModel.get(0).kind === "notif")
        root.removeToast(toastModel.get(0).id)
    }
  }
  Connections { target: Audio; function onOsdActiveChanged(): void {
    if (Audio.osdActive) root.pushToast("osd")
    else root.removeToastsByKind("osd")
  } }
  Connections { target: Brightness; function onOsdActiveChanged(): void {
    if (Brightness.osdActive) root.pushToast("osd")
    else root.removeToastsByKind("osd")
  } }
  Connections { target: Surfaces; function onActiveChanged(): void {
    if (Surfaces.active !== "") root.clearToasts()
  } }
  Connections { target: Surfaces; function onToastClearTokenChanged(): void {
    root.clearToasts()
  } }

  Column {
    id: toastStack
    anchors.horizontalCenter: parent.horizontalCenter
    y: BarMetrics.popoverY()
    spacing: 8

    Repeater {
      model: toastModel
      delegate: Item {
        width: model.kind === "notif" ? Settings.islandNotificationWidth : 250
        height: model.kind === "notif" ? Settings.islandNotificationHeight : 54

        Timer {
          property int toastId: model.id
          property string toastKind: model.kind
          property int toastDuration: model.duration ?? 0
          // El banner de notificación se retira solo con su cuenta atrás. El OSD
          // NO: lo gestiona el flag de cada servicio (Audio/Brightness →
          // Delayer → onOsdActiveChanged → removeToastsByKind), y ese flag se
          // REINICIA en cada actualización (cada paso de volumen/brillo). Un Timer
          // aquí fijo se quedaba sin reiniciar y retiraba el toast a mitad de una
          // bajada/subida sostenida, con el flag aun en "OSD puesto": el aviso se
          // desvanecía y no volvía hasta el siguiente disparo.
          running: toastKind === "notif"
          interval: toastKind === "notif" ? toastDuration : Settings.osdDuration
          onTriggered: {
            if (toastKind === "notif" && toastId === root.currentNotifToastId)
              Notifications.closeCurrent()
            else {
              root.removeToast(toastId)
              if (toastKind === "notif" && Settings.extendedBar
                  && Notifications.unreadCount > 0)
                Notifications.unreadCount--
            }
          }
        }

        Rectangle {
          anchors.fill: parent
          radius: Math.min(BarMetrics.cardRadius, height / 2)
          color: Settings.surface
          border.color: Settings.glassActive ? Settings.glassEdge : Theme.silhouette(Settings.foreground)
          border.width: 1
          GlassOverlay {
            anchors.fill: parent
            cornerRadius: Math.min(BarMetrics.cardRadius, parent.height / 2)
          }
        }

        OsdContent {
          anchors.fill: parent
          visible: model.kind === "osd"
          island: QtObject {
            readonly property bool osd: model.kind === "osd"
            readonly property bool door: true
            readonly property bool notif: false
            // El OSD activo se actualiza en vivo (volumen/brillo que se mueve),
            // así que no se congela: se lee del estado actual de la shell.
            readonly property string osdIconKind: root.osdIconKind
            readonly property color osdColor: root.osdColor
            readonly property int osdLevel: root.osdLevel
            readonly property bool snapContent: false
          }
        }

        NotificationToast {
          anchors.fill: parent
          shown: model.kind === "notif"
          fadeDuration: 0
          // Los toasts OSD no traen datos de notificación: se rellenan con valores
          // neutros para que las propiedades tipadas no reciban `undefined`.
          appName: model.appName ?? ""
          appIcon: model.appIcon ?? ""
          appIconPath: model.appIconPath ?? ""
          summary: model.summary ?? ""
          body: model.body ?? ""
          urgency: model.urgency ?? 0
          stripeColor: model.stripeColor ?? Settings.accent
          bannerProgress: 1
          selfProgress: true
          duration: model.duration ?? 0
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          property int toastId: model.id
          property string toastKind: model.kind
          onClicked: {
            if (toastKind === "notif") {
              if (toastId === root.currentNotifToastId)
                Notifications.closeCurrent()
              else
                root.removeToast(toastId)
            } else {
              Audio.osdActive = false
              Brightness.osdActive = false
              root.removeToast(toastId)
            }
          }
        }
      }
    }
  }

  // ── Contenidos ────────────────────────────────────────────────────────────
  // Se crean solo cuando su superficie está puesta (Loader) para no duplicar
  // los procesos, focos y escaneos de los contenidos que Island.qml mantiene
  // en el estilo isla.

  Component {
    id: todayComp
    TodayContent {
      barMode: true
      // `door` siempre abierto: aquí no hay auto-ocultación que esperar.
      island: QtObject {
        readonly property bool today: root.shownName === "today"
        readonly property bool door: true
      }
    }
  }

  Component {
    id: panelComp
    QuickSettingsPanel {
      id: qsContent
      anchors.fill: parent
      host: QtObject {
        function setView(v: string): void { Panel.setView(v) }
        function collapse(): void {
          Panel.close()
          qsContent.stopScan()
        }
      }
      view: Panel.view
    }
  }

  Component {
    id: mediaComp
    MediaPanel {
      anchors.fill: parent
      radius: Math.min(BarMetrics.cardRadius, height / 2)
    }
  }

  Component {
    id: chronoComp
    Item {
      anchors.fill: parent
      ChronoPanel {
        visible: Chrono.configOpen
        enabled: visible
      }
      ChronoOptions {
        visible: Chrono.expanded
        enabled: visible
      }
    }
  }

  Component {
    id: recordComp
    Item {
      anchors.fill: parent
      RecordPanel {
        visible: Record.menuOpen
        enabled: visible
      }
      RecordOptions {
        visible: Record.expanded
        enabled: visible
      }
    }
  }

  Component {
    id: systemComp
    SystemMonitorPanel {
      anchors.fill: parent
    }
  }

  Component {
    id: clipboardComp
    ClipboardPanel {
      anchors.fill: parent
    }
  }

  Component {
    id: emojiComp
    EmojiPanel {
      anchors.fill: parent
    }
  }

  Component {
    id: calcComp
    CalcPanel {
      anchors.fill: parent
    }
  }

  Component {
    id: powerComp
    PowerMenu {
      anchors.fill: parent
    }
  }

  Component {
    id: wallpaperComp
    WallpaperMenu {
      anchors.fill: parent
    }
  }

  Component {
    id: launcherComp
    LauncherMenu {
      anchors.fill: parent
    }
  }

  Component {
    id: keybindsComp
    KeybindsCheatSheet {
      anchors.fill: parent
    }
  }
}
