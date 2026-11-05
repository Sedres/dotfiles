pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Las superficies de la shell y quién tiene que cerrar quién.
//
// El island se MUEVE (morph) según cuál esté puesta, así que solo puede haber
// una: si dos quedan a la vez, la lista de `states` de Island.qml se queda sin
// ningún `when` que cuadre y la píldora conserva las medidas del morph anterior
// con los contenidos de las dos dentro — el «se queda pillado» que se veía al
// abrir los fondos con el panel del grabador puesto.
//
// Antes cada `open()` de cada servicio repetía su propia lista de «lo que hay que
// cerrar», y por eso se colaban: `Media.open()` solo cerraba el panel y la vista
// «hoy»; `Power`, `Wallpapers` y `Launcher` no cerraban la burbuja de medios; ni
// ellos ni el overlay de captura cerraban los dos paneles del pill; y
// `Chrono.openOptions()` no cerraba el menú de energía, ni los fondos, ni el
// lanzador (con esos dos abiertos a la vez el island se quedaba sin estado, que
// es justo el fallo que decía el comentario de `states`). Aquí está la tabla
// entera y `open()` la aplica: abrir una superficie es un `Surfaces.open("nombre")`
// y no se puede olvidar de nadie.
Singleton {
  id: root

  // Los nombres, en orden de PRIORIDAD. Solo importa para el caso de que dos
  // quedaran puestas a la vez, que hoy no puede pasar porque `open()` cierra las
  // demás: si llegara a pasar, `active` se queda con la primera que encuentre y
  // el resultado está definido, en vez de dejar el island sin estado. El orden
  // reproduce el que tenían los `when` de Island.qml: el grabador y el
  // temporizador por delante de todo, luego los tres menús, y la vista «hoy» al
  // final (era la única a la que ningún otro `when` negaba, así que era la que
  // siempre perdía).
  readonly property var order: [
    "record", "chrono", "power", "wallpaper", "launcher",
    "clipboard", "emoji", "calc", "system", "today", "panel", "media",
    "screenshot", "keybinds"
  ]

  // La única superficie puesta, o "" si el island está en reposo. Se DERIVA de
  // las banderas de los servicios en vez de guardarse: así no puede
  // desincronizarse de quien las mueva, y que sea solo una no es una promesa de
  // cada `open()` sino una consecuencia de cómo está escrito.
  //
  // MAPA de qué bandera mira cada nombre (los nombres son alias cortos, no los
  // ids de los servicios): power→Power.menuActive, wallpaper→Wallpapers.menuActive,
  // launcher→Launcher.menuActive, clipboard→Clipboard.menuActive,
  // emoji→Emoji.menuActive, calc→Calculator.menuActive, panel→Panel.expanded,
  // media→Media.expanded, today→Today.active, screenshot→Screenshot.menuOpen,
  // chrono→Chrono.configOpen|expanded, record→Record.menuOpen|expanded.
  // Quien añada una superficie la registra aquí (order, active, morphs, caught
  // y _close) y en Island.qml (bandera, estado, contenido y transiciones).
  readonly property string active:
      Record.isOpen ? "record"
    : Chrono.isOpen ? "chrono"
    : Power.isOpen ? "power"
    : Wallpapers.isOpen ? "wallpaper"
    : Launcher.isOpen ? "launcher"
    : Clipboard.isOpen ? "clipboard"
    : Emoji.isOpen ? "emoji"
    : Calculator.isOpen ? "calc"
    : SystemUsage.isOpen ? "system"
    : Today.isOpen ? "today"
    : Panel.isOpen ? "panel"
    : Media.isOpen ? "media"
    : Screenshot.isOpen ? "screenshot"
    : Keybinds.isOpen ? "keybinds"
    : ""

  // Las que hacen MORF: las que cambian las medidas de la píldora, o sea las que
  // tienen un estado propio en Island.qml. Las otras tres son burbujas u overlay
  // aparte y para el island cuentan solo como «no está en reposo».
  //
  // Se escribe como un conjunto de las MISMAS banderas que usa `active` de
  // arriba, y no como `root.active === "..."`, por un motivo que costó trabajo
  // encontrar (ver el comentario de las seis banderas del root en Island.qml):
  // el motor de estados de `Island.qml` decide qué estado está puesto
  // evaluando `when` como `!root.morphs` (pill) y `root.launcher` (launcher).
  // Si `morphs` se actualizara ANTES que `root.launcher` —y con este
  // `root.active` de en medio así pasaba—, había un instante en que `morphs`
  // ya valía `true` y `launcher` todavía `false`: los dos `when` falsos a la
  // vez, ningún estado activo, el motor caía al estado vacío `""` y la
  // transición `pill→launcher` no llegaba a buscarse nunca. El launcher se
  // veía como un rectángulo negro.
  readonly property bool morphs: Record.isOpen
    || Chrono.isOpen
    || Power.isOpen
    || Wallpapers.isOpen
    || Launcher.isOpen
    || Clipboard.isOpen
    || Emoji.isOpen
    || Calculator.isOpen
    || SystemUsage.isOpen
    || Today.isOpen
    || Keybinds.isOpen

  // Las que comparten el capturador de clics de PanelCatcher (la ventana
  // invisible que se come el clic de fuera). Lista aparte porque ese `visible`
  // también tenía su propia enumeración, que se podía desincronizar de la tabla.
  //
  // En extendido TODAS las superficies menos la captura usan el mismo
  // capturador: power, fondos y lanzador dejan de tener ventanas propias porque
  // ahora son popovers o modales de la barra. En la isla se mantiene la lista de
  // siempre (power tiene su PowerCatcher y fondos/lanzador su propio fondo).
  readonly property bool caught: Settings.shellStyle === "extended"
    ? root.active !== "" && root.active !== "screenshot"
    : root.active === "panel" || root.active === "media"
      || root.active === "today" || root.active === "chrono" || root.active === "record"
      || root.active === "clipboard" || root.active === "calc"
      || root.active === "keybinds"

  // ── Abrir ──────────────────────────────────────────────────────────────────
  // "Lo último gana": se descarta cualquier OSD o banner abierto (para que la
  // píldora pueda morfificar) y se cierran TODAS las demás superficies.
  //
  // Quien llama pone su propia bandera DESPUÉS de esto, nunca antes: así un
  // `open()` que acabe llamando a otro `open()` (al cancelar el overlay de
  // captura en modo grabador se devuelve al panel del grabador) no se queda a
  // medias con las dos banderas puestas.
  function open(name: string): void {
    root.supersede()
    for (var i = 0; i < root.order.length; ++i)
      if (root.order[i] !== name)
        root._close(root.order[i])
  }

  // Cerrar todas sin abrir ninguna. Lo usan los tres OSD (audio, brillo) y el
  // banner de notificación, que compiten por el mismo sitio de la píldora y
  // también son «lo último gana»: antes solo cerraban cuatro superficies
  // (hoy, energía, fondos y lanzador) y se dejaban el panel, la burbuja de medios
  // y los dos paneles del pill abiertos debajo del OSD.
  function closeAll(): void {
    for (var i = 0; i < root.order.length; ++i)
      root._close(root.order[i])
  }

  // Cerrar solo la superficie que está puesta. Lo usan el clic en el fondo de la
  // barra extendida, el atenuado de los modales y PanelCatcher: en la isla es lo
  // mismo que `closeAll()` (nunca hay dos), pero en la barra no debe arrastrar
  // toasts que no son superficies.
  function closeActive(): void {
    if (root.active !== "") root._close(root.active)
  }

  // Cerrar solo los avisos (OSD y banner), sin tocar superficies. En la barra
  // extendida los toasts conviven con lo abierto, así que al llegar otro aviso
  // se retira el anterior pero el panel o el modal se quedan donde están.
  //
  // Con la pila de toasts, `dismissToasts()` vacía toda la pila (no solo el
  // último): es lo que quiere quien abre una superficie o pide limpiar avisos.
  property int toastClearToken: 0
  function dismissToasts(): void {
    Audio.osdActive = false
    Brightness.osdActive = false
    KeyboardLocks.osdActive = false
    Notifications.closeCurrent()
    root.toastClearToken++
  }

  // Todo lo que hay que apagar para que algo se pueda ver: los otros dos OSD, el
  // banner pendiente y todas las superficies. No ENCIENDE nada: de su propio
  // `osdActive` se encarga quien llama, al final.
  function supersede(): void {
    Audio.osdActive = false
    Brightness.osdActive = false
    Notifications.closeCurrent()
    root.closeAll()
  }

  // Cómo se cierra cada una. Lo único que no es «baja tu bandera» es la captura:
  // `Screenshot.close()` en modo «rec» devuelve el PANEL DEL GRABADOR
  // (`Record.openMenu()`), así que cerrar el overlay desde aquí se llamaría a sí
  // mismo sin fin. `resetRec()` solo lo deja como estaba, que es lo que quiere
  // quien abre otra cosa.
  function _close(name: string): void {
    if (name === "panel") Panel.close()
    else if (name === "media") Media.close()
    else if (name === "today") Today.close()
    else if (name === "power") Power.close()
    else if (name === "wallpaper") Wallpapers.close()
    else if (name === "launcher") Launcher.close()
    else if (name === "clipboard") Clipboard.close()
    else if (name === "emoji") Emoji.close()
    else if (name === "calc") Calculator.close()
    else if (name === "system") SystemUsage.close()
    else if (name === "screenshot") Screenshot.resetRec()
    else if (name === "chrono") Chrono.closeAll()
    else if (name === "record") Record.closeAll()
    else if (name === "keybinds") Keybinds.close()
  }
}
