import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

import qs.components.widgets
import qs.services

// El "dynamic island": píldora con la hora que se transforma (morph) en un
// OSD al cambiar volumen o brillo, en un banner de notificación, en el menú
// de energía (Mod+Shift+Q) o en el selector de fondos (Mod+Shift+W). Al
// expandirse crece desde el centro y deja ver el nivel con su barra, el
// contenido de la notificación, los botones de apagado o las miniaturas de
// los fondos; al cabo de su `Duration` ms vuelve a ser el pill.
Item {
  id: root

  // ── Modo BARRA (estilo extendido) ──────────────────────────────────────────
  // En extendido la barra y sus superficies viven en ExtendedBar /
  // ExtendedSurfaces, fuera de este ítem. La isla se queda montada pero
  // INERTE: con `barMode` todas sus banderas de superficie se apagan, sus
  // estados caen al pill y sus contenidos no se enseñan. También se oculta y
  // se desactiva desde IslandWindow, pero apagar las banderas aquí evita que
  // el motor de morphs se ponga en marcha mientras la barra es la que manda.
  //
  // No se usa `visible`/`enabled` para esto: esos los pone IslandWindow (la
  // isla sí se ve en el estilo isla). `barMode` es la parte del contrato que
  // le toca a este fichero.
  property bool barMode: false

  readonly property bool osd: !root.barMode
    && (Audio.osdActive || Brightness.osdActive || Notifications.osdActive)
  readonly property bool osdAudio: !root.barMode && Audio.osdActive
  readonly property bool notif: !root.barMode && Notifications.osdActive

  // ── Qué superficie está puesta ──────────────────────────────────────────────
  // La respuesta está en `Surfaces.active` (services/Surfaces.qml), que es una
  // única cadena y no un montón de banderas: la shell abre siempre UNA, y las
  // seis de abajo son seis formas de preguntar «¿es esta?». Antes cada una leía
  // su servicio por su cuenta y el island tenía que decidir con nueve `when` en
  // cruz cuál ganaba; como no eran todos los `when` igual de completos, con dos
  // superficies puestas a la vez (menú de energía y temporizador, por ejemplo) no
  // cumplía ninguno y la píldora se quedaba con las medidas del morph anterior.
  // Ahora, como mucho una de las seis puede ser verdadera, y de paso los
  // CONTENIDOS de abajo (que usan estas mismas banderas para `visible`) tampoco
  // pueden solaparse.
  // OJO, Y ESTO NO ES COSMÉTICO: estas seis banderas leen `Surfaces.active`
  // DIRECTAMENTE, y no `root.surface === "..."`. La diferencia es un salto de
  // binding, y ese salto era el bug que dejaba el lanzador en negro.
  //
  // El motor de estados de este fichero decide con `when` como
  // `!root.osd && !root.notif && !root.morphs` (pill) y
  // `root.launcher && !root.osd && !root.notif` (launcher). Con
  // `root.surface` por medio, la propagación va a dos fases: primero se
  // actualiza `morphs` (que cuelga de `Surfaces.morphs`) y después
  // `root.surface` → `root.launcher`. En el hueco, `morphs` ya vale `true`
  // (así que el `when` de `pill` es falso) pero `launcher` todavía vale `false`
  // (así que el `when` de `launcher` también es falso): NO hay ningún estado
  // activo. El motor entra entonces en el estado vacío `""`, y cuando
  // `launcher` llega a `true` la transición que corresponde es `""→launcher`,
  // que no está en la lista: la de `pill→launcher` no se busca siquiera.
  //
  // Lo que se veía: el island saltaba de 150×36 a 760×560 de golpe (los
  // `PropertyChanges` del estado SÍ se aplican, aunque la transición no corra)
  // y el contenido se quedaba en `opacity: 0` para siempre, porque el
  // `PropertyAction` que enciende `panelOpen` vive dentro de la transición. El
  // launcher se veía como un rectángulo negro.
  //
  // Con las seis leyendo `Surfaces.active` de golpe, todas cambian en la misma
  // fase y el hueco no existe. `surface` se sigue declarando (lo usan `visible`
  // y `onLauncherChanged` más abajo), pero ya no es el padre de nada.
  readonly property string surface: Surfaces.active
  readonly property bool morphs: !root.barMode && Surfaces.morphs
  readonly property bool power: !root.barMode && Surfaces.active === "power"
  readonly property bool wallpaper: !root.barMode && Surfaces.active === "wallpaper"
  readonly property bool launcher: !root.barMode && Surfaces.active === "launcher"
  // ── La PUERTA de la auto-ocultación ────────────────────────────────────────
  // Con la píldora escondida (ajuste de auto-ocultado), abrir CUALQUIER cosa que
  // cambie las medidas del pill —una superficie, el OSD o el banner— espera a
  // que la píldora acabe de SALIR para transformarse: primero se ve el pill
  // emerger entero (la animación de `autoHideOffset`) y solo después ocurre el
  // morph. `door` es ese cruce del offset: lo mueve el Behavior de
  // IslandWindow, así que es falso mientras la capa sube y verdadero con la
  // píldora ya a la vista. El offset anima hasta 0, así que cruza −1 en el
  // último tramo: cuando la puerta abre, la píldora está a la vista del todo.
  // Sin auto-ocultado vale `true` siempre y no hay nada que esperar.
  //
  // Esto NO es una bandera que se guarde: la leen los `when` de los `states`
  // (todos los estados de morph la llevan) y la visibilidad/opacidad de los
  // contenidos. Mientras está cerrada, ningún estado de morph cumple y el que
  // gana es `pill` (el que emerge); al abrirse, el transformado arranca justo
  // entonces, que es justo lo que se quiere.
  readonly property bool door: root.autoHideOffset > -1
  // Lanzador «de verdad»: con la pill a la vista (la misma puerta que todo lo
  // demás). Si venía escondida, esto no se enciende hasta que la capa termina
  // de mostrarla, y hasta entonces el estado sigue siendo `pill`: así la
  // transición pill → launcher sale del pill ya puesto y el «emerge y se parte»
  // se ve entero.
  readonly property bool launcherMorph: root.launcher && root.door
  readonly property bool clipboard: !root.barMode && Surfaces.active === "clipboard"
  readonly property bool emoji: !root.barMode && Surfaces.active === "emoji"
  readonly property bool calc: !root.barMode && Surfaces.active === "calc"
  // Vista "hoy" (clic en el pill con nada abierto): fecha + notificaciones.
  readonly property bool today: !root.barMode && Surfaces.active === "today"
  // Temporizador/cronómetro: el pill se transforma en su panel de CONFIGURACIÓN
  // (services/Chrono.configOpen) o, con una cuenta ya en marcha, en el de
  // CONTROL (Chrono.expanded). Los dos son el MISMO estado y las mismas medidas,
  // igual que en el grabador, así que Mod+Shift+T abre uno u otro sin que el
  // pill se mueva: se cambia el contenido. La cuenta, en cambio, no cabe en un
  // panel: vive en la cara del pill de más abajo, como la grabación.
  readonly property bool timer: !root.barMode && Surfaces.active === "chrono"
  // Grabador de pantalla: el pill se transforma en su panel de CONFIGURACIÓN
  // (services/Record.menuOpen) o, con una grabación ya en marcha, en el de
  // CONTROL (Record.expanded). Los dos son el MISMO estado y las mismas medidas,
  // así que aquí solo se necesita un booleano: el pill no se mueve al pasar de
  // uno a otro, se cambia el contenido. La cuenta, en cambio, no cabe en un
  // panel: vive en una CARA del pill (abajo), y no aquí dentro.
  readonly property bool record: !root.barMode && Surfaces.active === "record"
  readonly property bool keybinds: !root.barMode && Surfaces.active === "keybinds"
  readonly property bool system: !root.barMode && Surfaces.active === "system"
  // Si el estado "record" está REALMENTE ganando. La notificación
  // le gana a todos los demás estados sin excepciones, así que con el panel
  // del grabador abierto y llegando el aviso de "grabación guardada" el pill
  // se ponía el banner sin que el panel se quitara de en medio: los dos
  // textos caían uno sobre otro. No es un fallo del morph (la transición
  // record↔notif existe y es correcta), sino que los contenidos se visibilidad
  // con `root.record` a secas en vez de con la MISMA condición con la que el
  // estado compite. Con esto, al morphificar se recorta el panel y entra el
  // banner como en cualquier otro cambio de estado, y al bajarse el aviso el
  // panel vuelve.
  readonly property bool recShown: root.record && !root.osd && !root.notif
  // El aviso de espacios compite como el OSD: con la PUERTA y en exclusiva con
  // superficies, OSD y banner. Es LA MISMA condición con la que se visibilidad
  // su contenido (abajo) y con la que gana su estado: la lección de `recShown`,
  // que el contenido no quede encendido en un morph ajeno.
  readonly property bool wsIndicator: !root.barMode && !root.flat && root.wsOn && root.door && !root.osd
    && !root.notif && !root.power && !root.wallpaper && !root.launcherMorph
    && !root.clipboard && !root.emoji && !root.calc && !root.today && !root.timer && !root.record && !root.keybinds && !root.system
  // ── Las tres caras del pill ────────────────────────────────────────────────
  // Hora, grabación y temporizador: UNA sola a la vez, y la elección es de
  // `Faces` (services/Faces.qml) porque es de las tres —la rueda las anda por una
  // línea, en el sentido del gesto, y solo pasan las que existen—. Aquí no hay
  // nada que decidir, solo leer: `shown` ya viene con el ✓ del grabador metido
  // dentro, que es un caso en que su cara existe con la grabación ya apagada.
  //
  // Que sean excluyentes y no las dos a la vez es una decisión, no una
  // comodidad: dos cuentas dentro del pill obligarían a que el ancho creciese —
  //los dígitos cambian de ancho y el del texto depende de la altura del island,
  // así que saldría de MEDIRLAS y no de una constante— y a repartir las dos por
  // el centro a mano. Con un ciclo de tres no hace falta nada de eso: el pill en
  // reposo sigue midiendo lo mismo de siempre.
  readonly property bool faceRec: Faces.shown === 1
  readonly property bool faceTime: Faces.shown === 2
  readonly property bool faceOn: root.faceRec || root.faceTime
  // El lanzador (Mod+Space) vive en el centro inferior; el resto, arriba.
  // `descend` baja la ventana del island abajo del todo (la animación lo
  // activa cuando las mitades inician el descenso por los bordes); `yAnimated`
  // deja que el Behavior suavice la y — true durante el descenso y al cerrar,
  // false mientras el panel se expande, cuando la y debe seguir exactamente a
  // la altura para que el launcher crezca hacia arriba desde el borde inferior.
  property bool descend: false
  property bool yAnimated: false
  // Contenido del lanzador (buscador + rejilla) con tamaño FIJO que la cápsula
  // revela al crecer: la rejilla se laya una sola vez y no se re-fluye cada
  // frame durante la expansión/contracción (fluidez). `panelOpen` se enciende
  // justo cuando el panel empieza a crecer (transición pill→launcher) para que
  // el contenido solo aparezca entonces, no durante el vuelo de las mitades.
  property bool panelOpen: false
  readonly property int osdLevel: Audio.osdActive ? Audio.osdLevel : Brightness.osdLevel

  // Offset del auto-ocultado de la capa (lo escribe IslandWindow): 0 con la pill
  // a la vista, negativo mientras está escondida. De aquí sale `root.door` (ver
  // arriba), la PUERTA que retrasa CUALQUIER morph (superficie, OSD o banner)
  // hasta que la píldora acabe de aparecer: si venía escondida, el estado se
  // queda en `pill` mientras emerge (offset → 0) y solo entonces cambia, de modo
  // que la aparición se ve entera en vez de pisarse con la transformación. Con
  // la pill a la vista vale 0 y la puerta no retiene nada.
  property real autoHideOffset: 0

  // Apertura del lanzador en cuatro actos (ver transición pill → launcher):
  // el pill se parte en dos mitades (splitOffset es el avance 0→1 de cada
  // mitad hacia SU borde de pantalla), bajan por los bordes hasta abajo del
  // todo y al reunirse se expande el panel desde abajo hacia arriba mientras
  // las mitades se desvanecen (splitOpacity 1→0). La cápsula se retira durante
  // el viaje y reaparece al expandir el panel.
  property real splitOffset: 0
  property real splitOpacity: 0
  // Distancia que recorre cada mitad hasta quedarse en su borde: ancho de
  // ventana menos el ancho del pill, a la mitad (en coordenadas del island).
  readonly property real splitTravel: root.parent
    ? Math.max(1, (root.parent.width - Settings.surfaceSizes.collapsed.width) / 2)
    : 300
  // Al cerrar (por cualquier vía) las mitades vuelven a su sitio y quedan
  // ocultas, la cápsula reaparece y el island sube: la próxima apertura
  // repite el recorrido desde cero.
  //
  // OJO, aquí NO se toca ni `splitOffset`, ni `splitOpacity`, ni
  // `capsule.opacity`: son exactamente las propiedades que la transición de
  // cierre anima, y escribirlas a mano desde aquí les ROBA el control a la
  // animación. En QML, en cuanto un `PropertyAction`/`NumberAnimation` tiene una
  // propiedad entre manos, cualquier asignación por JavaScript la deja fija y
  // mata el resto de la transición: por eso el cierre se veía como un salto
  // (la cápsula volvía a opacidad 1 en el primer fotograma y las mitades no
  // llegaban a salir nunca). Cada transición de salida de "launcher" deja ya
  // las tres donde tienen que acabar, así que no hace falta limpiarlas aquí.
  //
  // Lo que sí queda es el `descend`, y solo en el caso de relevo: si otra
  // superficie toma el puesto (lo último gana), su transición ya pone
  // `descend = false`; el `Qt.callLater` de aquí es el seguro para cuando el
  // relevo es a una superficie que no hace morph (osd, banner) y su transición no
  // toca la y.
  onLauncherChanged: {
    if (!root.launcher
        && (root.osd || root.notif || root.power || root.wallpaper || root.timer)) {
      root.yAnimated = true
      Qt.callLater(function() {
        if (!root.launcher) root.descend = false
      })
    }
  }

  // Al alternar el tipo de OSD (audio ↔ brillo) el contenido cambia al
  // instante; los cambios dentro del mismo tipo siguen animándose suave.
  property bool snapContent: false
  onOsdIconKindChanged: {
    root.snapContent = true
    Qt.callLater(function() { root.snapContent = false })
  }
  // `appIconMask` vive dentro de NotificationToast; no hay que repintarlo aquí
  // porque su `onPaint` solo depende del fondo, que ya reacciona por su cuenta.

  // ── Aviso de espacios de trabajo (niri) ─────────────────────────────────────
  // El indicador de dónde estás vive DENTRO del pill y es TRANSITORIO: aparece
  // al cambiar de workspace o al cambiar la ventana seleccionada (ver
  // WorkspaceOverview) y se retira solo con su reloj, como el OSD.
  //
  // ── De dónde sale el disparo ────────────────────────────────────────────────
  // No es un evento crudo de niri: `WorkspaceActivated` trae solo `{id,
  // focused}` y el mapeo id→output va un par de ms por detrás, así que derivar
  // el cambio desde aquí evita adivinar y de paso el parpadeo de arranque: la
  // primera vez que la lista llega (`_wsReady` en falso) no avisa, solo se
  // queda con lo que había. Como el island es una ventana por pantalla, cada
  // una solo ve el cambio del espacio activo en SU output.
  //
  // La firma es `idx:ventanaSeleccionada` y NO solo el índice: el aviso enseña
  // «qué hay en cada espacio y qué toca ahora», así que cambiar la selección
  // dentro del MISMO workspace (Alt+Tab, abrir una app, cerrar la que estaba
  // seleccionada) también tiene algo que enseñar y también dispara. Un cambio de
  // título o de ventanas AÑADIDAS sin tocar la selección no molesta.
  property string outputName: ""

  readonly property string wsAccent: root._wsAccent()
  function _wsAccent(): string {
    var items = Workspaces.forOutput(root.outputName)
    for (var i = 0; i < items.length; i++) {
      if (items[i].active) return String(items[i].idx) + ":" + String(items[i].activeWinId)
    }
    return ""
  }

  property string _wsLast: ""
  property bool _wsReady: false
  property bool wsOn: false
  onWsAccentChanged: {
    var a = root.wsAccent
    if (a === "") return
    if (!root._wsReady) {
      root._wsReady = true
      root._wsLast = a
      return
    }
    if (a !== root._wsLast) {
      root._wsLast = a
      root.wsFlash()
    }
  }
  function wsFlash(): void {
    // En la barra extendida los espacios están SIEMPRE a la vista: el aviso
    // transitorio sobra y, además, encenderlo apagaría la barra un momento en
    // cada cambio de workspace.
    if (Settings.shellStyle === "extended") return
    var n = Workspaces.forOutput(root.outputName).length
    if (Settings.islandWorkspaces === "off") return
    if (Settings.islandWorkspaces === "auto" && n <= 1) return
    root.wsOn = true
    wsTimer.restart()
    // El ping de la selección: el flash existe porque algo cambió, que la franja
    // recién encendida cante un «aquí estoy» (ver WorkspaceOverview.pulse).
    wsMap.pulse()
  }
  function wsOff(): void {
    wsTimer.stop()
    root.wsOn = false
  }

  Timer {
    id: wsTimer
    interval: Settings.islandWorkspacesDuration
    onTriggered: root.wsOff()
  }

  // A una superficie abierta se la lleva el aviso: es un cambio viejo que ya no
  // toca, y abrir algo encima debe dejar el pill con lo abierto y sin un aviso
  // «por detrás» que reapareciera al cerrarlo si el reloj aún corría.
  Connections {
    target: Surfaces
    function onActiveChanged(): void {
      if (Surfaces.active !== "") root.wsOff()
    }
  }

  // El ancho del aviso: los 28 de columna y los 6 de hueco son los mismos que
  // usa WorkspaceOverview, y el 24 los márgenes laterales del contenido. Mínimo
  // el ancho de reposo: un aviso más estrecho que el pill se leería como un
  // pill equivocado.
  readonly property real wsWidth: {
    var n = Workspaces.forOutput(root.outputName).length
    if (n <= 0) return Settings.surfaceSizes.collapsed.width
    return Math.max(Settings.surfaceSizes.collapsed.width, n * 28 + (n - 1) * 6 + 24)
  }

  // ── Teclado de la vista "hoy" ─────────────────────────────────────────────
  // El island tiene el foco de teclado mientras Today.active (ver
  // IslandWindow), así que aquí se atienden todas las teclas: Escape recoge por
  // capas (formulario → gestor → previsualización → vista) y el resto mueve el
  // día que marca el carrusel. Sin QML Shortcut: su destructor segfaulta en el
  // teardown de Qt 6.11 (QShortcutMap al cerrar la shell); el foco + Keys es el
  // patrón ya usado en la captura de pantalla.
  focus: root.today
  Keys.onEscapePressed: (e) => {
    if (root.system) { e.accepted = true; SystemUsage.close(); return }
    if (!root.today) return
    e.accepted = true
    if (Today.editorOpen) Today.closeEditor()
    else if (Today.dayExpanded) Today.closeDay()
    else if (Today.dayPreview) Today.closePreview()
    else Today.close()
  }
  Keys.onPressed: (e) => {
    if (!root.today) return
    // Con el formulario abierto solo Escape y Enter tienen sentido: las flechas
    // mueverían el día por detrás del formulario, que es lo que se está
    // rellenando.
    if (Today.editorOpen) return
    // Las flechas recorren el carrusel: ←/→ un día, ↑/↓ una semana. Como el
    // carrusel se mueve a Today.selectedDate, la rueda y el teclado son el
    // mismo gesto sobre el mismo estado.
    if (e.key === Qt.Key_Left) { Today.selectOffset(-1); e.accepted = true }
    else if (e.key === Qt.Key_Right) { Today.selectOffset(1); e.accepted = true }
    else if (e.key === Qt.Key_Up) { Today.selectOffset(-7); e.accepted = true }
    else if (e.key === Qt.Key_Down) { Today.selectOffset(7); e.accepted = true }
    else if (e.key === Qt.Key_PageUp) { Today.prevMonth(); e.accepted = true }
    else if (e.key === Qt.Key_PageDown) { Today.nextMonth(); e.accepted = true }
    else if (e.key === Qt.Key_Home) { Today.goToday(); e.accepted = true }
    // La barra espaciadora abre/recoge la previsualización del día (lo mismo que
    // el clic en el cuadro del carrusel), como en un calendario de escritorio.
    // Enter es para crear: abre el gestor con el formulario puesto.
    else if (e.key === Qt.Key_Space) { Today.togglePreview(); e.accepted = true }
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
      Today.openNew()
      e.accepted = true
    }
    else if (e.key === Qt.Key_N) { Today.openNew(); e.accepted = true }
    else if (e.key === Qt.Key_T) { Today.goToday(); e.accepted = true }
  }
  readonly property string osdIconKind: Audio.osdActive
    ? (Audio.osdMuted || Audio.osdLevel <= 0 ? "muted" : "volume")
    : "brightness"
  readonly property color osdColor: Audio.osdActive && (Audio.osdMuted || Audio.osdLevel <= 0)
    ? Theme.danger
    : Settings.accent

  width: Settings.surfaceSizes.collapsed.width
  height: Settings.surfaceSizes.collapsed.height

  // ¿El ratón está encima del island? Lo leen las burbujas laterales en su
  // modo "Con el ratón" (Settings.islandStatusBubbles / islandMediaBubbles).
  // Es un HoverHandler y no el MouseArea del clic del pill porque aquel solo
  // está activo en el estado "pill" sin panel: aquí tiene que valer también
  // con la vista de hoy o un panel abierto, que es lo que sujeta el descubrir
  // las burbujas al pasar por encima.
  readonly property bool pointerOver: pointerHover.hovered
  HoverHandler { id: pointerHover }

  // La barra EXTENDIDA dibuja su propio fondo por detrás (ExtendedBar): con
  // `flat` la cápsula del island se vuelve transparente y sin borde, para que
  // solo se vea su contenido (la hora) flotando sobre la barra. Lo enciende
  // IslandWindow mientras la barra está puesta; en cuanto se abre una
  // superficie que hace morph se apaga y la cápsula vuelve, porque ahí el
  // island recupera su forma normal.
  property bool flat: false

  // Crecimiento SUAVE dentro del estado "hoy". La altura de la vista es
  // Today.openHeight y solo cambia al desplegar el gestor (288 px) o la
  // previsualización (lo que crece el cuadro del día), así que estos Behaviors
  // solo animan eso: el resto —carrusel, reloj, historial— se queda quieto.
  // El ancho en reposo NO necesita nada: con las caras en ciclo el pill en
  // reposo mide siempre lo mismo (150 de serie, o lo que ponga el ajuste).
  // El alto se anima en los dos estados que lo cambian de verdad: «hoy», que
  // crece al abrir el gestor, y el OSD, que pasa de los 36 del pill en reposo a
  // los 54 del aviso. Con el OSD fuera del `enabled` ese segundo cambio era un
  // salto seco en mitad de un aviso.
  Behavior on height {
    enabled: root.today || root.osd
    NumberAnimation { duration: Theme.durMedium2; easing.type: Easing.OutCubic }
  }

  // ── Cápsula ────────────────────────────────────────────────────────────────
  //
  // Radio de la cápsula: el pill y el OSD usan el radio estándar; la notificación
  // (banner que crece dentro del pill) uno más generoso. Vive en el item raíz y se
  // lee siempre como `root.capsuleRadius`: estando declarado DENTRO de la cámara
  // `capsule` la referencia `root.` apuntaba al item raíz, no a la cámara, así que
  // la radio salía `undefined` y las esquinas que se fijaban por defecto quedaban
  // sin redondear: en pill la cápsula se veía cuadrada y en notch (radio 0 en las
  // esquinas de arriba) las de abajo nunca se redondeaban → ni modo notch ni pill,
  // y encima se quedaba cuadrado.
  readonly property int capsuleRadius: root.door && (root.notif || root.power || root.wallpaper || root.launcherMorph || root.clipboard || root.emoji || root.calc || root.timer || root.record)
    ? Settings.islandNotifRadius : Settings.islandRadius

  // Path Bézier de la silueta del notch (copa/gota): borde superior plano (la
  // copa se pega al borde superior) y fondo redondeado en el tramo inferior,
  // estrechándose hacia abajo como una gota. Se dibuja con curvas Bézier
  // (Shape + ShapePath + PathSvg) al estilo del Convex del repo Minflair, que
  // es la referencia de forma «orgánica» de esta shell.
  function islandNotchPath(w: real, h: real): string {
    if (w <= 0 || h <= 0) return ""
    const r = Math.min(capsuleRadius, h / 2)
    const k = r * 0.5523
    const W = w
    const H = h
    // Gota: `a` estrecha el fondo respecto del borde superior (el cuerpo se
    // estrecha hacia abajo). 0 = copa plana, >0 = gota que se afina hacia abajo.
    const a = Math.min(10, W * 0.06)
    const Wr = W - a
    return [
      "M 0 0",
      "L " + W + " 0",
      "L " + Wr + " " + (H - r),
      "C " + Wr + " " + (H - k) + " " + (Wr - k) + " " + H + " " + (Wr - r) + " " + H,
      "L " + (a + r) + " " + H,
      "C " + (a + k) + " " + H + " " + a + " " + (H - k) + " " + a + " " + (H - r),
      "Z"
    ].join(" ")
  }

  Rectangle {
    id: capsule
    anchors.fill: parent
    topLeftRadius: Settings.islandShape === "notch" ? 0 : root.capsuleRadius
    topRightRadius: Settings.islandShape === "notch" ? 0 : root.capsuleRadius
    bottomLeftRadius: root.capsuleRadius
    bottomRightRadius: root.capsuleRadius
    color: root.flat ? "transparent" : Settings.background
    // En notch la silueta la pinta el Shape de abajo (path Bézier al estilo
    // Convex del repo minflair); el borde pasa a su stroke y aquí queda neutro.
    border.color: root.flat || Settings.islandShape === "notch"
      ? "transparent"
      : (Notifications.unreadCount > 0 ? Settings.accent : Theme.silhouette(Settings.foreground))
    border.width: root.flat || Settings.islandShape === "notch" ? 0
      : (Notifications.unreadCount > 0 ? 2 : 1)
    clip: true
    // El contenido de cada morph se recorta a la cápsula (clip: true).
    Behavior on topLeftRadius {
      NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic }
    }
    Behavior on topRightRadius {
      NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic }
    }
    Behavior on bottomLeftRadius {
      NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic }
    }
    Behavior on bottomRightRadius {
      NumberAnimation { duration: Settings.osdMorphDuration; easing.type: Easing.OutCubic }
    }

    // ── Silueta del notch: path Bézier al estilo Convex del repo minflair ───
    // La copa se dibuja con Shape + ShapePath + PathSvg (igual que el Convex:
    // «organic curved frames») y no con radios de esquina. Mientras el shape sea
    // notch, el borde lo lleva este stroke y el fondo el fill; el Rectangle queda
    // neutro en el borde (ver arriba) y solo aporta fondo y clip.
    Shape {
      id: notchSilhouette
      anchors.fill: parent
      visible: Settings.islandShape === "notch"
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        fillColor: root.flat ? "transparent" : Settings.background
        strokeWidth: root.flat ? 0 : (Notifications.unreadCount > 0 ? 2 : 1)
        strokeColor: root.flat ? "transparent"
          : (Notifications.unreadCount > 0 ? Settings.accent : Theme.silhouette(Settings.foreground))
        PathSvg {
          path: root.islandNotchPath(capsule.width, capsule.height)
        }
      }
    }

    // ── Estado pill: las DOS caras (la hora y la grabación) ──────────────────
    // Las dos están ancladas al alto del pill (centro en reposo) y NO se mueven
    // al expandir la vista "hoy": quedan como cabecera fija con el carrusel y el
    // historial debajo. Ambas se apagan durante OSD/menús/lanzador/paneles.
    //
    // El grupo es el que se apaga y se encoge, no cada cara: así el desvanecido
    // es el del bloque entero y las dos caras no pueden verse a la vez durante el
    // cambio. La caja mide lo que el pill mide en reposo, que es justo la banda
    // en la que vive la cabecera cuando el pill crece. Las caras solo se apagan
    // cuando una superficie (o el OSD/banner) está REALMENTE puesta —el `door` de
    // por medio—, no antes: al abrir con la pill escondida la píldora emerge con
    // su hora puesta y las caras no se apagan hasta que el morph empieza (ver la
    // PUERTA arriba y en los `states`).
    FaceBox {
      island: root
    }

    // Clic en el pill (estado pill): abre la vista "hoy". Solo cuando no hay
    // nada abierto para que no se pisen estados.
    // El temporizador NO se abre aquí: el botón derecho sobre el reloj se
    // quitó porque no lo dispara nadie a propósito, solo por inercia al hacer
    // clic con la derecha en cualquier parte de la pantalla. Se abre con
    // Mod+Shift+T, que con una cuenta en marcha abre su panel de control. Lo
    // mismo que la grabación: la cara es un DISPLAY, no un mando, y el mando
    // es el atajo.
    MouseArea {
      id: pillClick
      anchors.fill: parent
      enabled: root.state === "pill" && !Panel.expanded
      cursorShape: Qt.PointingHandCursor
      // Abrir el pill es mirar la hora, y mirarla es solo mientras se mira: la hora
      // la pone `Today.open()` como relevo sin reloj, y `Today.close()` lo deshace
      // al cerrarse el panel (ver `Faces.openHour`). Por eso aquí no hay nada más
      // que abrir: dejar la hora como elección —lo que hacía este clic con
      // `Faces.hour()`— clavaba el pill en el reloj, y con una grabación o una
      // cuenta en marcha lo que estaba pasando se quedaba detrás del reloj, que es
      // justo lo que se abre para mirar. El relevo en curso también se corta al
      // poner este, que si no un ✓ recién terminado se comería los segundos
      // siguientes.
      onClicked: Today.open()
      // El detector de gesto, en vez de contar eventos: con el touchpad un swipe
      // son treinta eventos y treinta pasos de cara seguidos se anulan entre
      // ellos, que es lo que pasaba («funciona, pero cuesta mucho acertar»). Con
      // el ratón no cambia nada: una muesca son 120 y el umbral son 120.
      WheelGesture { id: detentCara }

      // La rueda mueve la CARA del pill una posición por la línea de
      // services/Faces.qml: grabación → temporizador → hora, y solo pasan las
      // que existen. Va en el `onWheel` de este mismo MouseArea y no en un
      // WheelHandler aparte porque aquí no hay nada que compita por el gesto (el
      // WheelHandler lo pone DateWheel por su tarjeta y el historial, que sí
      // tienen zona donde displace). Se acepta tanto el vertical como el
      // horizontal, porque en el touchpad lo natural es el horizontal y en el
      // ratón el vertical.
      //
      // El signo del gesto es lo que decide el sentido (abajo o a la derecha,
      // delante; arriba o a la izquierda, atrás), y el `true` del `pulso` es el
      // mismo volteo que el del carrusel de días: en horizontal el `angleDelta`
      // llega con el signo cambiado, y lo que manda es a dónde va el dedo.
      onWheel: (wheel) => {
        // El pill es dueño de su rueda aunque el gesto no cuente: si no, el
        // evento seguiría subiendo y es este MouseArea quien tiene que decidir.
        wheel.accepted = true
        const d = detentCara.pulso(wheel, true)
        if (d !== 0)
          Faces.move(d)
      }
    }

    // ── Estado OSD: icono + barra gruesa + porcentaje (estilo Android) ─────
    OsdContent {
      island: root
      fadeDuration: Settings.osdMorphDuration
    }

    // ── Estado hoja de atajos (Super+K) ────────────────────────────────────
    MorphHost {
      anchors.fill: parent
      active: root.keybinds && root.door
      KeybindsCheatSheet {
        anchors.fill: parent
      }
    }

    // ── Estado monitor de recursos (Ctrl+Shift+Esc) ───────────────────────
    MorphHost {
      anchors.fill: parent
      active: root.system && root.door
      SystemMonitorPanel {
        anchors.fill: parent
      }
    }

    // ── Estado espacios: mini-mapa transitorio (al cambiar de workspace) ──
    // El contenido del aviso: la hilera de círculos de app. Se visibilidad con
    // `wsIndicator`, la MISMA condición con la que gana su estado, como
    // `recShown` (ver arriba), PERO no esclava: si `visible` siguiera a
    // `wsIndicator` al pie de la letra, el contenido se apagaría al instante
    // cuando el flash termina y el fundido de salida no se VERÍA (un item
    // invisible no se pinta aunque su opacidad baje). `visible: opacity > 0.02`
    // hace lo mismo en reposo (sin pintar, sin robar clics) pero deja que el
    // fundido ocurra de verdad: se oculta solo cuando ya es casi transparente.
    // Los márgenes verticales (4 arriba y abajo) dejan la hilera centrada en el
    // pill.
    //
    // El fundido no es instantáneo ni lineal: la opacidad espera un respiro de
    // 30 ms (deja que el morph del pill asome el hueco) y entra y sale con
    // OutCubic; la escala se recoge con OutCubic de 190 (de 1 a 0.95). La
    // secuencia de PauseAnimation en un `Behavior` se aplica a los DOS
    // sentidos: la salida también espera ese latido antes de fundir, que es
    // justo lo que sienta bien al recoger.
    Item {
      id: wsContent
      anchors.fill: parent
      visible: opacity > 0.02
      opacity: root.wsIndicator ? 1 : 0
      scale: root.wsIndicator ? 1 : 0.95
      Behavior on opacity {
        SequentialAnimation {
          PauseAnimation { duration: 30 }
          NumberAnimation { duration: Theme.durShort6; easing.type: Easing.OutCubic }
        }
      }
      Behavior on scale {
        NumberAnimation { duration: Theme.durShort7; easing.type: Easing.OutCubic }
      }

      WorkspaceOverview {
        id: wsMap
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        outputName: root.outputName
      }
    }

    // ── Estado notificación: icono redondo + anillo de cuenta atrás + ───────
    // título + body (clic cierra el banner; auto-cierre via hideTimer).
    //
    // El contenido vive en NotificationToast porque la barra extendida lo
    // reutiliza como toast suelto bajo el tray. Aquí solo se le pasa el estado
    // de la isla; la cápsula pone el fondo.
    NotificationToast {
      shown: root.notif && root.door
      fadeDuration: Settings.osdMorphDuration
    }

    // ── Estado "hoy": reloj fijo + carrusel + banda de eventos + historial ──
    // Al hacer clic en el pill (con nada abierto). Clic en el reloj (o banda
    // superior) recoge la vista; clic fuera (PanelCatcher) y Escape también.
    TodayContent {
      island: root
    }

    // ── Estado temporizador: presets + ± + arrancar (Mod+Shift+T) ────────────
    // Tamaño FIJO y centrado (como el lanzador y el selector de fondos): el
    // contenido se lay una sola vez y la cápsula lo va revelando al crecer, sin
    // re-layout por frame. Las teclas las lleva ChronoPanel (foco + Keys).
    ChronoHost {
      island: root
    }


    // ── Estado temporizador: la cuenta, el Delay y pausar/cancelar ──────────
    // El otro contenido del MISMO estado, y a propósito no un estado aparte:
    // Mod+Shift+T abre este o el de arriba según haya cuenta en marcha o no, y
    // el pill no se mueve al pasar de uno a otro. Es el caso exacto del
    // grabador (RecordPanel y RecordOptions), que también se configura y se
    // controla en el mismo sitio: coincidían en medida y ya no —el grabador
    // creció a 380×230 para poder nombrar sus ajustes—, pero cada estado lee su
    // clave y el pill no salta de uno a otro.
    ChronoOptionsHost {
      island: root
    }


    // ── Estado grabador: modo + fotogramas + grabar (Mod+Shift+R) ────────────
    // Tamaño FIJO y centrado, igual que el panel del temporizador que tiene
    // justo al lado: el contenido se laya una sola vez y la cápsula lo va
    // revelando al crecer, sin re-layout por frame. Las teclas las lleva
    // RecordPanel (foco + Keys).
    RecordHost {
      island: root
    }


    // ── Estado grabador: la cuenta, el fichero y pausar/parar ───────────────
    // El otro contenido del MISMO estado y las mismas medidas, y a propósito no
    // un estado aparte: Mod+Shift+R abre este o el de arriba según haya grabación
    // en marcha, y con el pill en otro tamaño el atajo se leería como dos cosas
    // distintas cuando son la misma con distinto contenido. Se recorta el de
    // arriba y entra este (los dos `visible` son excluyentes: los servicios se
    // cierran entre sí con "lo último gana"). Los dos se visibilidad con
    // `recShown` y no con `root.record` para que, si llega un aviso, se recorten
    // con el morph en vez de quedar superpuestos al banner. Las teclas las lleva
    // RecordOptions (foco + Keys).
    RecordOptionsHost {
      island: root
    }


    // ── Estado menú de energía: fila de botones (Apagar/Reiniciar/…) ────────
    PowerHost {
      island: root
    }


    // ── Estado selector de fondos: miniaturas (Mod+Shift+W) ─────────────────
    WallpaperHost {
      island: root
    }


    // ── Estado lanzador: buscador + rejilla de apps (Mod+Space) ─────────────
    // Tamaño FIJO (no `anchors.fill`): la rejilla se laya una única vez y
    // la cápsula (clip) la va revelando mientras el panel crece — sin
    // re-layout por frame, la expansión/contracción es fluida. Opacidad
    // ligada a `panelOpen`: el contenido solo aparece cuando el panel ya
    // está creciendo/cerrado, no durante el vuelo de las mitades.
    //
    // Anclado al CENTRO INFERIOR y no al centro: el panel crece desde el borde
    // inferior de la pantalla (la y de la ventana sigue a la altura, sin
    // Behavior), así que el centro del island SUBE mientras crece. Con
    // `anchors.centerIn` el contenido se deslizaba ~305×262 px durante la
    // expansión (de (-305,-262) a (0,0) en coordenadas de la cápsula): el
    // usuario veía un trozo del medio de la lista que se deslizaba hasta
    // abajo-derecha, y el buscador entraba deslizándose desde arriba-izquierda.
    // Anclado abajo, el contenido se queda quieto y es la cápsula la que lo
    // revela de abajo hacia arriba — que es lo que dice el comentario de
    // arriba. `transformOrigin: Bottom` para que el `scale` de 0.94→1 crezca
    // desde la base en vez de desde el centro (que movería el borde anclado).
    LauncherHost {
      island: root
    }

    // ── Estado portapapeles: historial (Mod+V) ───────────────────────────────
    // Morph EN EL SITIO, como el selector de fondos o el temporizador: el pill
    // crece donde está y el contenido lo rellena (`anchors.fill`), a diferencia
    // del lanzador, que baja al centro inferior y por eso usa tamaño fijo +
    // `panelOpen`. Opacidad ligada solo al estado, igual que wallpaperContent.
    ClipboardHost {
      island: root
    }


    // ── Estado emojis: selector (Mod+.) ──────────────────────────────────────
    // Igual que el portapapeles: morph en el sitio, contenido que rellena.
    EmojiHost {
      island: root
    }


    // ── Estado calculadora: teclado (Mod+Shift+C) ──────────────────────────
    // Igual que el portapapeles: morph en el sitio, contenido que rellena.
    CalcHost {
      island: root
    }


  }

  // ── Mitades del "split" del lanzador ───────────────────────────────────────
  // Dos chips idénticos a las mitades del pill. Al abrir, `splitOffset` separa
  // cada mitad hasta SU borde de pantalla (izquierda/derecha), bajan al centro
  // inferior montadas en la y de la ventana y al reunirse se desvanecen
  // (splitOpacity) mientras el panel se expande. Van por encima de la cápsula
  // para que la travesía se vea real; en reposo están ocultas (opacity 0).
  Rectangle {
    id: splitLeft
    width: Settings.surfaceSizes.collapsed.width / 2
    height: Settings.surfaceSizes.collapsed.height
    radius: Settings.islandRadius
    color: Settings.background
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
    x: root.width / 2 - width - root.splitOffset * root.splitTravel
    y: (root.height - height) / 2
    opacity: root.splitOpacity
  }
  Rectangle {
    id: splitRight
    width: Settings.surfaceSizes.collapsed.width / 2
    height: Settings.surfaceSizes.collapsed.height
    radius: Settings.islandRadius
    color: Settings.background
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
    x: root.width / 2 + root.splitOffset * root.splitTravel
    y: (root.height - height) / 2
    opacity: root.splitOpacity
  }

  // ── Morph: pill ⇄ superficie ⇄ OSD ⇄ notificación ──────────────────────────
  //
  // LAS EXCLUYENTES, Y POR QUÉ AQUÍ NO HAY NADA QUE EXCLUIR: hay seis superficies
  // que se relevan en el MISMO pill —hoy, energía, fondos, lanzador, temporizador
  // y grabador— y solo puede haber una. La exclusividad la garantiza
  // `Surfaces.active` (services/Surfaces.qml), que devuelve UNA sola y por
  // construcción: de ahí salen `root.today`, `root.power`… y `root.morphs`, y como
  // a lo sumo una de las seis es verdadera, estos `when` son excluyentes entre sí
  // sin que ninguno tenga que negar a los demás.
  //
  // Antes cada `when` negaba a los otros a mano y se colaban: `power` no negaba a
  // `today` ni a `launcher`, y `wallpaper`/`launcher`/`timer` tampoco a `today`.
  // Con dos puestas a la vez, o no cumplía ninguno —menú de energía y temporizador,
  // por ejemplo, y la píldora se quedaba con las medidas del morph anterior
  // («se queda pillado»)—, o cumplían dos y los dos contenidos caían uno sobre
  // otro. Y la otra mitad del problema era de los `open()`: cada servicio repetía
  // su lista de «lo que hay que cerrar» y se le olvidaba alguien (ver
  // services/Surfaces.qml, que tiene la tabla entera).
  //
  // El OSD y el banner no son superficies: están fuera de `Surfaces.active` y le
  // ganan a todos los estados de aquí, el banner por encima del OSD.
  //
  // Y el `when` de `pill` NO usa `!root.morphs`: usa las seis banderas una a una.
  // Es lo mismo escrito, pero no es lo mismo a la hora de evaluarse. `morphs`
  // llega de `Surfaces.morphs`, que es una propiedad DISTINTA de `Surfaces.active`
  // y por tanto se notifica en otra fase: al abrir, `launcher` se ponía true
  // mientras `morphs` seguía false (por eso esa vez funcionaba, con los dos `when`
  // ciertos a la vez), pero al CERRAR pasaba al revés, `launcher` se ponía false con
  // `morphs` todavía true y los dos `when` quedaban falsos a la vez: ningún estado
  // activo, el motor caía a `""` y la transición `launcher→pill` no se buscaba.
  // Con las seis banderas, todas leen de `Surfaces.active` y por tanto se
  // notifican juntas: siempre hay exactamente un estado.
  //
  // LA PUERTA (`root.door`): todos los estados de morph —superficies, OSD y
  // banner— llevan además `root.door` en su `when`, y el `pill` es el que gana
  // mientras la puerta está cerrada (`!root.door`). Con la píldora escondida y
  // abriendo cualquier cosa, `door` es falso al principio, así que ningún estado
  // de morph cuadra y el que corre es `pill`: la píldora emerge sin
  // transformarse. En cuanto el offset cruza −1 el estado entra y corre su
  // transición, ya con la píldora a la vista. Sin auto-ocultado `door` vale
  // siempre `true` y estos `when` son los de siempre.
  states: [
    State {
      name: "pill"
      // La PUERTA: con el pill escondido (`!root.door`) este estado gana
      // mientras la píldora emerge, aunque ya haya una superficie pedida. Con
      // la puerta abierta decide el resto de la expresión, como siempre.
      when: !root.door || (!root.wsOn && !root.osd && !root.notif && !root.power && !root.wallpaper
        && !root.launcherMorph && !root.clipboard && !root.emoji && !root.calc && !root.today && !root.timer && !root.record && !root.keybinds
        && !root.system)
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.collapsed.width
        height: Settings.surfaceSizes.collapsed.height
      }
    },
    // Aviso de espacios: transitorio y dentro del pill, como el OSD, pero sin
    // competir con él. `when` es `wsIndicator`, la misma lectura con la que se
    // visibilidad su contenido y con la que se apagan las caras: no puede
    // haber tres medidas del pill a la vez.
    //
    // El ALTO es el de REPOSO: cada círculo del aviso mide lo que el círculo
    // del pill (20 px, ver WorkspaceOverview) y el contador de ventanas va
    // dentro, en su anillo, así que la hilera cabe de sobra en el alto colapsado
    // y el aviso ya no agranda el pill ni hacia arriba ni hacia abajo. (Cuando
    // el contador colgaba DEBAJO del círculo sumaba alto y había que pedirle al
    // pill el alto del OSD.) Solo el ancho puede crecer, y solo con muchos
    // espacios (ver `wsWidth`).
    State {
      name: "workspaces"
      when: root.wsIndicator
      PropertyChanges {
        target: root
        width: root.wsWidth
        height: Settings.surfaceSizes.collapsed.height
      }
    },
    State {
      name: "today"
      when: root.today && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Today.todayWidth
        // Alto delegado a Today.openHeight, la fuente ÚNICA que también usa el
        // PanelCatcher para dibujar la silueta: silueta y píldora no pueden
        // desincronizarse. Solo varía al desplegar el gestor o la
        // previsualización, y siempre en la misma medida.
        height: Today.openHeight
      }
    },
    // Temporizador/cronómetro (Mod+Shift+T): config o control, el mismo
    // treatment que el grabador —los dos son un caso del mismo ("una cosa que se
    // configura aquí y se controla aquí")—, así que se sustituyen en el sitio sin
    // reflow. Su medida es la suya (320×172, la de antes de que el grabador
    // creciera a 380×230), y el ancho y el alto son FIJOS en ambos contenidos (a
    // diferencia de la vista "hoy", que crece al abrir el gestor): el panel no
    // cambia de alto en ningún momento, así que ni el morph ni el PanelCatcher
    // (que usa estas mismas medidas) tienen nada que sincronizar.
    State {
      name: "timer"
      when: root.timer && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.timer.width
        height: Settings.surfaceSizes.timer.height
      }
    },
    // Grabador (Mod+Shift+R): su panel de config o el de control, según haya
    // grabación en marcha o no. El `when` de aquí ES `recShown`, sin repetir la
    // condición: es la misma con la que se visibilidad su contenido, y por eso
    // el panel no puede quedar puesto en un morph en el que este estado ya ha
    // perdido.
    State {
      name: "record"
      when: root.recShown && root.door
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.record.width
        height: Settings.surfaceSizes.record.height
      }
    },
    State {
      name: "osd"
      when: root.osd && root.door && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.expanded.width
        // El suelo es lo que ocupa la barra (28) más el aire de los bordes (8
        // por lado). Por debajo de 44 la manija se saldría de la píldora; por
        // encima manda el ajuste, y el aire sobrante lo absorbía el grupo.
        height: Math.max(Settings.surfaceSizes.expanded.height, 44)
      }
    },
    State {
      name: "power"
      when: root.power && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.power.width
        height: Settings.surfaceSizes.power.height
      }
    },
    State {
      name: "wallpaper"
      when: root.wallpaper && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.wallpaper.width
        height: Settings.surfaceSizes.wallpaper.height
      }
    },
    State {
      name: "launcher"
      // La PUERTA: si la pill venía escondida, `launcherMorph` aún no está y el
      // estado sigue siendo `pill`; la capa termina de mostrar el pill y, al
      // cruzar el offset, entra este estado y corre su transición entera.
      when: root.launcherMorph && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.launcher.width
        height: Settings.surfaceSizes.launcher.height
      }
    },
    State {
      name: "clipboard"
      when: root.clipboard && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.clipboard.width
        height: Settings.surfaceSizes.clipboard.height
      }
    },
    State {
      name: "emoji"
      when: root.emoji && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.emoji.width
        height: Settings.surfaceSizes.emoji.height
      }
    },    State {
      name: "calc"
      when: root.calc && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.calc.width
        height: Settings.surfaceSizes.calc.height
      }
    },
    State {
      name: "keybinds"
      when: root.keybinds && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: 520
        height: 480
      }
    },

    State {
      name: "system"
      when: root.system && root.door && !root.osd && !root.notif
      PropertyChanges {
        target: root
        width: 440
        height: 340
      }
    },

    State {
      name: "notif"
      when: root.notif && root.door
      PropertyChanges {
        target: root
        width: Settings.surfaceSizes.notification.width
        height: Settings.surfaceSizes.notification.height
      }
    }
  ]

  transitions: [
    Transition {
      from: "pill"
      to: "osd"
      ParallelAnimation {
        // Por si llegas aquí desde un cierre del lanzador a medias: arriba y
        // sin restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration
          // Apertura recta y suave (sin rebote/overshoot del conjunto).
          easing.type: Easing.OutCubic
        }
      }
    },
    Transition {
      from: "osd"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    // La notificación entra/recoge con el mismo estilo de morph que el OSD.
    Transition {
      from: "pill"
      to: "notif"
      ParallelAnimation {
        // Por si llegas aquí desde un cierre del lanzador a medias: arriba y
        // sin restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "notif"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    // El menú de energía se abre/recoge como los demás estados.
    Transition {
      from: "pill"
      to: "power"
      ParallelAnimation {
        // Por si llegas aquí desde un cierre del lanzador a medias: arriba y
        // sin restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "power"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    // El selector de fondos se abre/recoge como los demás estados.
    Transition {
      from: "pill"
      to: "wallpaper"
      ParallelAnimation {
        // Por si llegas aquí desde un cierre del lanzador a medias: arriba y
        // sin restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "wallpaper"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "wallpaper"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "wallpaper"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "wallpaper"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    // ── Vista "hoy" (clic en el pill: fecha + notificaciones) ────────────────
    // Crecen y se recogen desde el centro como el resto; "lo último gana" se
    // cubre en ambas direcciones para que nunca haya un salto seco.
    Transition {
      from: "pill"
      to: "today"
      ParallelAnimation {
        // Por si se abre con el lanzador a medio cerrar: pill arriba y sin
        // restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "today"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "today"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "today"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "wallpaper"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "today"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "today"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "launcher"
      to: "today"
      ParallelAnimation {
        // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "clipboard"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    // Relevo directo entre los dos paneles nuevos ("lo último gana"): solo
    // cambia el tamaño, los dos viven arriba en el sitio.
    Transition {
      from: "clipboard"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    // ── Portapapeles (Mod+V) ─────────────────────────────────────────────────
    // Morph EN EL SITIO (estilo fondos/temporizador), no descenso tipo
    // lanzador: el pill crece donde está, arriba. `descend: false` +
    // `yAnimated: true` deja la ventana en su sitio; `panelOpen: false` porque
    // el contenido del portapapeles no depende de él (va con `root.clipboard`).
    Transition {
      from: "pill"
      to: "clipboard"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "clipboard"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    // ── Emojis (Mod+.) ────────────────────────────────────────────────────────
    // Igual que el portapapeles: morph en el sitio, arriba.
    Transition {
      from: "pill"
      to: "calc"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "calc"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "pill"
      to: "emoji"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "emoji"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    // ── Lanzador (Mod+Space) ─────────────────────────────────────────────────
    // Apertura continua (sin tiempos muertos ni "pops"): el pill funde en dos
    // mitades que salen hacia los bordes mientras la ventana inicia el
    // descenso (trayectoria diagonal); al llegar abajo se reúnen y el panel se
    // expande desde el borde inferior, con las mitades disolviéndose y la
    // cápsula reapareciendo en fundido. Las ramas se solapan (PauseAnimation)
    // para que no haya parones entre fases.
    //
    // Con la pill escondida (auto-ocultado) el estado no llega aquí hasta que la
    // capa ha terminado de mostrarla —`launcherMorph` y la puerta del `State`—,
    // así que este «se parte y baja» arranca SIEMPRE desde un pill ya puesto y
    // la aparición se ve entera. Los tiempos del arranque están estirados
    // respecto al cierre (ver el comentario de la transición contraria) para que
    // el vuelo de las mitades no sea un latigazo.
    Transition {
      from: "pill"
      to: "launcher"
      ParallelAnimation {
        // Desvanecido inicial: el pill se apaga y las mitades aparecen.
        ParallelAnimation {
          PropertyAction { target: root; property: "yAnimated"; value: true }
          NumberAnimation { target: capsule; property: "opacity"; to: 0; duration: Theme.durShort6; easing.type: Easing.OutQuad }
          NumberAnimation { target: root; property: "splitOpacity"; to: 1; duration: Theme.durFade; easing.type: Easing.OutQuad }
        }
        // Salida hacia los bordes de pantalla. 340 ms con OutCubic (antes 280 con
        // OutQuint): OutQuint ya llevaba el 76 % del recorrido en los primeros
        // 70 ms, o sea un latigazo que no se veía; con OutCubic el vuelo se
        // reparte y se lee entero.
        NumberAnimation {
          target: root
          property: "splitOffset"
          to: 1
          duration: Theme.durLong2
          easing.type: Easing.OutCubic
        }
        // Descenso: arranca a mitad del vuelo (diagonal) y dura 240 (Behavior).
        // Mitad de 340 son 170.
        SequentialAnimation {
          PauseAnimation { duration: Theme.durShort6 }
          PropertyAction { target: root; property: "descend"; value: true }
          PauseAnimation { duration: Theme.durMedium2 }
        }
        // Reunión abajo del todo, justo al terminar el descenso (170+240=410).
        SequentialAnimation {
          PauseAnimation { duration: 410 }
          NumberAnimation {
            target: root
            property: "splitOffset"
            to: 0
            duration: Theme.durMedium4
            easing.type: Easing.OutQuint
          }
        }
        // Expansión del panel desde abajo + fusión de mitades y cápsula, un poco
        // antes de que acabe la reunión para que las ramas se solapen.
        SequentialAnimation {
          PauseAnimation { duration: 670 }
          ParallelAnimation {
            PropertyAction { target: root; property: "yAnimated"; value: false }
            PropertyAction { target: root; property: "panelOpen"; value: true }
            NumberAnimation {
              properties: "width,height"
              duration: Theme.durLong
              easing.type: Easing.OutCubic
            }
            NumberAnimation {
              target: root
              property: "splitOpacity"
              to: 0
              duration: Theme.durClose
              easing.type: Easing.OutQuart
            }
            NumberAnimation {
              target: capsule
              property: "opacity"
              to: 1
              duration: Theme.durLong
              easing.type: Easing.OutQuart
            }
          }
        }
      }
    },
    Transition {
      from: "launcher"
      to: "pill"
      // Cierre continuo, y la IMAGEN ESPEJAR de la apertura: los mismos cuatro
      // actos en orden inverso. Los tiempos van acompasados a los de la apertura
      // pero NO son idénticos: al cerrar la salida de las mitades es más corta y
      // viva (260) que al abrir (340, alargada a propósito para que el arranque
      // se vea; ver la transición de apertura).
      //
      // Antes estaba escrito en 280/200/200/200 con el descenso en medio, lo que
      // daba tres fallos. Uno: el panel se contraía y las mitades aparecían, pero
      // `panelOpen` no bajaba en ningún momento de esta transición, así que el
      // contenido se quedaba encendido durante toda la contracción. Dos: el
      // ascenso (la PropertyAction de `descend` a los 480 ms) venía DESPUÉS de que
      // las mitades ya se hubieran separado y reunido, así que se veía el viaje
      // de las mitades y luego, de golpe, la ventana subiendo sola. Tres: los
      // tiempos no guardaban simetría con la apertura, que suma 610+320 = 930 ms
      // de recorrido útil; aquí el último acto terminaba en 680 ms y el ascenso se
      // colaba entre medias, con la consecuencia de que la y subía y bajaba.
      //
      // Ahora: el panel se contrae (320, el mismo que su expansión) mientras el
      // contenido se apaga y las mitades se materializan; al llegar a pill, se
      // parte, las mitades suben por los bordes y LA VENTANA SUBE CON ELLAS
      // (descend en el mismo instante, no 200 ms después), y al reunirse arriba
      // se funden en la cápsula. La bajada y la subida son el mismo movimiento
      // en espejo, y el arranque y el final coinciden con los de la apertura.
      ParallelAnimation {
        // ACTO 1 (espejo de "se contrae el panel"): el panel encoge con el borde
        // inferior fijo, el contenido se apaga y las mitades aparecen encima.
        ParallelAnimation {
          PropertyAction { target: root; property: "yAnimated"; value: false }
          PropertyAction { target: root; property: "panelOpen"; value: false }
          NumberAnimation {
            properties: "width,height"
            duration: Theme.durLong
            easing.type: Easing.OutCubic
          }
          NumberAnimation {
            target: root
            property: "splitOpacity"
            to: 1
            duration: Theme.durShort3
            easing.type: Easing.OutQuart
          }
          NumberAnimation {
            target: capsule
            property: "opacity"
            to: 0
            duration: Theme.durShort4
            easing.type: Easing.OutQuart
          }
        }
        // ACTOS 2-4 (espejo de "se separa, baja y se reúne"): se separa hacia
        // los bordes y ARRIBA, y al final se reúne arriba fundiéndose.
        SequentialAnimation {
          // Primero se separa, y la subida va PEGADA a la separación.
          //
          // Al revés que antes: la `PropertyAction` de `descend` iba al principio
          // de este bloque, y como este bloque arranca 0 ms después de empezar la
          // transición, la ventana empezaba a subir cuando las mitades aún
          // estaban en `splitOffset` 0 (juntas, sin volar) y el panel a media
          // contracción. Medido: `descend=false` con `sO=0.00` y `h=141`. Se veía
          // la píldora subir sola y, 200 ms más tarde, las mitades separarse
          // ya arriba, en vez de subir ellas.
          //
          // Ahora la separación arranca en el mismo instante y el `descend`
          // arranca a mitad, igual que en la apertura: 130 ms de 260, que es
          // donde allí arranca el descenso.
          PauseAnimation { duration: Theme.durTiny }
          PropertyAction { target: root; property: "yAnimated"; value: true }
          ParallelAnimation {
            NumberAnimation {
              target: root
              property: "splitOffset"
              to: 1
              duration: Theme.durMedium3
              easing.type: Easing.OutCubic
            }
            // La ventana sube a mitad de la separación: la diagonal de subida.
            SequentialAnimation {
              PauseAnimation { duration: Theme.durTiny }
              PropertyAction { target: root; property: "descend"; value: false }
              PauseAnimation { duration: Theme.durTiny }
            }
          }
          // Reunión arriba y vuelta del pill: las mitades se funden y la cápsula
          // reaparece, con el mismo reparto de tiempos que al abrir.
          PauseAnimation { duration: Theme.durShort7 }
          NumberAnimation {
            target: root
            property: "splitOffset"
            to: 0
            duration: Theme.durMedium3
            easing.type: Easing.OutQuint
          }
          ParallelAnimation {
            NumberAnimation { target: root; property: "splitOpacity"; to: 0; duration: Theme.durClose; easing.type: Easing.OutQuart }
            NumberAnimation { target: capsule; property: "opacity"; to: 1; duration: Theme.durLong; easing.type: Easing.OutQuart }
          }
        }
      }
    },
    Transition {
      from: "osd"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "osd"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "notif"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "notif"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "power"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "power"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "wallpaper"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "wallpaper"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    // ── Config del temporizador (Mod+Shift+T) ────────────────────────────────
    // Mismo tratamiento que el resto de estados "lo último gana": abrir el
    // panel desde el pill limpia restos del vuelo del lanzador, y hacia/desde
    // el lanzador se hace el descenso completo. El resto de cruces son morph
    // lisos de tamaño, igual que power/wallpaper/today.
    Transition {
      from: "pill"
      to: "timer"
      ParallelAnimation {
        // Por si se abre con el lanzador a medio cerrar: pill arriba y sin
        // restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "timer"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "emoji"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "wallpaper"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "timer"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    // ── Config del grabador (Mod+Shift+R) ────────────────────────────────────
    // El juego COMPLETO de transiciones, y no solo las de "pill ⇄ record". Las
    // parejas que no se escriben NO se animan: QML cae en la transición por
    // defecto, que es un salto instantáneo, así que abrir el grabador con un
    // banner o un OSD ya en pantalla haría que la píldora pegase de golpe en otro
    // tamaño sin morph. Está escrito una por una, con la misma forma que el
    // bloque del temporizador de arriba (que es exactamente el mismo caso: mismo
    // tamaño, mismo sitio) en vez de abreviarlo, porque aquí no hay forma de
    // decir "igual que el del temporizador" y una regla a medio escribir se rompe
    // justo en la pareja que se olvidó.
    Transition {
      from: "pill"
      to: "record"
      ParallelAnimation {
        // Por si se abre con el lanzador a medio cerrar: pill arriba y sin
        // restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "record"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "today"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "power"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "wallpaper"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    // El temporizador y el grabador son el MISMO tipo de panel (misma
    // transición, mismo sitio), así que cruzarlos no necesita más que el morph.
    Transition {
      from: "record"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "timer"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "record"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "record"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },

    // ── Aviso de espacios (mini-mapa transitorio) ─────────────────────────────
    // Es un estado transitorio como el OSD: aparece al cambiar de workspace y se
    // va solo con su reloj. «Lo último gana» también aquí, y la advertencia de
    // arriba (que la pareja que no se escribe no se anima) vale doble: si algo
    // se abre a medio aviso y no hay relevo, la píldora salta de tamaño sin
    // morph. Están escritas todas las parejas, con la misma forma que el resto.
    //
    // La llegada y la retirada de este estado se animan MÁS despacio y con
    // OutQuint (arranque lento y final silencioso) que la apertura del OSD:
    // un aviso que lees de reojo no debe "golpear" el borde del pill. Solo la
    // pareja con `pill` —que es la que se usa en el flash normal—; las demás
    // siguen el acabado general.
    Transition {
      from: "pill"
      to: "workspaces"
      ParallelAnimation {
        // Por si se abre con el lanzador a medio cerrar: pill arriba y sin
        // restos del vuelo (mitades/cápsula/panel a medio montar).
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 30
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "workspaces"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durLong2
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "workspaces"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "workspaces"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "today"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "timer"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "record"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "power"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "wallpaper"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "workspaces"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    // ── Malla completa: clipboard/emoji/calc ─────────────────────────
    // Las parejas que no se escriben NO se animan (QML cae al salto
    // instantáneo): este bloque cierra la malla para las tres superficies
    // nuevas con el mismo patrón de sus vecinas (morph en el sitio con
    // OutQuint, OSD/banner con OutCubic, lanzador con su vuelo).
    Transition {
      from: "calc"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "launcher"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: true }
        PropertyAction { target: root; property: "yAnimated"; value: false }
        PropertyAction { target: root; property: "panelOpen"; value: true }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "calc"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "calc"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "calc"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "calc"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "today"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "calc"
      to: "workspaces"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "workspaces"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "clipboard"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "clipboard"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "clipboard"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "notif"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "notif"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "emoji"
      to: "osd"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "osd"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration
        easing.type: Easing.OutCubic
      }
    },
    Transition {
      from: "emoji"
      to: "power"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "record"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "timer"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "emoji"
      to: "wallpaper"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "launcher"
      to: "clipboard"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "launcher"
      to: "emoji"
      // Salir del vuelo (a medias o abierto del todo): arriba y sin restos.
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration + 20
          easing.type: Easing.OutQuint
        }
      }
    },
    Transition {
      from: "today"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "wallpaper"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "wallpaper"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "wallpaper"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "power"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "power"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "power"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "record"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "record"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "record"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "timer"
      to: "calc"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "timer"
      to: "clipboard"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "timer"
      to: "emoji"
      NumberAnimation {
        properties: "width,height"
        duration: Settings.osdMorphDuration + 20
        easing.type: Easing.OutQuint
      }
    },
    Transition {
      from: "pill"
      to: "keybinds"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration
          easing.type: Easing.OutCubic
        }
      }
    },
    Transition {
      from: "keybinds"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    },
    // Monitor de recursos (Ctrl+Shift+Esc): mismo morph liso que el resto de
    // superficies del pill. Sin esta transición el estado entraba igual, pero
    // el tamaño cambiaba de golpe.
    Transition {
      from: "pill"
      to: "system"
      ParallelAnimation {
        PropertyAction { target: root; property: "descend"; value: false }
        PropertyAction { target: root; property: "yAnimated"; value: true }
        PropertyAction { target: root; property: "panelOpen"; value: false }
        PropertyAction { target: root; property: "splitOffset"; value: 0 }
        PropertyAction { target: root; property: "splitOpacity"; value: 0 }
        PropertyAction { target: capsule; property: "opacity"; value: 1 }
        NumberAnimation {
          properties: "width,height"
          duration: Settings.osdMorphDuration
          easing.type: Easing.OutCubic
        }
      }
    },
    Transition {
      from: "system"
      to: "pill"
      NumberAnimation {
        properties: "width,height"
        duration: Theme.durClose
        easing.type: Easing.OutCubic
      }
    }
  ]
}