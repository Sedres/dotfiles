pragma Singleton

import Quickshell
import Quickshell.Services.Notifications
import QtQuick

import qs.components.widgets
import qs.services

// Notificaciones del island (org.freedesktop.Notifications).
//  - `NotificationServer` de Quickshell registra el nombre D-Bus y dispara
//    la señal `notification()` con cada notificación nueva.
//  - El pill se transforma en un banner: la última notificación reemplaza
//    cualquier OSD (audio/brillo) y viceversa (mutuamente excluyentes).
//  - Auto-cierre: usa el `expireTimeout` de la app si viene (>0) o el default
//    `notifyDuration` de los settings; clic en el banner también la cierra.
//  - Con una superficie del island puesta (vista "hoy", lanzador, cualquiera de
//    los paneles o burbujas) el banner NO se lleva el pill: la notificación se
//    registra en el historial y lo abierto se queda (ver `onArrived`). En la
//    barra extendida, en cambio, el toast convive con la superficie abierta.
//
// Notas:
//  - No hace falta ningún daemon externo (mako/dunst/swaync): este servicio
//    ES el servidor de notificaciones de la sesión.
//  - Sin timers de sondeo: las apps empujan sus notificaciones por D-Bus.
Singleton {
  id: root

  // Urgencia (enum de Quickshell): 0 Low, 1 Normal, 2 Critical.
  readonly property int urgencyLow: 0
  readonly property int urgencyNormal: 1
  readonly property int urgencyCritical: 2

  // ── Servidor de notificaciones (D-Bus) ─────────────────────────────────────
  NotificationServer {
    id: server
    onNotification: notification => root.onArrived(notification)
  }

  // Contador de no leídas (para el badge del pill).
  property int unreadCount: 0

  // ── Estado del banner ──────────────────────────────────────────────────────
  property bool osdActive: false
  property QtObject current: null
  property int urgency: root.urgencyNormal

  // ── Interrupción por OSD en modo isla ──────────────────────────────────────
  // Si el OSD toma el pill mientras hay un banner, no se descarta la
  // notificación: se pausa y se reanuda al acabar el OSD.
  property bool interrupted: false
  property int interruptedRemaining: 0
  property string appName: ""
  property string appIcon: ""
  property string summary: ""
  property string body: ""

  // Icono como URL file:// cuando la app manda una imagen por ruta (la captura
  // de selección pasa el PNG guardado → el banner muestra la previsualización
  // en el icono circular). Nombres de icono (p. ej. "dialog-camera") → "".
  readonly property string appIconPath: root.appIcon.startsWith("file://") ? root.appIcon : root.appIcon.startsWith("/") ? "file://" + root.appIcon.replace(/ /g, "%20") : ""

  // Color de acento de la notificación: accent normal, rojo crítica,
  // tenue baja.
  readonly property color stripeColor: root.urgency === root.urgencyCritical ? Theme.danger : root.urgency === root.urgencyLow ? Qt.alpha(Settings.foreground, 0.35) : Settings.accent

  // Progreso de la cuenta atrás del anillo del icono (1 → 0 durante `displayMs()`).
  property real bannerProgress: 1

  // ── Historial (para la vista "hoy" del pill) ───────────────────────────────
  // Notificaciones recibidas durante la sesión, la más reciente primero, hasta
  // `historyMax`. Se rellena junto al banner; al llegar una nueva, la vista
  // "hoy" se recoge (lo último gana: el banner se lleva el pill) pero la
  // notificación queda en el historial.
  readonly property int historyMax: 30
  property ListModel history: ListModel {}

  // Historial agrupado para la vista "hoy": una entrada por app (la más
  // reciente primero) con su icono, el total de notificaciones y las filas
  // (con su índice en `history` para el deslizar-para-borrar). Se reconstruye
  // al cambiar el historial; el estado plegado de cada grupo se recuerda por
  // nombre de app aunque la lista se reconstruya.
  property ListModel groupedHistory: ListModel {}
  property var collapsedGroups: ({})

  Component.onCompleted: {
    root.history.countChanged.connect(root.rebuildGrouped);
    root.rebuildGrouped();
  }

  // Silencio: con `muted` las notificaciones llegan pero NO se muestran como
  // banner (el pill no hace morph) y no cierran el OSD/la vista "hoy"; solo
  // quedan registradas en el historial. Persistido en Settings.notifMuted.
  property bool muted: Settings.notifMuted

  // Reanuda un banner interrumpido por un OSD cuando todos se han ido.
  Connections {
    target: Audio
    function onOsdActiveChanged(): void {
      if (!Audio.osdActive) root.resumeIfInterrupted()
    }
  }
  Connections {
    target: Brightness
    function onOsdActiveChanged(): void {
      if (!Brightness.osdActive) root.resumeIfInterrupted()
    }
  }
  // ── Auto-cierre ────────────────────────────────────────────────────────────
  Delayer {
    id: hideTimer
    threshold: Settings.notifyDuration
    onDone: root.closeCurrent()
  }

  // Animación lineal del anillo: dura lo que vaya a durar el banner.
  NumberAnimation {
    id: progressAnim
    target: root
    property: "bannerProgress"
    from: 1
    to: 0
    running: false
    easing.type: Easing.Linear
  }

  function displayMs(): int {
    if (root.current && root.current.expireTimeout > 0) {
      // La app indica su propia duración; con tope por si manda algo absurdo.
      return Math.min(root.current.expireTimeout, 20000);
    }
    return Settings.notifyDuration;
  }

  // ── Entrada: llegó una notificación ────────────────────────────────────────
  function onArrived(n: var): void {
    // niri manda su propia confirmación de captura ("Screenshot captured") y la
    // shell la sustituye por la suya (con preview y texto en español), así que
    // se ignora por completo: ni banner ni historial (evita los duplicados).
    // Solo aplica a capturas: nunca filtra normalmente nada más que mande niri.
    if (n.appName === "niri" && n.summary.toLowerCase().indexOf("screenshot") === 0) {
      return;
    }

    // Contador de no leídas (badge del pill).
    root.unreadCount++

    // Silencio activado: sin banner ni morph, no se molesta a lo que esté
    // abierto (OSD, vista "hoy", etc.); solo queda en el historial.
    if (root.muted || Settings.presentationMode) {
      n.tracked = true;
      root.record(n);
      return;
    }

    // Con una superficie del island puesta (vista "hoy", lanzador, cualquiera de
    // sus paneles o burbujas) el banner NO se lleva el pill: la notificación se
    // registra en el historial —la vista "hoy" la enseña en vivo— y lo que está
    // abierto se queda. Antes el banner ganaba siempre y `Surfaces.closeAll()`
    // cerraba todo, que es justo lo que se quería evitar. Es el mismo trato que
    // el silencio (sin banner ni morph), pero condicionado a que haya algo
    // abierto: en reposo el banner sigue saliendo como siempre.
    //
    // En la barra EXTENDIDA la regla es la contraria: los toasts son
    // independientes de las superficies, así que la notificación se muestra
    // aunque haya un panel o un modal abierto. `dismissToasts()` retira el aviso
    // anterior (OSD o banner) SIN cerrar la superficie; abrir una superficie sí
    // descarta los toasts (Surfaces.open → supersede), como debe ser.
    if (!Settings.extendedBar) {
      if (Surfaces.active !== "") {
        n.tracked = true;
        root.record(n);
        return;
      }

      // Si había un banner interrumpido por un OSD, se descarta: el nuevo
      // aviso toma el pill.
      root.interrupted = false
      root.interruptedRemaining = 0

      // Lo último gana: el banner se lleva el pill. `Surfaces.supersede()`
      // descarta el banner anterior (vía `closeCurrent()`), los dos OSD y TODAS
      // las superficies, y el propio se enciende al final, nunca antes.
      Surfaces.supersede();
    }
    // En modo extendido los toasts se apilan: la notificación nueva no retira
    // las anteriores ni el OSD, solo se añade encima.

    root.current = n;
    root.urgency = n.urgency;
    root.appName = n.appName;
    root.appIcon = n.appIcon;
    root.summary = n.summary;
    root.body = n.body;

    // Se queda en el store del servidor (para un futuro centro de notificaciones).
    n.tracked = true;
    n.closed.connect(reason => root.onClosed(n));

    root.record(n);

    root.osdActive = true;
    hideTimer.threshold = root.displayMs();
    hideTimer.restart();

    // Cuenta atrás del anillo sincronizada con la duración del banner.
    progressAnim.stop();
    root.bannerProgress = 1;
    progressAnim.duration = root.displayMs();
    progressAnim.start();
  }

  // Añade una notificación al historial (más reciente primero, recortado a
  // `historyMax`). Usado por el banner y por los dos caminos sin banner: el modo
  // silencio y una notificación que llega con una superficie del island puesta.
  function record(n: var): void {
    root.history.insert(0, {
      time: Date.now(),
      appName: n.appName,
      appIcon: n.appIcon,
      summary: n.summary,
      body: n.body,
      urgency: n.urgency
    });
    while (root.history.count > root.historyMax) {
      root.history.remove(root.historyMax, root.history.count - root.historyMax);
    }
  }

  // ── Acciones (vista "hoy") ─────────────────────────────────────────────────
  // Alterna el silencio (persistido en settings.json) y guarda el estado.
  function toggleMuted(): void {
    Settings.set("notifMuted", !root.muted);
  }

  // Vacía el historial de la vista "hoy".
  function clearHistory(): void {
    root.history.clear();
    root.unreadCount = 0;
  }

  // ── Historial agrupado (vista "hoy") ───────────────────────────────────────
  // Agrupa `history` por app (la más reciente primero): una fila por app con
  // su icono, el total y las notificaciones con su índice real en `history`
  // (para el deslizar-para-borrar). El estado plegado se recuerda por nombre.
  function rebuildGrouped(): void {
    root.groupedHistory.clear();
    var order = [];
    var groups = {};
    for (var i = 0; i < root.history.count; i++) {
      var it = root.history.get(i);
      var key = it.appName.length > 0 ? it.appName : "(sin app)";
      if (groups[key] === undefined) {
        groups[key] = [];
        order.push(key);
      }
      groups[key].push({
        listIndex: i,
        time: it.time,
        summary: it.summary,
        body: it.body,
        urgency: it.urgency
      });
    }
    for (var g = 0; g < order.length; g++) {
      var name = order[g];
      var first = root.history.get(groups[name][0].listIndex);
      root.groupedHistory.append({
        appName: name,
        appIcon: first.appIcon,
        total: groups[name].length,
        collapsed: root.collapsedGroups[name] === true,
        itemsJson: JSON.stringify(groups[name])
      });
    }
  }

  // Pliega/despliega el grupo de una app y recuerda el estado.
  function toggleGroup(app: string): void {
    var newState = false;
    for (var i = 0; i < root.groupedHistory.count; i++) {
      if (root.groupedHistory.get(i).appName === app) {
        newState = !root.groupedHistory.get(i).collapsed;
        root.groupedHistory.setProperty(i, "collapsed", newState);
        break;
      }
    }
    root.collapsedGroups[app] = newState;
  }

  function onClosed(n: var): void {
    // La app la cerró (o expiró): si era la mostrada, se recoge el pill.
    if (root.current === n) {
      root.current = null;
      root.osdActive = false;
      root.interrupted = false;
      root.interruptedRemaining = 0;
      progressAnim.stop();
      root.bannerProgress = 1;
    }
  }

  // Cierra la notificación actual (dismiss → `closed`, o colapso directo).
  function closeCurrent(): void {
    if (!root.current) {
      root.osdActive = false;
      return;
    }
    var n = root.current;
    root.current = null;
    root.osdActive = false
    root.interrupted = false
    root.interruptedRemaining = 0
    // En la barra extendida la insignia sigue a los toasts activos, no al
    // historial: al cerrarse el aviso, el contador baja con él.
    if (Settings.extendedBar && root.unreadCount > 0)
      root.unreadCount--;
    progressAnim.stop();
    root.bannerProgress = 1;
    n.dismiss();
  }

  // Pausa el banner actual para que un OSD (volumen, brillo, bloqueos) pueda
  // tomar el pill sin perder la notificación. Solo tiene sentido en modo isla.
  function interrupt(): void {
    if (!root.osdActive || root.interrupted)
      return
    root.interruptedRemaining = Math.max(100, Math.round(root.displayMs() * root.bannerProgress))
    root.interrupted = true
    hideTimer.cancel()
    progressAnim.stop()
    root.osdActive = false
  }

  // Reanuda el banner pausado cuando todos los OSD se han ido.
  function resumeIfInterrupted(): void {
    if (!root.current) {
      root.interrupted = false;
      root.interruptedRemaining = 0;
      return;
    }
    if (!root.interrupted)
      return
    if (Audio.osdActive || Brightness.osdActive)
      return
    root.interrupted = false
    root.osdActive = true
    var remaining = root.interruptedRemaining > 0 ? root.interruptedRemaining : root.displayMs()
    root.interruptedRemaining = 0
    hideTimer.threshold = remaining
    hideTimer.restart()
    progressAnim.stop()
    root.bannerProgress = Math.max(0, Math.min(1, remaining / root.displayMs()))
    progressAnim.duration = remaining
    progressAnim.start()
  }
}
