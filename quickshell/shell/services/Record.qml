pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import qs.components.widgets
import "../util/Base64.js" as B64
import "../util/Dates.js" as Dates
import "../util/Shell.js" as Shell

// Grabador de pantalla del island (Mod+Shift+R).
//
// DOS SUPERFICIES, UNA SOLA FUENTE DE VERDAD (este servicio), igual que
// Chrono y sin ser un clon suyo:
//   - menuOpen → el panel de CONFIGURACIÓN vive en el pill central: qué se
//     graba (pantalla / región / ventana), los fotogramas y el audio.
//   - expanded → el panel de CONTROL, en el MISMO sitio y con las mismas
//     medidas: el fichero que se está escribiendo y los botones de parar y
//     pausar. Lo abre el mismo Mod+Shift+R cuando ya hay una grabación.
//   - recording → hay una grabación en marcha (o recién parada): la cara del
//     pill se pone a la cuenta, como un cronómetro (el mismo lenguaje que
//     Chrono: _startedAt + _frozen, nunca acumular, y un tick de 200 ms solo
//     mientras corre). La rueda sobre el pill la cambia por la hora, y por la
//     del temporizador si también hay una cuenta en marcha: las tres caras se
//     andan por una línea (services/Faces.qml).
//
// POR QUÉ `wf-recorder` Y NO `ffmpeg` A SECA: wf-recorder habla con el
// compositor por el protocolo de screencopy, así que los fotogramas llegan como
// buffers de GPU y con `-c h264_vaapi` los codifica la propia GPU sin bajar
// nunca a CPU. En niri eso es Intel (niri renderiza en /dev/dri/renderD129, el
// i915; la NVIDIA de la otra tarjeta la ignora), así que el vídeo se codifica en
// la misma GPU que dibuja y no hay copia entre GPUs.
//
// CUATRO DECISIONES QUE NO SON OBVIAS, y por qué se tomaron así:
//
//  1) `-b 0` NO ES EL BITRATE. En wf-recorder 0.6.0 la opción corta `-b` es
//     `--bframes` (el bitrate de toda la vida fue `-B`, y aquí `-B` es
//     `--buffrate`). Se pone a 0 porque los codificadores h264 por VAAPI del
//     Intel no producen fotogramas B: pedirlos ahí es un error o, peor, un
//     archivo que se corrompe al final. Sin esto el vídeo se ve bien y se
//     rompe en el editor. (Comprobado: con `-b 0` el .mp4 sale con
//     `has_b_frames=0`.)
//
//  2) NO SE PASA `-d`. wf-recorder detecta solo que el codificador es el
//     mismo dispositivo que el del compositor y activa por su cuenta la
//     captura dmabuf (cero copia) y el filtro `scale_vaapi=format=nv12`
//     (main.cpp:1267 y 1282). Decírselo a mano solo serviría para fastidiar.
//     (Comprobado: sin `-d` avisa "enabled DMA-BUF capture, device
//     /dev/dri/renderD129" y mete él solo el filtro `scale_vaapi`.)
//
//  3) NO HAY REINTENTO CON `--no-dmabuf`, y es una decisión MEDIDA, no una
//     prudencia. Con dmabuf, la captura por región avisa en su propio código
//     que «puede no funcionar con wlroots antiguos» (main.cpp:1278), así que la
//     primera versión reintentaba una vez por CPU si el proceso moría enseguida.
//     Al medir las dos ramas, las dos van en contra de lo que se suponía:
//       · región con dmabuf FUNCIONA (800×600, salida 0, geometría exacta):
//         niri no es wlroots, así que aquel aviso no va con él;
//       · `--no-dmabuf` está ROTO junto a `-c h264_vaapi`: sin dmabuf
//         wf-recorder mete `hwupload,` delante de su filtro (main.cpp:1282) y ese
//         `hwupload` no recibe el dispositivo, así que el grafo de filtros ni
//         siquiera se monta: «A hardware device reference is required to upload
//         frames to», salida 255 y NINGÚN fichero.
//     O sea que el plan B no era un plan B: cambiaba una captura que podía
//     funcionar por un fallo seguro, y de paso perdía el fichero del primer
//     intento. Si algún día la región con dmabuf falla de verdad, lo que sale es
//     el error de wf-recorder en el panel —que es la verdad—, y arreglarlo es
//     cosa de esa versión, no un `if` más aquí.
//
//  4) EL AUDIO VA POR PULSE, NO POR PIPEWIRE, que sería lo obvio. El backend
//     nativo de PipeWire de wf-recorder 0.6.0 abre el stream y crea la pista
//     aac en el .mp4… y no le llega ni un buffer (`Qavg: nan` en su log): el
//     vídeo sale MUDO, sin un solo error y con el mismo código de salida 0.
//     Medido en esta máquina. El de PulseAudio (que aquí habla con PipeWire por
//     su capa de compatibilidad, pipewire-pulse) sí mete la pista. Como el
//     fallo es mudo no se puede detectar en ejecución, así que lo de serie es
//     lo que se ha comprobado que funciona, y queda en un ajuste por si en otra
//     máquina el nativo sí es el bueno.
Singleton {
  id: root

  // ── Modo: QUÉ se graba ──────────────────────────────────────────────────────
  // Se LEEN de settings.json y se escriben por `Settings.set`, el mismo patrón
  // que `Chrono.timerLastMode`: así una recarga del JSON los actualiza igual en
  // vez de quedar congelados por una asignación que habría roto el binding.
  // Cualquier valor raro del archivo cae al de serie (pantalla completa).
  readonly property bool isRegion: Settings.recordLastMode === "region"
  readonly property bool isWindow: Settings.recordLastMode === "window"
  readonly property string mode: root.isRegion ? "region" : (root.isWindow ? "window" : "screen")
  readonly property string modeLabel: Lang.tr("rec.mode." + root.mode)

  // ── Ajustes que el panel edita ──────────────────────────────────────────────
  // Rango de fotogramas: 24 (cine, lo más ligero), 30 y 60. Por encima de 60 no
  // se ofrece nada aunque el panel vaya a 144 Hz: en una grabación de pantalla lo
  // que se nota es el contenido que se mueve, no el tirón del ratón, y por
  // encima de 60 el archivo crece sin ninguna ventaja visible.
  readonly property int minFps: 1
  readonly property int maxFps: 240
  // `var` y NO `int`: esto es una lista, y declararla `int` hacia que QML
  // rechazase el array ("Unable to assign QJSValue to int") y la dejara en 0.
  // Con 0, el `Repeater` del panel salia sin chips y `stepFps` no tenia
  // nada que recorrer: el selector de fotogramas no funcionaba.
  readonly property var fpsList: [24, 30, 60]
  readonly property int fps: Math.max(root.minFps,
    Math.min(root.maxFps, Math.round(Settings.recordFps)))
  readonly property bool audio: Settings.recordAudio
  // El micrófono va aparte del audio del sistema porque son dos capturas
  // distintas y wf-recorder solo sabe hacer una; el cómo, en la sección
  // "El micrófono" de más abajo.
  readonly property bool mic: Settings.recordMic
  // Backend de captura del audio. Se ACOTA a los dos valores que wf-recorder
  // entiende: cualquier otro hace que su `AudioReader::create` devuelva nullptr
  // y se grabe sin audio sin decir nada, así que un valor raro del JSON se
  // cambia por el de serie en vez de pasarse tal cual a la orden.
  readonly property string audioBackend:
    Settings.recordAudioBackend === "pipewire" ? "pipewire" : "pulse"

  // Carpeta de destino, que NO siempre es `~/Videos`: es la carpeta de vídeo del
  // sistema, y se busca en este orden parando en el primero que haya valor:
  //   1) el ajuste del usuario, con un "~" inicial expandido (sin esto, un `~` sin
  //      expandır sería una carpeta literal llamada "~" en el cwd de Quickshell)
  //   2) $XDG_VIDEOS_DIR del entorno
  //   3) $XDG_VIDEOS_DIR de ~/.config/user-dirs.dirs
  //   4) ~/Videos
  // El paso 3 NO es un refinamiento ni un adorno: en una instalación en español
  // esa variable casi nunca está exportada al entorno (vive solo en
  // user-dirs.dirs, y systemd la sube desde un environment.d que aquí no
  // existe), así que con los pasos 1-2 `env` devolvía vacío y se acababa
  // grabando en un ~/Videos recién creado mientras los vídeos del usuario
  // estaban en ~/Vídeos. Es la carpeta donde uno va a buscar un vídeo sin que se
  // lo digan, así que leer su propio XDG es lo que toca y no adivinar el nombre.
  // Carpeta de destino (services/UserDirs.qml, leído una vez para toda la
  // shell): ajuste → $XDG_VIDEOS_DIR → user-dirs.dirs → ~/Videos.
  readonly property string dir: UserDirs.resolveDir(Settings.recordDir,
    "XDG_VIDEOS_DIR", "", Quickshell.env("HOME") + "/Videos")

  // ── Superficies ─────────────────────────────────────────────────────────────
  // Los dos paneles del grabador son el MISMO estado del pill central ("record"
  // en Island.qml) y miden lo mismo (Settings.surfaceSizes.record.width/Height). Lo que
  // cambia entre uno y otro es solo el contenido: `menuOpen` es la CONFIGURACIÓN
  // (qué se graba, a cuántos fotogramas) y `expanded` es el CONTROL (la cuenta,
  // el fichero y pausar/parar). El mismo atajo (Mod+Shift+R) abre uno u otro
  // según haya grabación en marcha, y el pill no cambia ni de tamaño ni de sitio
  // al pasar de uno a otro: se recorta el contenido y entra el otro.
  property bool menuOpen: false   // panel de configuración
  property bool expanded: false   // panel de control
  readonly property bool isOpen: menuOpen || expanded

  // ── La cara del pill ────────────────────────────────────────────────────────
  // El pill central muestra UNA de tres: la hora, la GRABACIÓN (el punto rojo y
  // la cuenta) o la del temporizador. La elección vive en `Faces` y no aquí,
  // porque es de las tres y no de este servicio: con un cronómetro en marcha
  // también había que poder mirar la hora, y desde su cara forzada no se volvía.
  //
  // Lo que sí es de aquí son dos avisos, y los dos son suyos. Al arrancar,
  // `Faces.pick(1)`: la grabación se pone en el pill y se queda mientras siga
  // viva, porque lo que se enciende es lo que se ha pedido mirar. Antes era un
  // relevo de 4 s para confirmar que había empezado, y con una cara elegida a
  // mano solo servía para taparla. Y al parar, `Faces.relayTo(1, 3000)`: el ✓ de
  // que el fichero está escrito, con la grabación ya apagada —el único caso en que
  // la cara se sostiene sin que `active` sea verdad, así que no puede ser
  // elección de nadie—. El relevo vuelve solo a donde hubiera, y en cuanto el
  // usuario toca la rueda o el pill se cancela: a partir de ahí manda lo que él
  // elija.

  // ── Estado ──────────────────────────────────────────────────────────────────
  property bool recording: false
  property bool paused: false
  property bool finished: false     // paró bien: el fichero está escrito
  property bool active: false       // hay algo que mostrar → el pill tiene la cara de grabación
  property string currentFile: ""   // ruta del .mp4 en curso o recién escrito
  property string error: ""         // último fallo (se muestra en el panel)
  // La ventana elegida para grabar se ha movido durante la grabación. No es un
  // fallo: `-g` está congelado y no hay forma de seguir a una ventana, así que lo
  // único que se puede hacer es decirlo (ver noteWindowMoved). Vive aquí y no en
  // Screenshot porque quien lo enseña es esta grabación, no el overlay.
  property bool windowMoved: false
  // La ventana elegida es más grande que la pantalla y el `-g` se ha acotado a la
  // parte que se ve. Tampoco es un fallo: es lo único que se puede grabar, pero
  // el vídeo no es la ventana entera y hay que decirlo (ver noteClipped). Se
  // rearma en `_begin`, igual que el de arriba: una vez por grabación.
  property bool windowClipped: false

  // ── Trozos (por qué la pausa RECORTA y no congela) ───────────────────────────
  // `SIGSTOP` parecía la pausa obvia, y está mal: congela wf-recorder pero NO
  // sus fuentes. El compositor sigue produciendo fotogramas de screencopy y ese
  // vídeo se apila en búfers del kernel; el anillo del monitor de Pulse, en
  // cambio, descarta lo atrasado. Al reanudar (SIGCONT) se escribe el vídeo
  // rancio, así que la pausa se cuela en el fichero como imagen PARADA Y MUDA:
  // medido, 4 s grabados + 12 s en pausa dieron vídeo de 15,88 s, audio de
  // 4,29 s y un reloj que decía 00:04. Pausar alargaba el vídeo, y por una
  // cantidad que el usuario no puede prever.
  //
  // Así que una pausa CIERRA el trozo actual (SIGINT = parada graciosa, que
  // remata el fichero) y reanudar ABRE otro, y luego se pegan con el demuxer
  // concat de ffmpeg a `-c copy` (sin recodificar). El tramo pausado queda
  // realmente ausente en vez de congelado dentro.
  //
  // El PRIMER trozo se escribe directamente en `currentFile` (el nombre que ve
  // el usuario) para que el caso normal —grabar y no pausar nunca— no cueste
  // NADA: sin concat, sin copia y sin renombrar. Solo paga el pegado una
  // grabación en la que se llegó a pausar, y entonces el `currentFile` ya
  // escrito es el trozo 0.
  property var _extraSegs: []   // trozos 1..n, junto al fichero final
  property int _segIndex: 0     // 0 = el primero (currentFile); >0 = temporal
  property string _segFile: ""  // lo que está escribiendo ESTE proceso
  property string _stamp: ""    // marca de fecha/hora, para no pisar otro trozo
  property bool _stopReq: false // el usuario pulsó parar (no es una pausa)
  property bool _joining: false // ffmpeg está pegando los trozos
  property string _step: ""     // qué pegado toca: "concatVideo" | "mux" | ""

  // ── El reloj (el MISMO patrón que Chrono, sin acumular) ────────────────────
  // Instantes de tiempo en `real`, nunca en `int`: son marcas de Unix en ms
  // (~1,79e12) y el `int` de QML son 32 bits CON signo, así que `Date.now()` en
  // un `int` da la vuelta y la cuenta se descuadra al instante.
  property real now: 0
  property real _startedAt: 0
  property real _frozen: 0
  readonly property real elapsedMs: root._frozen
    + (root.recording && !root.paused ? Math.max(0, root.now - root._startedAt) : 0)
  readonly property string displayText: root.fmt(root.elapsedMs)
  readonly property string hintText: root.error !== "" ? Lang.tr("rec.st.error")
    : root._joining ? Lang.tr("rec.st.joining")
    : root.recording ? (root.paused ? Lang.tr("rec.st.paused") : Lang.tr("rec.st.recording"))
    : root.finished ? Lang.tr("rec.st.done")
    : Lang.tr("rec.st.ready")

  // El tick (200 ms, solo mientras graba): sin él la cuenta del pill no
  // puede moverse. En pausa se para, porque el tiempo congelado no cambia.
  Timer {
    id: tick
    interval: 200
    repeat: true
    running: root.recording && !root.paused
    onTriggered: root.now = Date.now()
  }

  // mm:ss, y h:mm:ss a partir de la hora. El mismo que el del temporizador
  // (util/Dates.js, `fmtDur`): un `.js` no tiene estado, así que compartirlo
  // no acopla singletons.
  function fmt(ms: real): string { return Dates.fmtDur(ms) }

  // Solo el nombre del fichero, para el panel de control: la ruta entera no
  // cabe en 260 px y lo único que identifica el vídeo es cuándo empezó.
  readonly property string fileName: {
    var f = String(root.currentFile)
    var i = f.lastIndexOf("/")
    return i >= 0 ? f.substring(i + 1) : f
  }

  // ── ¿Está wf-recorder? ─────────────────────────────────────────────────────
  // Se comprueba UNA vez al arrancar y se vuelve a comprobar si en algún
  // momento hace falta (el usuario puede instalarlo sin recargar la shell). Sin
  // esto el panel dejaría un botón que no hace nada y ningún sitio donde decir
  // por qué, que es la peor forma de fallar.
  property bool probed: false
  property bool available: false

  // Proceso encapsulado (StdioProcess).
  StdioProcess {
    id: probeProc
    command: ["sh", "-c", "command -v wf-recorder"]
    onFinished: (out, code) => {
      root.available = code === 0
      root.probed = true
    }
  }

  function probe(): void {
    if (probeProc.running)
      return
    probeProc.command = ["sh", "-c", "command -v wf-recorder"]
    probeProc.start()
  }

  // Lo que el panel muestra cuando falta el codificador: el comando exacto,
  // para que no haya que ir a buscarlo. No es un aviso bonito: es la instrucción.
  readonly property string installHint: "sudo pacman -S wf-recorder"

  Component.onCompleted: {
    root.probe()
  }

  // ── Cómo se llama a `sh` con un valor de settings ──────────────────────────
  // La carpeta la elige el usuario en un ajuste, así que va entre comillas
  // simples por si algún día lleva espacios o un apóstrofe. Sin esto, un
  // `mkdir -p ~/Mis Vídeos` reventaría el comando entero.
  // Escapado para `sh -c` (util/Shell.js, única fuente; ver su cabecera).
  function shellQuote(s: string): string { return Shell.shq(s) }

  // ── El proceso de grabación ────────────────────────────────────────────────
  // Buffer de stderr: wf-recorder explica por ahí sus fallos ("Couldn't find
  // requested output", "compositor running on different device") y sin leerlos
  // el panel solo podría decir "no grabó", que no ayuda a arreglar nada. Se
  // guarda lo último, que es lo que suele ser el error de verdad.
  property string _errBuf: ""

  Process {
    id: recProc
    command: []
    stderr: SplitParser {
      // Puede llegar antes de que exista el id tras un reload del componente
      // (mismo motivo que en Network._actionBuffer).
      onRead: (d) => {
        if (root._errBuf !== undefined) root._errBuf += d + "\n"
      }
    }
    onExited: (code, status) => root._onExited(code)
  }

  // Parar con SIGINT (2) y no con `running = false`: wf-recorder trata SIGINT
  // como parada GRACIOSA y remata el fichero (main.cpp:39, la lista
  // GRACEFUL_TERMINATION_SIGNALS = SIGTERM/SIGINT/SIGHUP), mientras que matar el
  // proceso a lo bruto dejaría un .mp4 sin cabecera y por tanto inservible.
  // El `running = false` de Quickshell manda SIGTERM y luego SIGKILL sin
  // esperar: sirve como red, no como vía normal.
  Timer {
    id: hardStop
    interval: 3000
    onTriggered: {
      if (recProc.running)
        recProc.running = false
    }
  }

  // ── Arranque ────────────────────────────────────────────────────────────────
  // El lado más pequeño que se puede grabar, en cada uno de los dos lados. Por
  // debajo, el codificador de la GPU no abre el grafo: `-c h264_vaapi` se va con
  // el 255 y un «Failed to configure graph filter: Invalid argument» (o con un
  // «avcodec_open2 failed»), que no dice nada de la ventana que se eligió, así que
  // el lado se comprueba aquí, antes de lanzar nada. Medido en esta máquina: con
  // 16 px en cualquiera de los dos lados falla (16x16, 16x24, 24x16, 32x16, 16x64,
  // 2x512) y con 18 funciona en los dos (18x18, 22x22, 400x18, 874x40, 200x60).
  readonly property int _minSide: 18

  // Geometría GLOBAL en formato wf-recorder ("x,y WxH"), o "" para pantalla
  // completa. Se recibe YA en global desde Screenshot, que es quien tiene los
  // offsets del output, para que este servicio no sepa nada del overlay: si
  // dependiera de Screenshot, los dos singletons se conocerían y un cambio en
  // la geometría de la captura rompería la grabación sin que se notice.
  property string _geom: ""

  // Id de la ventana de niri que se va a grabar, o -1. En modo ventana la captura
  // NO la hace wf-recorder: la hace niri por screencast, con el binario del repo
  // (scripts/niri-window-rec), porque es lo único que SIGUE a la ventana —se
  // mueve, cambia de escritorio, se redimensiona— en vez de grabar un rectángulo
  // congelado. Todo el porqué, medido, está en el README ("Grabar una ventana").
  property int _winId: -1

  // ¿Esta grabación va por el camino nativo? Lo decide el id y no el ajuste: sin
  // id no hay ventana a la que agarrarse (Screenshot puede llegar aquí con -1 si
  // no había ninguna bajo el cursor) y se cae al rectángulo de wf-recorder, que
  // es el camino de siempre. Se resuelve por grabación y no una vez, porque
  // `_winId` se rearma en cada `start`/`startRegion`.
  readonly property bool _native: root._winId > 0

  function start(): void {
    if (root.recording) {
      root.togglePause()
      return
    }
    if (root._joining)
      return
    if (root.finished) root.dismiss()
    if (!root.available) {
      root.probe()
      root.error = Lang.tr("rec.err.norec")
      return
    }
    root._geom = ""
    root._winId = -1
    root._begin()
  }

  // Los dos caminos con overlay. Se llaman desde el temporizador de Screenshot,
  // que ya dejó pasar el margen para que el overlay desaparezca.
  // `clipped`: Screenshot acortó el rectángulo porque se salía de la pantalla
  // (ver pickLaunch). No cambia lo que se graba —el recorte ya viene hecho—,
  // solo cómo se explica cuando además es demasiado pequeño para grabar.
  function startRegion(gx: int, gy: int, w: int, h: int, clipped: bool): void {
    if (!root._canLaunch())
      return
    // Una ventana o una zona por debajo del mínimo no es una grabación corta: no
    // hay grabación. Se avisa en el panel y se vuelve a él —que es justo lo que
    // hace cancelar la elección con Escape— en vez de dejar caer un wf-recorder
    // con un error de ffmpeg que no explica el motivo. La cifra del mensaje sale
    // de la misma comprobación, para que no se puedan separar.
    if (w < root._minSide || h < root._minSide) {
      // "Demasiado pequeña" a secas sería mentira si lo que pasa es que la
      // ventana se sale de la pantalla: el motivo dice si la arregla moverla o
      // encogerla. Y si no se ve NADA de ella (0 px de solape con cualquier
      // pantalla) ni «se ve 0x0» ni «demasiado pequeña» dicen nada, que está
      // fuera de la pantalla.
      root.error = clipped
        ? (w <= 0 || h <= 0
          ? Lang.tr("rec.err.outside")
          : Lang.trf("rec.err.partial", { w: w, h: h }))
        : (root.isWindow ? Lang.tr("rec.err.thatWindow") : Lang.tr("rec.err.thatArea"))
          + " " + Lang.trf("rec.err.tooSmall", { m: root._minSide })
      root.openMenu()
      return
    }
    root._winId = -1
    root._geom = root._geomStr(gx, gy, w, h)
    root._begin()
    // Ya grabando: el aviso va por el servidor de notificaciones y no por el
    // panel, que `_begin` acaba de recoger. Una vez por grabación; aquí no hay
    // vigilancia que pueda repetirlo, pero el flag evita mandarlo dos veces si
    // alguien llama dos veces con el mismo rectángulo.
    if (clipped)
      root.noteClipped()
  }

  // Ventana elegida en el selector. A diferencia de `startRegion`, aquí NO se pasa
  // por las comprobaciones de tamaño ni de recorte: con el camino nativo no hay
  // `-g` que acotar —niri graba la ventana entera aunque sea diminuta o se salga
  // de la pantalla—, así que «demasiado pequeña» y «se sale de la pantalla» no
  // describen nada. Lo que sí se guarda es el rectángulo acotado, por si el id no
  // vale (Screenshot puede llegar con -1): entonces `_cmd` lanza wf-recorder con
  // ese `-g` y el aviso de recorte vuelve a tener sentido.
  function startWindow(gx: int, gy: int, w: int, h: int, clipped: bool, winId: int): void {
    if (!root._canLaunch())
      return
    root._winId = winId
    root._geom = root._geomStr(gx, gy, w, h)
    root._begin()
    if (clipped && !root._native)
      root.noteClipped()
  }

  // La ventana vigilada ya no está donde se eligió. Lo llama Screenshot, que es
  // quien tiene el rectángulo de niri (esto solo guarda el "ya se ha avisado" y
  // avisa). En modo ventana esto YA NO SE LLAMA: la captura la hace niri y sigue
  // a la ventana (Screenshot no arranca la vigilancia si `_native`), así que
  // avisar de que se movió sería mentira. Queda para el camino de wf-recorder, el
  // del rectángulo congelado, donde el `-g` no puede seguir nada. Se dice UNA vez
  // por grabación: un aviso que se repite cada 120 ms mientras la ventana siga
  // moviéndose sería ruido, y el movimiento no se puede arreglar desde aquí.
  function noteWindowMoved(): void {
    if (root._native)
      return
    if (root.windowMoved)
      return
    root.windowMoved = true
    root.notify(Lang.tr("rec.app"), Lang.tr("rec.note.movedTitle"),
      Lang.tr("rec.note.movedBody"))
  }

  // La ventana elegida no cabe en la pantalla y el `-g` quedó acotado a la parte
  // que se ve (lo acota Screenshot, en pickLaunch). Se dice al arrancar, una vez,
  // por el servidor de notificaciones y no por el panel: `_begin` acaba de recoger
  // el panel, así que no hay a quién enseñárselo por ahí. No es un fallo —la
  // parte visible sí se graba bien— pero el vídeo no es la ventana entera, y sin
  // decir nada el usuario creería que sí.
  function noteClipped(): void {
    if (root.windowClipped)
      return
    root.windowClipped = true
    root.notify(Lang.tr("rec.app"), Lang.tr("rec.note.clippedTitle"),
      Lang.tr("rec.note.clippedBody"))
  }

  // Abrir el overlay de captura para ELEGIR qué grabar, en lugar de grabar ya.
  // Se delega en Screenshot (que ya tiene el arrastre y el picker de ventanas
  // hechos y probados) con `target = "rec"`, y no al revés: la geometría vuelve
  // aquí ya en coordenadas globales y como números, así que este servicio no
  // guarda ninguna referencia al overlay. Lo único que hay que acordarse es
  // cerrar el panel antes, o el pill se queda cargado mientras el overlay tapa la
  // pantalla.
  function beginSelect(): void {
    if (!root._canLaunch())
      return
    root.menuOpen = false
    Screenshot.openRec(root.isWindow ? "window" : "rect")
  }

  function _canLaunch(): bool {
    if (root.recording)
      return false
    // Pegando los trozos de la grabación anterior. Arrancar otra ahora
    // pisaría el `currentFile` y los temporales que ffmpeg está leyendo, y
    // el resultado sería un vídeo mixto de dos grabaciones distintas.
    if (root._joining)
      return false
    if (!root.available) {
      root.probe()
      root.error = Lang.tr("rec.err.norec")
      return false
    }
    return true
  }

  // La geometría que se le pasa a `-g`, con ancho y alto PARES. h264 va en croma
  // 4:2:0, o sea que el subconjunto es de 2×2 píxeles, así que un lado impar
  // acaba con el borde a medio píxel: el codificador lo rellena por dentro y el
  // fichero sale igual con el tamaño impar (medido: un 101x101 graba y sale
  // 101x101). Aun así se redondea, y ABAJO: perder el último píxel de un borde se
  // nota menos que grabarlo de más. El suelo de cada lado lo pone antes
  // `startRegion`, con `_minSide`, así que aquí no hace falta ninguno.
  function _geomStr(gx: int, gy: int, w: int, h: int): string {
    var ew = Math.floor(w / 2) * 2
    var eh = Math.floor(h / 2) * 2
    return Math.round(gx) + "," + Math.round(gy) + " " + ew + "x" + eh
  }

  // El nombre del fichero: "Recording from AAAA-MM-DD HH-MM-SS.mp4", el mismo
  // estilo que pone niri en sus capturas y que el usuario ya reconoce. Con
  // dos Grabaciones en el mismo segundo el segundo machaca al primero, que es un
  // caso tan raro que no merece un sufijo por el que la lista quede fea.
  //
  // `_pad2` es una FUNCIÓN con tipo, no una flecha: dentro de un cuerpo de
  // función esto ya es JavaScript y `(n: int) => …` no es JavaScript (qmllint lo
  // marca como error de sintaxis; el nombre de fichero saldría sin ceros o la
  // llamada fallaría del todo). Es el mismo `_pad2(n: int)` que usan Chrono y
  // ChronoPanel.
  function _pad2(n: int): string { return n < 10 ? "0" + n : "" + n }

  function _newFileName(): string {
    var d = new Date()
    var p = root._pad2
    return root.dir + "/Recording from " + d.getFullYear() + "-" + p(d.getMonth() + 1)
      + "-" + p(d.getDate()) + " " + p(d.getHours()) + "-" + p(d.getMinutes())
      + "-" + p(d.getSeconds()) + ".mp4"
  }

  // Marca compacta para nombrar los trozos temporales: sin espacios (van a un
  // fichero de texto que ffmpeg lee línea a línea) y con los mismos dígitos que
  // el nombre final, para que si queda un temporal de un crash se sepa de qué
  // grabación era. Se le añade el milisegundo porque dos grabaciones en el mismo
  // segundo NO comparten marca: cada `_begin` la recalcula.
  function _newStamp(): string {
    var d = new Date()
    var p = root._pad2
    return "" + d.getFullYear() + p(d.getMonth() + 1) + p(d.getDate())
      + "-" + p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds())
      + "-" + (Date.now() % 1000)
  }

  // Dónde escribe el proceso del trozo n. El 0 es `currentFile` (el nombre que ve
  // el usuario) y los siguientes van OCULTOS (`punto .rec-`) en la MISMA carpeta:
  // en el mismo sistema de ficheros el renombrado final es atómico y no copia
  // nada, y en /tmp (que aquí es tmpfs, o sea RAM) un vídeo de varios GB se
  // comerseía la memoria. Con `-safe 0` y comillas, el punto y los espacios del
  // path no dan problema al pegado.
  function _segPath(n: int): string {
    if (n === 0)
      return root.currentFile
    var i = root.currentFile.lastIndexOf("/")
    return root.currentFile.substring(0, i) + "/.rec-" + root._stamp + "-" + n + ".mp4"
  }

  // Un `sh` que hace las dos cosas de las que depende el arranque y que no
  // merece un salto asíncrono cada una: crear la carpeta (por si no existe) y
  // decir qué output está enfocado. El segundo es lo que se le pasa a `-o`:
  // sin él, con más de un monitor wf-recorder abre un MENÚ INTERACTIVO para
  // preguntar cuál, que en una shell sin terminal se queda esperando a un
  // teclado que nunca llega.
  property string _prepOut: ""

  Process {
    id: prepProc
    command: []
    stdout: SplitParser {
      onRead: (d) => {
        if (root._prepOut !== undefined) root._prepOut += d
      }
    }
    onExited: (code, status) => root._launch()
  }

  function _begin(): void {
    root.error = ""
    root.windowMoved = false
    root.windowClipped = false
    root.currentFile = root._newFileName()
    root._frozen = 0
    root.now = Date.now()
    root._startedAt = root.now
    root.paused = false
    root.finished = false
    root._errBuf = ""
    root._output = ""
    root._prepOut = ""
    root.recording = true
    root.active = true
    // Estado de trozos: el primero va a `currentFile` y no hay temporales aún.
    root._extraSegs = []
    root._segIndex = 0
    root._segFile = root.currentFile
    root._stopReq = false
    root._joining = false
    root._step = ""
    // El micrófono de esta grabación no hereda nada de la anterior: ni sus
    // trozos, ni su error (que se avisa al final), ni el listo de un ffmpeg que
    // se hubiera quedado rematando.
    root._micSegs = []
    root._micSegN = 0
    root._micErr = ""
    root._micErrBuf = ""
    root._micFile = ""
    root._micAsked = false
    root._micPending = false
    root._micWait = false
    // Lo que escribieron los pegados también se limpia. Si el de la grabación
    // anterior falló y esta no lo falla, el aviso de esta acababa contando lo de
    // aquella, con un fichero que ya ni existe: medido, un «Dice ffmpeg» nombrando
    // el .mp4 de la grabación anterior, que el `rm` de esta ya se había llevado.
    root._joinErr = ""
    root._muxErr = ""
    root._stamp = root._newStamp()
    // El panel del pill (config o control) se recoge y el pill se queda con la
    // cara de la grabación, igual que la cuenta al encenderse: lo que se enciende
    // es lo que se ha pedido mirar. Antes esto era un relevo de 4 s, una
    // confirmación de que había arrancado, y con la cara a elección ya no hacía
    // falta: la cara se queda mientras la grabación siga viva, y al pararla se
    // lleva el ✓ tres segundos y vuelve a donde hubiera (ver `_settle`).
    root.menuOpen = false
    root.expanded = false
    Faces.pick(1)
    // `prepProc` no debería estar corriendo (mientras tanto `recording` ya es
    // `true` y nadie más llama a `_begin`), pero si lo estuviera se CORTA en vez
    // de salirse: volver con `recording` a true y sin proceso dejaría la
    // pill en «Grabando» para siempre, con el reloj corriendo y ningún
    // wf-recorder detrás.
    if (prepProc.running)
      prepProc.running = false
    prepProc.command = ["sh", "-c",
      "mkdir -p " + root.shellQuote(root.dir) + " && niri msg -j focused-output"]
    prepProc.running = true
  }

  // Nombre del output enfocado, extraído del JSON de niri. Se coge del primer
  // `"name"` porque es el del objeto raíz (niri msg -j focused-output devuelve
  // UN solo output, no la lista entera).
  property string _output: ""

  // De dónde sale el «audio del sistema», y por qué hay que NOMBRARLO: la `-a` de
  // wf-recorder, sin dispositivo, se abre en el ORIGEN por defecto de Pulse —el
  // micrófono— y no en el monitor del altavoz. Medido aquí: con el micro muteado,
  // `-a` a secas deja la pista de audio EN SILENCIO mientras el altavoz tenía
  // música, y `-a@DEFAULT_AUDIO_SINK@.monitor` mete la música. Así que antes esta
  // línea grababa la voz con el micro apagado y no grababa nunca el audio del
  // sistema: los dos ajustes al revés de lo que dicen, y con el micro puesto las
  // dos pistas eran el mismo micrófono, oía que se oía dos veces.
  //
  // El `@DEFAULT_AUDIO_SINK@.monitor` lo resuelve WirePlumber al abrir el
  // dispositivo, así que no hace falta saber el nombre de la tarjeta —que además cambia
  // de máquina— ni el idioma con el que la describe. El otro nombre que también
  // funciona es la descripción exacta del monitor, y esa sí depende de las dos
  // cosas. El backend que no funciona es el nativo (ver
  // Settings.defaultRecordAudioBackend), con dispositivo o sin él.
  readonly property string _audioDev: "@DEFAULT_AUDIO_SINK@.monitor"

  // La orden que se lanza de verdad. `-f` es el TROZO que toca, no `currentFile`:
  // tras una pausa son ficheros distintos, y el 0 es justamente `currentFile`.
  function _cmd(): var {
    if (root._native)
      return root._niriCmd()
    var cmd = ["wf-recorder", "-f", root._segFile, "-c", "h264_vaapi"]
    // Sin fotogramas B: el h264 por VAAPI del Intel no los produce (ver cabecera).
    cmd.push("-b", "0")
    cmd.push("-r", String(root.fps))
    if (root._output !== "") cmd.push("-o", root._output)
    // `-a<monitor>`, `--audio-backend`, los DOS, y el dispositivo PEGADO a la `-a`
    // y no suelto: sin `-a` wf-recorder no abre ningún stream de audio (probado:
    // el .mp4 sale con una pista y sin la otra, y sin decir nada), y sin el
    // dispositivo esa pista es el micrófono (ver `_audioDev`). El backend es "pulse"
    // a propósito, no el obvio — ver Settings.defaultRecordAudioBackend.
    if (root.audio) cmd.push("-a" + root._audioDev, "--audio-backend=" + root.audioBackend)
    if (root._geom !== "") cmd.push("-g", root._geom)
    return cmd
  }

  // La orden del camino nativo. El binario hace las tres cosas: pide a niri el
  // screencast de ESA ventana, consume el nodo de PipeWire y codifica con
  // ffmpeg. Se le dan las mismas piezas que a wf-recorder —el fichero del trozo y
  // los fotogramas— y el audio del sistema lo mete él en su propio ffmpeg (por eso
  // va `--audio` en vez del `-a` y del backend), así que el micrófono sigue por su
  // cuenta (ver `_startMic`) y el pegado final no cambia ni una línea. No lleva
  // `-g`: el rectángulo no se usa, niri graba la ventana y la sigue.
  function _niriCmd(): var {
    var cmd = [Quickshell.shellPath("scripts/niri-window-rec"),
      "--window", String(root._winId),
      "--output", root._segFile,
      "--fps", String(root.fps)]
    if (root.audio) cmd.push("--audio", root._audioDev)
    else cmd.push("--no-audio")
    return cmd
  }

  function _launch(): void {
    var m = /"name"\s*:\s*"([^"]+)"/.exec(root._prepOut)
    root._output = m ? m[1] : ""
    root._prepOut = ""
    recProc.command = root._cmd()
    recProc.running = true
    root._startMic()
  }

  // ── Parar / pausar / descartar ─────────────────────────────────────────────
  function stop(): void {
    if (!root.recording)
      return
    // Se marca ANTES de nada, porque es lo que le dice a `_onExited` si este fin
    // de proceso es «se acabó la grabación» o «pausa, sigue luego». Sin esto, parar
    // desde la pausa no se distinguiría de una pausa más.
    root._stopReq = true
    if (!recProc.running) {
      // Se paraba desde la pausa, así que no hay ningún proceso vivo: no hay nada
      // que rematar, solo cerrar la grabación con lo que haya.
      root._onExited(0)
      return
    }
    hardStop.restart()
    // SIGINT y solo SIGINT. Ya no hace falta el SIGCONT de antes, porque el
    // proceso nunca se congela: pausar lo que se hace es terminarlo con gracia.
    recProc.signal(2)
    // El micrófono se cierra EN PARALELO, no cuando wf-recorder avise: si se
    // cerrara después, cada trozo de audio acabaría unos milisegundos más largo
    // que su trozo de imagen y el retraso se sumaría de pausa en pausa.
    root._stopMic()
  }

  function pause(): void {
    if (!root.recording || root.paused)
      return
    root._frozen = root.elapsedMs
    root.now = Date.now()
    root.paused = true
    // El reloj se congela aquí con su propio `_frozen` (nunca se acumula tiempo),
    // y el proceso se CIERRA: `onExited` lo mete en la lista de trozos y la grabación
    // sigue viva, a la espera. `paused` a true antes de la señal es lo que permite a
    // `_onExited` distinguir este caso de una parada.
    root._stopMic()
    if (recProc.running) {
      hardStop.restart()
      recProc.signal(2)
    }
  }

  function resume(): void {
    if (!root.recording || !root.paused)
      return
    root._startedAt = Date.now()
    root.now = root._startedAt
    root.paused = false
    // Se reabre con un trozo NUEVO. El nombre del output ya se sabe (`_output`
    // se resolvió al arrancar), así que no hace falta pasar otra vez por el
    // `niri msg` de `prepProc`: se lanza directamente.
    root._startSegment()
  }

  function togglePause(): void {
    if (root.paused) root.resume()
    else root.pause()
  }

  // Parar o reanudar, como el botón grande del panel y el camino rápido.
  function toggleRun(): void {
    if (root.recording) {
      if (root.finished) root.dismiss()
      else root.stop()
    } else root.start()
  }

  // Descartar el aviso de "guardado": el pill deja de enseñar el ✓ y no queda
  // nada que cerrar. Solo se lleva el aviso (`Faces.endRelay()`), NO la elección
  // de la rueda: `start()` pasa por aquí cada vez que se empieza a grabar otra
  // vez, y con `Faces.clear()` una cara elegida con la rueda se perdía sin que
  // nadie la hubiera vuelto a tocar.
  function dismiss(): void {
    // Grabando, esto NO se hace. Sin este guardia se llegaba a un estado que no
    // existe: el proceso seguía vivo escribiendo un fichero al que la shell ya
    // no tenía dueño, y el reloj se ponía a cero (`_frozen`) con la grabación en
    // marcha. Por la interfaz no se llega —los botones solo llaman a `dismiss()`
    // con la grabación parada, y `toggleRun` también— pero por IPC sí, y un
    // `rec dismiss` a destiempo deja un .mp4 sin cabecera.
    if (root.recording)
      return
    // Con ffmpeg escribiendo el resultado, cerrar el panel aquí solo serviría
    // para dejarle un temporal a medias, así que se espera a que termine.
    if (root._joining)
      return
    Faces.endRelay()
    root.expanded = false
    root.menuOpen = false
    root.active = false
    root.finished = false
    root.paused = false
    root._frozen = 0
    root.now = 0
    // Red de seguridad para los temporales: si la shell se recargó con una
    // grabación a medias, los `.rec-*` se quedan en la carpeta de vídeos sin
    // Dueño que los borre. Nada que limpiar en el caso normal.
    if (root._extraSegs.length > 0)
      root._cleanupSegs()
  }

  // ── Fin del proceso ────────────────────────────────────────────────────────
  // Un mismo final de proceso significa dos cosas muy distintas, y confundirlas
  // es lo que rompe la pausa: «se acabó la grabación» o «pausa, sigue luego».
  // Lo decide `_stopReq` (lo pidió el usuario) contra `paused` (la dejó el
  // usuario a medias), y en el segundo caso la grabación sigue viva.
  function _onExited(code: int): void {
    hardStop.stop()
    if (recProc.running)
      return   // carrera: aún no ha terminado de verdad
    var msg = root._errBuf
    root._errBuf = ""
    var isStop = root._stopReq
    var isPause = root.paused && !isStop

    // Red de seguridad del micrófono: si el proceso de vídeo se acabó sin que
    // nadie hubiera pedido cerrar el del micro —un fallo suyo, no un parar ni una
    // pausa, que ya lo hacen en paralelo— se le pide cerrar aquí. Sin esto, un
    // wf-recorder que muriera por lo que fuera dejaría un ffmpeg grabando el
    // micrófono para siempre, en un archivo que ya nadie mira.
    if (!root._micAsked)
      root._stopMic()

    // El trozo cerrado entra en la lista solo si wf-recorder lo remató bien: un
    // trozo al que el `hardStop` remató con SIGKILL se queda sin cabecera y
    // rompería el pegado, así que mejor perderlo que contaminar el vídeo final.
    // OJO: también entra el ÚLTIMO, el que cierra la parada final. Si solo se
    // recogiera en la rama de pausa, el trozo con el que se paró se quedaría fuera
    // del pegado y se perdería justo el final de la grabación.
    if (isPause) {
      if (code === 0)
        root._commitSegment()
      else
        root.error = Lang.trf("rec.err.chunk", { e: root._exitPhrase(code) })
      root._segFile = ""
      root.paused = true
      return   // la grabación NO termina aquí
    }

    // Aquí sí se acabó. El reloj se congela ANTES de tocar `recording`, porque
    // `elapsedMs` solo suma el tramo en curso mientras `recording` sea true: si
    // se limpiara antes, la cuenta se quedaría en el último `_frozen` y perdería
    // desde el último tick. En pausa da igual: `_frozen` ya está congelado.
    root._frozen = root.elapsedMs
    root.now = Date.now()
    root.recording = false
    root.paused = false
    // El último trozo entra aquí, y no en la rama de pausa de arriba: es el
    // que se cierra al parar, así que si no se perdía del pegado.
    if (code === 0)
      root._commitSegment()
    root._segFile = ""

    // El micrófono va un paso por detrás: se le pidió cerrar en paralelo, pero
    // ffmpeg tarda un par de cientos de ms en rematar el m4a y escribir su
    // cabecera, así que aquí puede seguir vivo. Decidir el pegado AHORA sería
    // mirar una lista a medias —y el micrófono se perdería siempre, que es
    // justo lo que pasaba antes de esto—, así que la decisión se le cede: la
    // toma el `onExited` del micro en cuanto cierre, con estos tres números
    // guardados. Sin micrófono, o ya cerrado, se decide al momento.
    if (micProc.running) {
      root._micWait = true
      root._waitCode = code
      root._waitMsg = msg
      return
    }
    root._decideFinal(code, msg)
  }

  // La decisión final: qué se hace con los trozos que han quedado y si la
  // grabación está buena. Va separada de `_onExited` solo porque pueden llamarla
  // dos sitios —el cierre del vídeo y el del micrófono— y porque la respuesta
  // tiene que ser la misma en los dos.
  function _decideFinal(code: int, msg: string): void {
    root._micWait = false
    // Un trozo de micrófono menos que un trozo de vídeo significa que un ffmpeg no
    // llegó a abrirse. Ese audio no se pega: iría corrido respecto a la imagen en
    // medio de la grabación, que es peor que no tener voz, y el motivo se le dice
    // al usuario en el aviso del final.
    if (root._micSegs.length > 0 && root._micSegs.length !== root._segIndex + 1)
      root._micErr = "el micrófono no grabó todos los trozos"

    // Ahora sí, el pegado. Varios trozos de vídeo → hay que unirlos antes de decir
    // que está guardado. Y con micrófono hay pegado aunque no haya pausas, porque
    // su audio va en un archivo aparte y hay que meterlo dentro del mp4. Con uno
    // solo y sin micrófono no hay nada que hacer: `currentFile` YA es el vídeo
    // final y está escrito, porque el primer trozo va directo a él.
    if (root._extraSegs.length > 0)
      root._step = "concatVideo"
    else if (root._micOk())
      root._step = "mux"
    else
      root._step = ""
    if (root._step !== "") {
      root._joining = true
      root._startStep()
      return
    }
    root._joining = false
    root._settle(code === 0, root._failMsg(code, msg))
  }

  // Guardar el trozo ya cerrado. El 0 no se guarda: es `currentFile`, que es
  // donde va a acabar el vídeo, y moverlo a un temporal para volver a moverlo
  // sería gastar una copia de varios GB para no ganar nada.
  function _commitSegment(): void {
    if (root._segIndex > 0)
      root._extraSegs.push(root._segFile)
  }

  // Abrir el siguiente trozo. No pasa por `prepProc`: el output enfocado ya se
  // sabe desde el arranque, y una pausa no lo cambia.
  function _startSegment(): void {
    if (!root.recording)
      return
    root._errBuf = ""
    root._segIndex = root._extraSegs.length + 1
    root._segFile = root._segPath(root._segIndex)
    recProc.command = root._cmd()
    recProc.running = true
    root._startMic()
  }

  // ── El micrófono ───────────────────────────────────────────────────────────
  // wf-recorder 0.6 solo sabe grabar UN origen de audio: su `-a` lleva un
  // origen opcional y no hay segundo stream (medido en `wf-recorder --help`).
  // Así que el micrófono NO cabe en su `-a` y se captura en paralelo con un
  // ffmpeg al origen por defecto de Pulse, que aquí es pipewire-pulse: el mismo
  // camino que ya usa el resto del audio de la shell. Luego se mete dentro del
  // mp4 (ver "Pegado de los trozos").
  //
  // Un archivo POR TROZO de vídeo, no uno para toda la grabación, y por un
  // motivo concreto: si un único audio atravesara las pausas, al pegarlo se iría
  // retrasando respecto a la imagen justo en los trozos que importan. Con un
  // archivo por trozo el pegado es 1:1 y además el demuxer concat los junta sin
  // recodificar, igual que los de vídeo.
  //
  // El ffmpeg se para con SIGINT, como wf-recorder, porque es lo que hace que
  // remate el m4a y lo deje reproducible; a lo bruto el archivo no tiene
  // cabecera (medido: el mismo comando, `kill` en vez de `SIGINT`, y sale un
  // m4a que ffprobe no lee).
  property string _micFile: ""    // lo que está escribiendo ESTE ffmpeg
  property string _micErr: ""     // por qué no hay micrófono que pegar (o avisar)
  property bool _micAsked: false  // ya se le pidió cerrar: no se le vuelve a pedir
  property bool _micPending: false// hay un segmento esperando a que termine el otro
  property var _micSegs: []       // trozos de micrófono ya cerrados, en orden
  // El número de archivo del micro es PROPIO, no el del trozo de vídeo. Con el
  // interruptor se puede quitar y volver a poner el micro dentro de un mismo
  // trozo (ver `setMic`), y entonces el segundo ffmpeg necesita un archivo
  // nuevo: con `-y` machacaría el audio ya grabado de ese trozo, que además no se
  // puede guardar porque su principio no coincide con el del vídeo. Con dos
  // archivos donde el final espera uno, `_decideFinal` ya marca la grabación como
  // incompleta y avisa, que es lo único honesto que se puede hacer con una voz a
  // medias.
  property int _micSegN: 0
  // El cierre del vídeo se quedó esperando a este ffmpeg para decidir el pegado
  // (ver `_onExited`): con sus tres números guardados, porque el código de salida
  // y el texto de error son los del wf-recorder y aquí no hay donde volver a
  // mirar-los.
  property bool _micWait: false
  property int _waitCode: 0
  property string _waitMsg: ""

  function _micPath(n: int): string {
    var i = root.currentFile.lastIndexOf("/")
    return root.currentFile.substring(0, i) + "/.rec-" + root._stamp + "-mic-" + n + ".m4a"
  }

  property string _micErrBuf: ""

  Process {
    id: micProc
    command: []
    stderr: SplitParser {
      // El "\n" no es decorativo: SplitParser entrega UNA línea por onRead y
      // NUNCA devuelve el delimitador (ver Screenshot._winLines), así que sin
      // devolverlo a mano el stderr se queda todo pegado y `_shortError` —que
      // saca la última línea separando por "\n"— devolvería el párrafo entero
      // como si fuera una línea: un muro de texto en el aviso del final.
      onRead: (d) => {
        if (root._micErrBuf !== undefined) root._micErrBuf += d + "\n"
      }
    }
    onExited: (code, status) => {
      var f = root._micFile
      root._micFile = ""
      // El archivo se apunta SIEMPRE, cerrara bien o mal: está en disco y hay que
      // borrarlo pase lo que pase. Y el código de salida NO se mira para nada,
      // porque medido aquí no dice si el m4a vale: el mismo comando rematado con
      // SIGINT —que sí deja un archivo que ffprobe lee— sale con 255, una fuente
      // que no existe sale con 0 sin dejar archivo, y un error de verdad sale con
      // 254. El que juzga el archivo es el pegado: si un m4a está roto o vacío,
      // el demuxer concat falla ahí y se avisa con lo que diga ffmpeg, que es
      // justo el mensaje útil. Decidirlo antes sería rechazar voz buena.
      if (f !== "")
        root._micSegs.push(f)
      // Si llegó a pedir este trozo antes de que cerrara el anterior, se arranca
      // ahora en vez de perderlo: es el caso de una pausa y un reanudar muy
      // seguidos, y perder la voz por eso sería más raro que el retraso de unos
      // milisegundos que introduce.
      if (root._micPending) {
        root._micPending = false
        root._startMic()
      }
      // Y si era el ÚLTIMO trozo, el cierre del vídeo estaba esperando a que este
      // m4a estuviera cerrado para decidir el pegado (ver `_onExited`).
      if (root._micWait && !micProc.running && !root.recording)
        root._decideFinal(root._waitCode, root._waitMsg)
    }
  }

  function _startMic(): void {
    if (!root.mic)
      return
    if (micProc.running) {
      root._micPending = true
      return
    }
    root._micErrBuf = ""
    root._micFile = root._micPath(root._micSegN++)
    root._micAsked = false
    // `-f pulse` con el origen por defecto: el protocolo de PulseAudio, que
    // pipewire-pulse habla igual que el de toda la vida (medido aquí: 3 s de
    // captura y un aac de 48 kHz estéreo que ffprobe lee sin quejarse). El
    // backend del ajuste NO se mira aquí: ese solo le vale a wf-recorder, que
    // habla con PipeWire por su propia API.
    micProc.command = ["ffmpeg", "-v", "error", "-y", "-f", "pulse", "-i", "default",
      "-c:a", "aac", "-b:a", "192k", root._micFile]
    micProc.running = true
  }

  function _stopMic(): void {
    if (!micProc.running || root._micAsked)
      return
    root._micAsked = true
    micProc.signal(2)
  }

  // ¿Hay micrófono completo y sano que pegar? Solo se mira al final, cuando ya
  // no hay Grabador al que pegarle: con la grabación en marcha el audio va en su
  // propio archivo y no hay nada que hacer con él.
  function _micOk(): bool {
    return root.mic && root._micErr === "" && root._micSegs.length > 0
  }

  // ── Pegado de los trozos ───────────────────────────────────────────────────
  // ffmpeg concat a `-c copy`: no recodifica, solo va moviendo paquetes, así que
  // un vídeo de 2 GB se une en segundos. La lista se escribe en base64 con el
  // mismo truco que Settings.save(), porque son rutas de usuario (con acentos y
  // espacios) y una comilla de más rompería la línea del `file '...'`.
  //
  // Son hasta DOS pasos encadenados, y el segundo solo se lanza si hizo falta el
  // primero: unir los trozos de vídeo y meterle encima el audio del micrófono.
  // Lo normal —una grabación sin pausas y sin micrófono— no paga ninguno, porque
  // el primer trozo va directo a `currentFile`. `step` va diciendo cuál es el que
  // toca, para que cada proceso sepa al terminar si le queda otro o ya es hora
  // de cerrar.
  function _startStep(): void {
    if (root._step === "concatVideo")
      root._writeConcatList()
    else if (root._step === "mux")
      root._writeMicList()
  }

  // Un pegado terminó bien: ¿queda el otro o se cierra? Solo el de vídeo puede
  // encadenar con otro, y es el caso de una grabación con pausas y con micrófono:
  // primero los trozos de imagen, y el audio del micro encima del resultado.
  function _advance(): void {
    if (root._step === "concatVideo" && root._micOk()) {
      root._step = "mux"
      root._writeMicList()
      return
    }
    root._step = ""
    root._joining = false
    root._settle(true, "")
  }

  readonly property string _concatList: {
    var s = root.currentFile.substring(0, root.currentFile.lastIndexOf("/"))
    return s + "/.rec-" + root._stamp + ".txt"
  }

  property string _listB64: ""

  function _writeConcatList(): void {
    root._listB64 = root._listBody([root.currentFile].concat(root._extraSegs))
    listProc.running = true
  }

  // La lista del demuxer concat, en base64. La comparten el pegado de vídeo y el
  // del micrófono: los dos son «una línea `file '...'` por trozo», y por eso no
  // son dos formatos sino dos llamadas.
  function _listBody(files: var): string {
    var body = ""
    for (var i = 0; i < files.length; i++)
      body += "file '" + root._quoteConcatPath(files[i]) + "'\n"
    return B64.encode(body)
  }

  // El demuxer concat admite la ruta entre comillas simples, y para un apóstrofo
  // literal dentro hay que cerrar, escapar y reabrir. Con esto, un directorio
  // llamado "Mis Vídeos" o "don't" no rompe el pegado.
  function _quoteConcatPath(p: string): string {
    return String(p).replace(/'/g, "'\\''")
  }

  Process {
    id: listProc
    command: ["sh", "-c",
      "printf '%s' " + root.shellQuote(root._listB64) + " | base64 -d > "
      + root.shellQuote(root._concatList)]
    onExited: (code, status) => {
      if (code !== 0) {
        root._joining = false
        root._settle(false, "no se pudo escribir la lista de trozos")
        return
      }
      joinProc.running = true
    }
  }

  // El pegado escribe en un temporal y luego se renombra encima de `currentFile`
  // (mismo directorio, así que el renombrado es atómico y no copia). Si ffmpeg
  // fallara, `currentFile` sigue siendo el primer trozo: se conserva lo grabado
  // en vez de dejar un .mp4 vacío o corrupto.
  readonly property string _joined: {
    var s = root.currentFile.substring(0, root.currentFile.lastIndexOf("/"))
    return s + "/.rec-" + root._stamp + "-join.mp4"
  }

  property string _joinErr: ""

  Process {
    id: joinProc
    command: ["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0",
      "-i", root._concatList, "-c", "copy", root._joined]
    stderr: SplitParser {
      // El "\n" no es decorativo: SplitParser entrega UNA línea por onRead y
      // NUNCA devuelve el delimitador (ver Screenshot._winLines), así que sin
      // devolverlo a mano el stderr se queda todo pegado y `_shortError` —que
      // saca la última línea separando por "\n"— devolvería el párrafo entero
      // como si fuera una línea: un muro de texto en el aviso del final.
      onRead: (d) => {
        if (root._joinErr !== undefined) root._joinErr += d + "\n"
      }
    }
    onExited: (code, status) => {
      if (code === 0) {
        // Lo primero que hace el pegado de vídeo es poner el resultado en su
        // sitio: el paso del micrófono entra sobre `currentFile` YA|United, porque
        // ffmpeg no puede escribir encima del archivo que está leyendo.
        root._mvFrom = root._joined
        mvProc.running = true
        return
      }
      root._joining = false
      // No es un fallo de grabación: los trozos se grabaron bien, lo que falló
      // fue pegarlos. Se dice tal cual, CON el error de ffmpeg delante, porque
      // sin él el usuario solo lee "no se pudieron unir" y no tiene nada que
      // arreglar. Y el primer trozo se queda en su sitio: algo grabado es
      // mejor que un error a secas.
      root._settle(false, "no se pudieron unir los trozos; queda el primero. Dice ffmpeg: "
        + root._shortError(root._joinErr))
    }
  }

  // ── Pegado del micrófono ───────────────────────────────────────────────────
  // Meter su audio dentro del mp4, SIN recodificar (`-c copy`): el del sistema ya
  // sale aac y el del micro también, así que en un mp4 caben los dos sin tocar un
  // solo paquete. `-map 0:a?` con el interrogante porque con el audio del sistema
  // apagado ese mapa no tiene a qué apuntar y sin el interrogante ffmpeg aborta
  // (medido). El demuxer concat como segunda entrada es lo que junta los trozos
  // de micrófono: así no hace falta un archivo intermedio ni un pegado aparte.
  readonly property string _micList: {
    var s = root.currentFile.substring(0, root.currentFile.lastIndexOf("/"))
    return s + "/.rec-" + root._stamp + "-mic.txt"
  }

  readonly property string _muxed: {
    var s = root.currentFile.substring(0, root.currentFile.lastIndexOf("/"))
    return s + "/.rec-" + root._stamp + "-mux.mp4"
  }

  property string _micListB64: ""

  function _writeMicList(): void {
    root._micListB64 = root._listBody(root._micSegs)
    micListProc.running = true
  }

  property string _muxErr: ""

  Process {
    id: micListProc
    command: ["sh", "-c",
      "printf '%s' " + root.shellQuote(root._micListB64) + " | base64 -d > "
      + root.shellQuote(root._micList)]
    onExited: (code, status) => {
      if (code !== 0) {
        root._joining = false
        // El vídeo está bien: se guarda igual y el aviso dice que se queda sin
        // voz. Anunciar «no se pudo grabar» por un m4a que no se pudo pegar
        // sería mentir sobre lo que le ha pasado al fichero, y dejar el panel
        // en rojo por una grabación que sí está guardada.
        root._micErr = "no se pudo escribir su lista"
        root._settle(true, "")
        return
      }
      muxProc.running = true
    }
  }

  Process {
    id: muxProc
    command: ["ffmpeg", "-v", "error", "-y", "-i", root.currentFile,
      "-f", "concat", "-safe", "0", "-i", root._micList,
      "-map", "0:v", "-map", "0:a?", "-map", "1:a", "-c", "copy", root._muxed]
    stderr: SplitParser {
      // El "\n" no es decorativo: SplitParser entrega UNA línea por onRead y
      // NUNCA devuelve el delimitador (ver Screenshot._winLines), así que sin
      // devolverlo a mano el stderr se queda todo pegado y `_shortError` —que
      // saca la última línea separando por "\n"— devolvería el párrafo entero
      // como si fuera una línea: un muro de texto en el aviso del final.
      onRead: (d) => {
        if (root._muxErr !== undefined) root._muxErr += d + "\n"
      }
    }
    onExited: (code, status) => {
      if (code === 0) {
        root._mvFrom = root._muxed
        mvProc.running = true
        return
      }
      root._joining = false
      // El vídeo está bien y se queda como está, sin la pista del micrófono: mejor
      // un vídeo sin voz que ningún vídeo, así que tampoco es un «no se pudo
      // grabar» sino un guardado con una nota. Con el error de ffmpeg delante,
      // por lo mismo que en el pegado de trozos, y además lo que escribió el
      // ffmpeg DEL MICRÓFONO: cuando un m4a sale vacío o roto casi siempre es
      // porque este no pudo abrir la fuente, y ahí lo dice su stderr, no el del
      // pegado.
      root._micErr = "no se pudo meter en el vídeo; dice ffmpeg: "
        + root._shortError(root._muxErr + root._micErrBuf)
      root._settle(true, "")
    }
  }

  // Un solo renombrado para los dos pegados: `mv -f` de un temporal sobre
  // `currentFile`. `mvFrom` lo pone quien lo lanza, porque cada pegado escribe en
  // el suyo.
  property string _mvFrom: root._joined

  Process {
    id: mvProc
    command: ["sh", "-c", "mv -f " + root.shellQuote(root._mvFrom) + " "
      + root.shellQuote(root.currentFile)]
    onExited: (code, status) => {
      if (code !== 0) {
        root._joining = false
        root._settle(false, "no se pudo renombrar el vídeo final")
        return
      }
      root._advance()
    }
  }

  // ── Resolver el final ──────────────────────────────────────────────────────
  // Camino único para los tres finales posibles (parada limpia, fallo de
  // wf-recorder, fallo del pegado), para que limpiar los temporales y avisar no
  // se olviden en ninguno.
  function _settle(ok: bool, msg: string): void {
    root._cleanupSegs()
    root._stopReq = false
    if (ok) {
      root.finished = true
      root.error = ""
      // Aquí se acaba la grabación, también para la interfaz. El panel se cierra
      // y `active` vuelve a false en el acto, y no dentro de 3 s: `active` es lo
      // que hace que Mod+Shift+R abra el panel de CONTROL con su chip «Guardado»,
      // así que dejarlo en pie era precisamente la pantalla de guardado que se
      // podía volver a abrir, diciendo otra vez lo que el aviso del escritorio ya
      // ha dicho (con el nombre del fichero debajo, que el panel repetía).
      //
      // Con `active` a false: ese atajo vuelve a dar la configuración, la rueda
      // no cambia a una cara de grabación que ya no lleva a ninguna parte, y los
      // ajustes del panel (fps, audio) se desbloquean, que es lo que toca: lo
      // grabado ya está en su fichero y no se puede cambiar a mitad. Lo único que
      // queda del "ya está guardado" es el aviso y el ✓ de la cara del pill.
      root.closeAll()
      root.active = false
      // El aviso, entonces, es lo único que confirma: el nombre del fichero entero,
      // que es lo único que no se sabría de otra manera. Con la pausa por medio
      // dura lo que tarde el pegado de los trozos, porque hasta que éste no
      // termine no se puede decir que el fichero está escrito.
      Faces.relayTo(1, 3000)
      // Si el micrófono no pudo grabarse, el vídeo está bien y no hay por qué
      // hacerlo pasar por fallo: se guarda igual y se añade una línea al aviso. Un
      // aviso que no menciona que falta la voz deja al usuario con un tutorial mudo
      // sin saber por qué.
      root.notify(Lang.tr("rec.app"), Lang.tr("rec.note.savedTitle"), root.fileName
        + (root._micErr !== "" ? "\n" + Lang.trf("rec.note.noMic", { e: root._micErr }) : ""))
    } else {
      root.finished = false
      root.error = root._shortError(msg)
      root.notify(Lang.tr("rec.app"), Lang.tr("rec.note.failedTitle"), root.error)
      // El fallo se ve en el panel, no solo en una notificación que ya se
      // habrá perdido: se reabre el panel de configuración, que es donde está
      // el botón de grabar y el texto del error.
      root.active = false
      root.openMenu()
    }
  }

  // Borrar los temporales y la lista. Se hace SIEMPRE, incluso tras un fallo: un
  // `.rec-*.mp4` de varios GB en la carpeta de vídeos es exactamente el tipo de
  // basura que el usuario no pidió. Los borrados van por `rm -f` en un solo `sh`
  // y no se mira el código de salida: si algo está en uso, que no se queje.
  function _cleanupSegs(): void {
    var paths = root._extraSegs.slice()
    paths.push(root._concatList)
    paths.push(root._joined)
    // Los del micrófono, incluidos los que se quedaron a medias. `_micFile` se
    // añade sin condición porque, si estaba escribiendo, ese archivo existe y es
    // basura: aunque el ffmpeg siga vivo, su contenido no lo va a leer nadie.
    paths = paths.concat(root._micSegs)
    paths.push(root._micFile)
    paths.push(root._micList)
    paths.push(root._muxed)
    var q = ""
    for (var i = 0; i < paths.length; i++)
      q += " " + root.shellQuote(paths[i])
    root._extraSegs = []
    if (q === "")
      return
    rmProc.command = ["sh", "-c", "rm -f" + q]
    rmProc.running = true
  }

  Process {
    id: rmProc
    command: []
  }

  // Lo que cuenta el código de salida de wf-recorder. OJO: Quickshell NO devuelve
  // 128+señal como hace un shell, sino el número de la señal tal cual (medido en
  // esta máquina: SEGV→11, SIGINT→2, SIGTERM→15, salida limpia→0). Por eso un 11
  // es una caída de verdad y se puede nombrar, en vez de llamarlo «error» a secas:
  // grabando una región se ha visto a wf-recorder estrellarse al rematar, y sin
  // esto el usuario recibía el mismo texto que si hubiera puesto mal una bandera.
  //
  // El nombre del programa va en el texto porque hay DOS posibles: wf-recorder en
  // pantalla/región y scripts/niri-window-rec grabando una ventana. Nombrar al
  // que no ha corrido sería desconcertante justo cuando algo va mal.
  readonly property string _recorderName: root._native ? "niri-window-rec" : "wf-recorder"

  function _exitPhrase(code: int): string {
    if (code === 11)
      return Lang.trf("rec.exit.crashed", { p: root._recorderName })
    if (code === 9)
      return Lang.trf("rec.exit.killed", { p: root._recorderName })
    if (code === 2)
      return Lang.trf("rec.exit.stopped", { p: root._recorderName })
    if (code > 0 && code < 32)
      return Lang.trf("rec.exit.signal", { c: code, p: root._recorderName })
    return Lang.trf("rec.exit.code", { c: code, p: root._recorderName })
  }

  // El fallo con su explicación y, si la hubo, la última línea de su stderr. El
  // texto genérico de `_shortError` se descarta cuando no hubo stderr: con el
  // código de salida ya se dice algo concreto y repetirlo solo añade ruido.
  //
  // En el camino nativo el binario ya escribe su motivo en castellano y con
  // sentido ("esa ventana ya no está abierta"), así que cuando lo hay se enseña él
  // solo: el "niri-window-rec terminó con el código 1" delante no aportaría nada.
  // El prefijo "grabador: " se quita porque el panel ya dice que es la grabación.
  function _failMsg(code: int, err: string): string {
    if (code === 0)
      return ""
    var det = root._shortError(err)
    if (det === "wf-recorder terminó con error")
      det = ""
    if (root._native && det !== "")
      return det.replace(/^grabador:\s*/, "")
    var base = root._exitPhrase(code)
    return det === "" ? base : base + ". Dice: " + det
  }

  // Del stderr entero, solo la última línea que diga algo: el arranque de
  // wf-recorder escribe varias líneas de diagnóstico (qué codec, qué filtro, si
  // activó el dmabuf) y la que importa es la última. Sin stderr, "falló" no dice nada.
  function _shortError(msg: string): string {
    var t = String(msg).trim()
    if (t === "")
      return "wf-recorder terminó con error"
    var lines = t.split("\n")
    for (var i = lines.length - 1; i >= 0; i--)
      if (lines[i].trim() !== "")
        return lines[i].trim()
    return t
  }

  // ── Avisos ─────────────────────────────────────────────────────────────────
  // La shell ES el servidor org.freedesktop.Notifications de la sesión, así que
  // un proceso que avisa desde dentro se avisa a sí mismo por el camino normal
  // (banner + historial), que es lo que ya hacen los scripts de captura. Y no
  // `Notifications.record()` por dentro: eso solo mete en el historial, sin
  // banner, que es justo lo que no se vería aquí.
  function notify(app: string, summary: string, body: string): void {
    notifyProc.command = ["busctl", "--user", "call",
      "org.freedesktop.Notifications", "/org/freedesktop/Notifications",
      "org.freedesktop.Notifications", "Notify",
      "susssasa{sv}i", app, "0", "", summary, body, "0", "0", "4000"]
    notifyProc.running = true
  }

  Process {
    id: notifyProc
    command: []
  }

  // ── Abrir / cerrar superficies ──────────────────────────────────────────────
  // "Lo último gana", igual que el resto de la shell. La tabla entera está en
  // services/Surfaces.qml; aquí solo se dice cuál se abre. Los dos paneles del
  // pill (el de configuración y el de control) son el MISMO estado, así que
  // entre ellos se turnan las banderas sin pasar por `Surfaces`.
  //
  // El overlay de captura lo cierra `Surfaces`, con `resetRec()` y no con
  // `close()`: en modo "rec" el `close()` devuelve ESTE panel, así que llamarlo
  // desde aquí se llamaría a sí mismo sin fin.
  function openMenu(): void {
    Surfaces.open("record")
    root.expanded = false
    root.menuOpen = true
  }

  function closeMenu(): void {
    root.menuOpen = false
  }

  function openOptions(): void {
    Surfaces.open("record")
    root.menuOpen = false
    root.expanded = true
  }

  function closeOptions(): void {
    root.expanded = false
  }

  // Mod+Shift+R: el panel si no hay nada, el de control si ya hay grabación.
  // Los dos son el mismo estado del pill, así que abrir uno u otro no mueve el
  // pill: solo se recorta un contenido y entra el otro.
  function toggle(): void {
    if (root.menuOpen) root.closeMenu()
    else if (root.expanded) root.closeOptions()
    else if (root.active) root.openOptions()
    else root.openMenu()
  }

  // Mod+Ctrl+R: sin panel de por medio, arranca (o para) al instante con la
  // última configuración guardada.
  function quickToggle(): void {
    if (root.active) root.toggleRun()
    else root.start()
  }

  // Clic fuera / Escape sobre el panel.
  function closeAll(): void {
    root.menuOpen = false
    root.expanded = false
  }

  // ── Ajustes ────────────────────────────────────────────────────────────────
  function setMode(m: string): void {
    if (m !== "screen" && m !== "region" && m !== "window")
      return
    if (m === root.mode)
      return
    Settings.set("recordLastMode", m)
  }

  function cycleMode(): void {
    root.setMode(root.isRegion ? "window" : (root.isWindow ? "screen" : "region"))
  }

  function setFps(f: int): void {
    var v = Math.max(root.minFps, Math.min(root.maxFps, Math.round(f)))
    if (v === root.fps)
      return
    Settings.set("recordFps", v)
  }

  function toggleAudio(): void {
    Settings.set("recordAudio", !root.audio)
  }

  // Poner el micrófono, y quitarlo. Van los dos por aquí: el glifo del panel y el
  // verbo `rec mic` del IPC, que antes escribía el ajuste por su cuenta y así se
  // desligaba de la captura (medido: `rec mic 0` con la grabación en marcha
  // apagaba el interruptor y el proceso `ffmpeg -f pulse` seguía escribiendo la
  // voz hasta el final). Que se apague al quitarlo es la misma regla que las
  // caras del pill —**lo que se enciende es lo que se ha pedido**— y aquí se nota
  // más que en ningún sitio, porque el micro es un proceso APARTE (ver la cabecera
  // de esta sección) y pararlo no toca el fichero que se está escribiendo.
  //
  // Lo que acabe en el fichero NO lo decide este momento: `_decideFinal` solo pega
  // la voz si el micro estuvo puesto de principio a fin, porque media pista de voz
  // iría corrida respecto a la imagen (ver «Pegado de los trozos»). En pausa no se
  // toca nada: `pause()` ya le pidió cerrar y `resume()` lo vuelve a abrir si el
  // ajuste está puesto.
  function setMic(on: bool): void {
    if (on === root.mic)
      return
    Settings.set("recordMic", on)
    if (!root.recording || root.paused)
      return
    if (on) root._startMic()
    else root._stopMic()
  }

  function toggleMic(): void {
    setMic(!root.mic)
  }

  // ── Depuración (IPC `rec state`) ───────────────────────────────────────────
  function state(): string {
    return "modo=" + root.mode
      + " fps=" + root.fps
      + " audio=" + (root.audio ? "1" : "0")
      + "/" + root.audioBackend
      + " mic=" + (root.mic ? "1" : "0")
      + (root._micSegs.length > 0 ? "/" + root._micSegs.length : "")
      + (root._micErr !== "" ? " micErr=" + root._micErr : "")
      + (root._micWait ? " micWait=1" : "")
      + " wf=" + (root.probed ? (root.available ? "ok" : "falta") : "?")
      + " menu=" + (root.menuOpen ? "1" : "0")
      + " control=" + (root.expanded ? "1" : "0")
      + " cara=" + (Faces.shown === 1 ? "rec" : (Faces.shown === 2 ? "timer" : "hora"))
      + " activa=" + (root.active ? "1" : "0")
      + " rec=" + (root.recording ? "1" : "0")
      + " pausa=" + (root.paused ? "1" : "0")
      + " fin=" + (root.finished ? "1" : "0")
      + (root._joining ? " uniendo=1" : "")
      + (root._extraSegs.length > 0 ? " trozos=" + root._extraSegs.length : "")
      + " t=" + root.displayText
      + (root._geom !== "" ? " g=" + root._geom : "")
      + (root._native ? " nativa=" + root._winId : "")
      + (root.windowMoved ? " mv=1" : "")
      + (root.windowClipped ? " wc=1" : "")
      + (root.error !== "" ? " err=" + root.error : "")
  }
}
