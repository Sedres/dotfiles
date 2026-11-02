pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.components.widgets
import qs.services
import "../util/Shell.js" as Shell

// Selector de fondos de pantalla del island (Mod+Shift+W).
//  - Lista las imágenes de la carpeta de fondos (settings `wallpaperDir`;
//    por defecto ~/Pictures/Wallpapers) y las muestra como miniaturas
//    redondeadas.
//  - Aplicar un fondo: comprueba antes que el fichero existe, mata el swaybg
//    previo y arranca uno nuevo con la imagen. El elegido se recuerda en
//    settings (clave `wallpaper`) y se reaplica al arrancar la shell.
//  - "Lo último gana": abrir el selector descarta OSD/banner/menú de energía,
//    y cualquiera de esos lo cierra al abrirse.
//
// `current` es el fondo REALMENTE puesto (se lee de la línea de órdenes del
// swaybg vivo) y es lo que marca el punto de estado del carrusel. Antes se
// usaba `Settings.wallpaper`, que es solo lo que la shell recuerda: si swaybg
// había muerto, lo había cambiado otro programa o nunca llegó a arrancar, ese
// valor mentía y el selector marcaba una imagen que no estaba en pantalla.
Singleton {
  id: root

  readonly property string home: Quickshell.env("HOME")

  // Carpeta con los fondos de pantalla: ajustable en settings (`wallpaperDir`);
  // vacío usa la ruta estándar. Imágenes .jpg/.jpeg/.png/.webp.
  // Se normaliza aquí en JS (y no solo dentro del `find`) para que las rutas que
  // se comparan y se guarden sean siempre absolutas y sin `~`: la comparación
  // era de cadenas literales, así que un `wallpaper` editado a mano con
  // `~/Pictures/...` no casaba nunca con la lista y el punto de estado
  // desaparecía.
  readonly property string wallpaperDir: root._norm(
    Settings.wallpaperDir !== "" ? Settings.wallpaperDir : root.home + "/Pictures/Wallpapers")

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  // Miniaturas disponibles: array de {file (ruta absoluta), path (file://)}.
  property var wallpapers: []

  // Fondo realmente aplicado ahora ("" = no hay ninguno puesto). Lo consulta
  // `syncCurrent()`; el punto de estado del carrusel y el "saltar al aplicado"
  // al abrir siguen a este valor, no a lo que la shell recuerda.
  property string current: ""

  // `listing`: hay un `find` en marcha. `ready`: ya se ha listado alguna vez.
  // Los dos existen para que la UI distinga "todavía no lo sé" de "la carpeta
  // está vacía de verdad": antes, en la primera apertura tras arrancar la
  // shell, se pintaba el aviso de "añade fondos a …" durante el ratito que
  // tardaba el `find` en devolver la lista.
  property bool listing: false
  property bool ready: false

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    Surfaces.open("wallpaper")
    // Qué hay de verdad puesto ahora mismo (por si cambió fuera o murió).
    root._probe(false)
    root.refresh()
    root.menuActive = true
  }

  function close(): void {
    root.menuActive = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  // ── Aplicar fondo ──────────────────────────────────────────────────────────
  // Reemplaza el swaybg en marcha (si lo hay) por el de la imagen elegida.
  // `persist=true` lo recuerda en settings para la próxima sesión.
  // El menú NO se cierra aquí: se cierra cuando el fondo está de verdad puesto
  // (en `_onStarted`). Si algo falla, el panel se queda abierto y avisa, para
  // que no parezca que el clic no ha hecho nada.
  function apply(file: string, persist: bool): void {
    const f = root._norm(file)
    if (f === "") return
    // Si ya es lo que hay puesto no se toca swaybg: matarlo y relanzarlo para
    // poner lo mismo solo provoca un parpadeo a negro, que se veía como un
    // "tarda en aparecer" justo al reaplicar el fondo actual.
    if (f === root.current) {
      if (persist) Settings.set("wallpaper", f)
      root.menuActive = false
      return
    }
    root._want = f
    root._wantPersist = persist
    root._wantAttempt = 0
    root._startSwaybg(f)
  }

  // ── Arrancar swaybg ────────────────────────────────────────────────────────
  // El `test -r` va ANTES del `pkill`, y es lo importante: swaybg 1.2 no sale
  // cuando no puede cargar la imagen, se queda vivo con la pantalla en negro y
  // su línea de órdenes sigue anunciando el fichero que no existe. Con el
  // `pkill` primero, aplicar una ruta mala (un `wallpaper` editado a mano, o
  // un fondo borrado con el selector abierto) tumbaba el fondo que sí
  // funcionaba y dejaba el escritorio vacío.
  // `setsid` deja el swaybg en su propia sesión, así que sobrevive a que la
  // shell se reinicie; el `sh` intermedio sale enseguida y su salida dice si
  // se llegó a arrancar.
  function _startSwaybg(file: string): void {
    root.lastError = ""
    starter.command = ["sh", "-c",
      "if [ -r " + Shell.shq(file) + " ]; then"
      + " pkill -x swaybg 2>/dev/null;"
      + " setsid swaybg -i " + Shell.shq(file) + " -m fill >/dev/null 2>&1 &"
      + " echo ARRIBA; else echo SINFICHERO; fi"]
    starter.start()
  }

  StdioProcess {
    id: starter
    onFinished: (out) => root._onStarted(String(out).trim())
  }

  function _onStarted(res: string): void {
    if (res !== "ARRIBA") {
      // Un `test -r` puede fallar por un tirón del disco (el `creatura.jpg` del
      // usuario llegó a devolver ENOENT un rato, con el `ls` del directorio
      // enseñándolo sin problema), así que se reintenta una vez antes de
      // rendirse. El reintento va con retardo y no en el acto: se llama desde el
      // `streamFinished` del propio `starter`, y ahí el proceso todavía no ha
      // terminado del todo, así que un `exec()` encima se perdía.
      root._wantAttempt++
      if (root._wantAttempt < 2 && root._want !== "") {
        reintento.restart()
        return
      }
      // No se toca el swaybg que hubiera ni se guarda nada: el fondo que hay
      // puesto se queda puesto y `Settings.wallpaper` sigue diciendo la verdad.
      root._fallo(Lang.tr("wall.err.read"))
      return
    }
    root.menuActive = false
    // Comprobación posterior: que el proceso exista de verdad con esa imagen.
    verify.restart()
  }

  Delayer {
    id: reintento
    threshold: 250
    onDone: { if (root._want !== "") root._startSwaybg(root._want) }
  }

  // Abandona la petición dejando el selector como estaba (abierto) y anota el
  // motivo, que se borra solo a los pocos segundos.
  function _fallo(msg: string): void {
    reintento.cancel()
    root._want = ""
    root._wantPersist = false
    root._verifying = false
    root.lastError = msg
    errorFade.restart()
  }

  // Último fallo al aplicar un fondo (vacío si no hay); lo pinta el selector.
  property string lastError: ""

  Delayer {
    id: errorFade
    threshold: 4000
    onDone: root.lastError = ""
  }

  // ── Sondear qué hay de verdad puesto ───────────────────────────────────────
  // Se lee la línea de órdenes del swaybg vivo, de donde sale la imagen real.
  // Se usa `exec()` y no tocar `command` + `running`: con `command`, si el
  // proceso ya estaba corriendo, el cambio se guardaba para el siguiente
  // arranque, así que una sonda solapada se perdía en silencio.
  function syncCurrent(): void {
    root._probe(false)
  }

  function _probe(verifying: bool): void {
    root._verifying = verifying
    probe.exec(["pgrep", "-a", "-x", "swaybg"])
  }

  Process {
    id: probe
    stdout: StdioCollector {
      onStreamFinished: root._onProbed(this.text)
    }
  }

  // Petición en curso pendiente de comprobar (tras aplicar un fondo).
  property bool _verifying: false
  property string _want: ""
  property bool _wantPersist: false
  property int _wantAttempt: 0

  Delayer {
    id: verify
    threshold: 400
    onDone: root._probe(true)
  }

  function _onProbed(out: string): void {
    const live = root._parseSwaybg(out)
    root.current = live

    if (root._verifying) {
      root._verifying = false
      // swaybg está con la imagen pedida: ahora sí se recuerda en settings.
      if (live === root._want && live !== "") {
        if (root._wantPersist) Settings.set("wallpaper", root._want)
        root._want = ""
        return
      }
      // No está, o está con otra: un reintento y, si tampoco, se abandona SIN
      // guardar. Persistir a ciegas dejaba `Settings.wallpaper` apuntando a un
      // fondo que no estaba en pantalla, y eso es justo lo que después hacía
      // que el selector marcara la imagen equivocada.
      root._wantAttempt++
      if (root._wantAttempt < 2 && live === "" && root._want !== "") {
        reintento.restart()
        return
      }
      root._fallo(Lang.tr("wall.err.sway"))
      return
    }

    // Sondeo normal. Solo en la fase de arranque se adopta lo que hay puesto
    // (si lo puso otro programa mientras la shell no estaba en marcha):
    // durante el uso normal `current` es solo para mostrar, y escribir en
    // settings aquí podría pisar la elección que el usuario acaba de hacer.
    if (root._startupPhase && live !== "" && Settings.loaded && Settings.wallpaper !== live)
      Settings.set("wallpaper", live)

    root._probeDone = true
    root._startup()
  }

  // "464221 swaybg -i /ruta/fondo.jpg -m fill" → "/ruta/fondo.jpg".
  function _parseSwaybg(out: string): string {
    const lines = String(out).split("\n")
    for (let i = 0; i < lines.length; i++) {
      const parts = lines[i].trim().split(/\s+/)
      const at = parts.indexOf("-i")
      if (at >= 0 && parts[at + 1] !== undefined) return root._norm(parts[at + 1])
    }
    return ""
  }

  // ── Listar la carpeta de fondos ────────────────────────────────────────────
  // Sin `sh -c`: `find` y `pgrep` reciben sus argumentos de uno en uno, así que
  // no hay comillas que se puedan romper con una ruta rara. El comando se
  // reconstruye con la carpeta actual, para que cambiar `wallpaperDir` por
  // settings no obligue a reiniciar la shell. El orden se aplica aquí y no con
  // un `| sort`: comparar en JS es byte a byte y da siempre el mismo resultado,
  // con independencia del locale del sistema, así que el carrusel no da saltos
  // de posición entre sesión y sesión.
  function refresh(): void {
    root.listing = true
    listProcess.exec(["find", root.wallpaperDir,
      "-maxdepth", "1", "-type", "f",
      "(", "-iname", "*.jpg", "-o", "-iname", "*.jpeg",
      "-o", "-iname", "*.png", "-o", "-iname", "*.webp", ")",
      "-printf", "%p\n"])
  }

  Process {
    id: listProcess
    stdout: StdioCollector {
      onStreamFinished: root._onListed(this.text)
    }
  }

  function _onListed(out: string): void {
    root.listing = false
    root.ready = true
    const list = []
    const lines = String(out).split("\n")
    for (let i = 0; i < lines.length; i++) {
      const file = root._norm(lines[i].trim())
      if (file === "") continue
      list.push({ file: file, path: "file://" + file })
    }
    list.sort((a, b) => a.file < b.file ? -1 : (a.file > b.file ? 1 : 0))
    // Solo se publica una lista NUEVA si el contenido ha cambiado. `wallpapers`
    // es el modelo del Repeater del carrusel: reasignarlo siempre (aunque
    // fueran los mismos ficheros) destruye y recrea las 13 miniaturas, y con
    // ellas se vuelve a decodificar cada JPEG. Con esto, abrir el selector no
    // reconstruye nada y las siguientes aperturas son inmediatas.
    if (root._sameList(root.wallpapers, list)) return
    root.wallpapers = list
  }

  function _sameList(a: var, b: var): bool {
    if (a.length !== b.length) return false
    for (let i = 0; i < a.length; i++) if (a[i].file !== b[i].file) return false
    return true
  }

  // ── Poner el fondo al arrancar ─────────────────────────────────────────────
  // Primero se mira qué hay realmente en marcha: si ya hay un swaybg con la
  // imagen recordada (otra sesión, o una recarga de la shell) no se reinicia, y
  // así tampoco se ve el parpadeo a negro. La decisión se toma cuando ya se
  // saben las dos cosas (el sondeo y la lectura de settings.json), no al
  // completarse el singleton, porque los singletons no tienen orden de
  // creación garantizado y settings.json se lee por proceso.
  property bool _probeDone: false
  property bool _startupDone: false
  property bool _startupPhase: true

  function _startup(): void {
    if (root._startupDone || !root._probeDone || !Settings.loaded) return
    root._startupDone = true
    root._startupPhase = false
    if (Settings.wallpaper === "") return
    if (root.current === Settings.wallpaper) return
    root.apply(Settings.wallpaper, false)
  }

  Connections {
    target: Settings
    function onLoadedChanged(): void { root._startup() }

    // ── Seguir al fondo ───────────────────────────────────────────────────
    // Va sobre `wallpaper` y no sobre `apply()`, y a propósito. `apply()`
    // recibe la orden de poner un fondo; lo que de verdad cambia el escritorio es
    // `Settings.wallpaper`, que solo se mueve cuando swaybg ha confirmado que la
    // cargó, es decir cuando el fondo ha SALIDO ya en pantalla. Así los colores
    // no salen de un fondo que luego resulta ilegible, y además se cubren los
    // tres caminos que cambian el fondo: el selector de la píldora, el panel y el
    // arranque (donde `wallpaper` pasa de "" a lo guardado).
    //
    // Solo si el interruptor está puesto, porque si no el botón es lo único que
    // mueve los colores, y nadie quiere que abrir un fondo nuevo le cambie el
    // escritorio entero sin haberlo pedido.
    function onWallpaperChanged(): void {
      WallpaperColors.apply(false)
      // El greeter de SDDM tiene su propia copia de la paleta y del fondo, y no
      // se entera de nada de lo que pasa aquí. Este es el aviso: al cambiar el
      // fondo se relanza el servicio de usuario que los copia. Va con
      // execDetached para no meter un `systemctl` en medio del arranque del
      // escritorio, y con `|| true` porque el escritorio no puede depender de si
      // ese servicio existe: si quitas el tema de SDDM, esto solo se calla.
      //
      // `fondo-al-greeter.service` es el del tema AETHER. El de antes,
      // `fondo-al-login.service`, era del tema silent y sigue en su sitio por si
      // se vuelve a él: son dos servicios distintos, con nombres distintos, y cada
      // uno escribe en el conf de SU tema. Poner los dos a la vez no compensa
      // nada y hace que el login cambie de paleta según el orden en que acaben.
      Quickshell.execDetached(["sh", "-c",
        "systemctl --user start fondo-al-greeter.service >/dev/null 2>&1 || true"])
    }
  }

  // ── Utilidades de ruta ─────────────────────────────────────────────────────
  // Absoluta, sin `~`, sin barras duplicadas ni finales. Todas las rutas que se
  // comparan entre sí (`current` vs lista, `Settings.wallpaper` vs lo puesto)
  // pasan por aquí, y así el "fondo actual" se reconoce siempre.
  // `p` es `var` y no `string` a propósito: con el parámetro tipado, QML
  // convierte `undefined` en la cadena "undefined" y eso se colaba como ruta.
  function _norm(p: var): string {
    if (p === undefined || p === null) return ""
    let s = String(p).trim()
    if (s === "") return ""
    if (s === "~") s = root.home
    else if (s.indexOf("~/") === 0) s = root.home + s.slice(1)
    while (s.indexOf("//") >= 0) s = s.replace("//", "/")
    while (s.length > 1 && s.charAt(s.length - 1) === "/") s = s.slice(0, -1)
    return s
  }

  Component.onCompleted: root.syncCurrent()
}
