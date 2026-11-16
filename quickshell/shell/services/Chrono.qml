pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import "../util/Dates.js" as Dates

// Temporizador y cronómetro del island (Mod+Shift+T · Mod+Ctrl+T).
//
// POR QUÉ SE LLAMA "Chrono" Y NO "Timer": un Singleton llamado `Timer` se
// registraría con ese nombre de tipo y entraría en COLISIÓN con el tipo
// `Timer` de QtQuick en todos los componentes que hacen `import qs.services` y
// usan un Timer (PowerMenu, Media, LevelBar, IslandWindow…). QML rechaza los
// tipos ambiguos, así que el servicio se llamaría `Timer` y rompería media
// shell. `Chrono` no colisiona con nada.
//
// UNA SUPERFICIE, UNA SOLA FUENTE DE VERDAD (este servicio): el pill central,
// igual que el grabador. Antes la cuenta en curso vivía en una burbuja
// satélite; ahora es una CARA más del pill (Island.qml), con lo que la fila de
// burbujas se queda con la de medios y la de estado, y las dos cosas que se
// configuran aquí se controlan también aquí, sin ir a buscar a la izquierda.
//   - configOpen → el panel de CONFIGURACIÓN: presets, ±, alternar modo. Lo
//     abre Mod+Shift+T.
//   - expanded   → el panel de CONTROL: la hora en grande, la barra (arrastrable
//     = Delay) y pausa/reiniciar/cancelar. Lo abre el MISMO atajo, que
//     alterna entre los dos, y el IPC.
//   - active     → hay una cuenta en marcha, pausada o terminada: la cara del
//     pill existe (y al terminar, en rojo, hasta que se descarte).
//
// La CARA del pill (esto es, si la cuenta se enseña) NO es un estado de aquí: la
// elige `Faces`, que es donde viven las tres a la vez, y la rueda las recorre.
// Antes esta cara estaba puesta mientras `active`, sin más, y con un cronómetro
// en marcha no se podía volver a la hora.
//
// Mod+Shift+T abre uno u otro con un solo atajo: con cuenta en marcha el de
// control, sin ella el de configuración.
//
// EL RELOJ NUNCA ACUMULA: se guarda un PLAZO (`_deadline`) y el resto se deriva
// de él con la hora actual, así que un frame perdido, un cambio de hora del
// sistema o un suspend/reanudar no descuadran la cuenta. El valor viene de
// `Date.now()` —nunca del `SystemClock` de Time.qml, que va con precisión de
// MINUTOS y además solo refresca al cambiar de minuto—; el `Timer` de 200 ms
// solo fuerza la reevaluación de las bindings que lo leen, exactamente el
// patrón que ya usa Media.posClock para la posición de la pista.
Singleton {
  id: root

  property bool pomodoro: false
  property string pomodoroPhase: "work"
  readonly property int pomodoroSec: root.pomodoroPhase === "work" ? 25 * 60 : 5 * 60

  // ── Modo ────────────────────────────────────────────────────────────────────
  // "countdown" = cuenta atrás desde `durationSec` · "stopwatch" = cuenta arriba.
  // El modo y la duración NO son propiedades editables: se LEEN de settings.json
  // (que es su sitio natural: se recuerdan entre sesiones) y se escriben
  // siempre por `Settings.set`, el mismo patrón que `Notifications.muted`.
  // Así una recarga del JSON (TextFileHandler → loadFromFile) los actualiza
  // igual, en vez de quedar congelados por una asignación que habría roto la
  // binding. Cualquier valor raro del archivo cae al valor por defecto.
  readonly property bool stopwatch: Settings.timerLastMode === "stopwatch"
  readonly property string mode: root.stopwatch ? "stopwatch" : "countdown"
  readonly property string modeLabel: Lang.tr("chrono.mode." + root.mode)

  // ── Configuración (la que se edita en el panel del pill) ────────────────────
  // Rango: 1 s … 23 h 59 min (el máximo evita que el marcador ms desborde el
  // paso de días al multiplicar por 1000).
  readonly property int minSec: 1
  readonly property int maxSec: 86399
  // El 1 h 45 de serie: la cuenta atrás que se enseña y la que arranca aunque
  // nadie haya escrito una duración. Es un valor del CÓDIGO, no un ajuste, y no
  // se guarda hasta que se toca algo (ver `timerSecUntouched`): hasta entonces
  // es una oferta, no la última cuenta que se puso.
  readonly property int defaultSec: 6300
  // Mientras `Settings.timerSecUntouched` siga en true, lo guardado no cuenta:
  // se enseña `defaultSec` y se arranca `defaultSec`. Vive aquí y no en el panel
  // para que también lo sigan todos los que leen la duración (la cuenta, el
  // total de la barra, el IPC): si solo se sustituyera al pintar, el panel
  // enseñaría 1:45 y ▶ arrancaría otra cosa, que es el peor fallo que puede
  // tener esto.
  readonly property int durationSec: root.pomodoro
    ? root.pomodoroSec
    : Math.max(root.minSec,
        Math.min(root.maxSec, Settings.timerSecUntouched ? root.defaultSec : Settings.timerLastSec))
  // Objetivo del CRONÓMETRO, en segundos. 0 = sin objetivo, que es el
  // cronómetro de toda la vida: cuenta arriba y no avisa de nada.
  //
  // Es un ajuste aparte de `durationSec` a propósito, no un `durationSec` con
  // otro nombre: los dos modos se alternan sin borrarse el uno al otro, así que
  // guardar en uno el valor del otro lo machacaría. Con el objetivo aparte se
  // puede pasar de "café de 5 m" a "sesión de 3 h" y volver, y cada uno
  // recuerda lo suyo.
  readonly property int targetSec: Math.max(0,
    Math.min(root.maxSec, Math.round(Settings.timerTargetSec)))
  readonly property bool hasTarget: root.stopwatch && root.targetSec > 0
  // El valor que EDITA el panel, que es lo único que de verdad cambia entre
  // modos: en cuenta atrás la duración, en cronómetro el objetivo. Todo lo que
  // escribe un número (los presets, los ±, el editor, el teclado) pasa por aquí,
  // y por eso no hay que preguntar el modo en ninguno de esos sitios.
  readonly property int editSec: root.stopwatch ? root.targetSec : root.durationSec
  // Que la cuenta atrás siga siendo la de serie (1 h 45 sin que nadie haya
  // escrito una duración). NO pinta de gris el número del panel: el gris va con
  // las unidades a cero (`parts`), que es lo que dice qué está puesto. Esto solo
  // lo mira la depuración, para verlo de un vistazo en el IPC.
  readonly property bool editIsDefault: !root.stopwatch && Settings.timerSecUntouched

  // Presets de un toque, y cambian con el modo porque las dos listas sirven
  // para cosas distintas: en cuenta atrás minutos (té, café, reunión, media hora
  // y el 1 h 45 de serie), en cronómetro lo que se mide una sesión (media hora,
  // hora, el 1 h 45 y un par de horas). CINCO en ambos casos, que es lo que
  // entra en una fila junto al botón de arrancar: los de 4 y 5 cifras ("1h45")
  // son más anchos, así que el chip lleva 12 px de aire en vez de 20 y el hueco
  // entre ellos es de 4.
  readonly property var presets: root.stopwatch
    ? [900, 1800, 3600, 6300, 7200]
    : [60, 300, 900, 2700, 6300]
  // En el cronómetro SIN objetivo los presets no se ofrecen: el hueco explica
  // mejor ese caso que cuatro horas que no son el cronómetro que tenías. Se
  // entra igual con `+` (que da 1 h), con `−` (que quita la última hora) o
  // escribiendo 0 en el número.
  readonly property bool showPresets: !root.stopwatch || root.hasTarget

  // ── Superficies ─────────────────────────────────────────────────────────────
  property bool configOpen: false   // panel de configuración en el pill central
  property bool expanded: false     // panel de control en el pill central
  readonly property bool isOpen: configOpen || expanded

  // ── Estado de la cuenta ─────────────────────────────────────────────────────
  property bool active: false       // hay algo que mostrar → la cara del pill
  property bool running: false
  property bool finished: false     // llegó a 0: la cuenta avisa en rojo


  // ── Interiores del reloj (nunca se leen desde fuera) ────────────────────────
  // TODOS en `real`, nunca en `int`: los instantes son marcas de tiempo de Unix
  // en ms (~1,79e12), y el `int` de QML es de 32 bits CON signo (±2,1e9). Al
  // guardar `Date.now()` en un `int` el valor da la vuelta y `_deadline` queda
  // en un número sin sentido; la resta `_deadline - now` sale negativa, el reloj
  // se da por vencido al instante y la cuenta muere nada más arrancar. Los
  // segundos de `durationSec` sí caben en 32 bits (hasta 86399), ese va en int.
  //
  // Hora actual en ms, reevaluada por el tick (ver cabecera).
  property real now: 0
  // Instante de fin (ms) del countdown mientras corre.
  property real _deadline: 0
  // Foto congelada: ms restantes (countdown) o ms ya acumulados (cronómetro).
  property real _frozen: 0
  // Instante del último arranque/reanudación.
  property real _startedAt: 0
  // ¿Ha arrancado alguna vez en esta ronda? Si no, la cuenta parte de cero
  // (o del total, en countdown) y no del valor congelado.
  property bool _begun: false
  // Total con el que se arrancó la ronda en curso. Vive aparte del configurable
  // a propósito: se puede cambiar la duración con una cuenta ya en marcha (la
  // config se abre también con la cuenta corriendo) y, si la barra se midiera
  // contra el total nuevo, dibujaría 298 s de 4 s. La cuenta que corre conserva
  // SU plazo; la duración nueva es solo la del siguiente arranque.
  property real _runTotalMs: 0

  readonly property real totalMs: (root.stopwatch ? root.targetSec : root.durationSec) * 1000
  // El total que mide la barra y rotula su extremo derecho: el de la ronda en
  // curso si ya empezó, el configurado si no.
  readonly property real barTotalMs: root._begun && root._runTotalMs > 0
    ? root._runTotalMs
    : root.totalMs
  // ¿Tiene la barra un final que signifique algo? En cuenta atrás siempre. En
  // cronómetro solo con objetivo: sin total, la barra era el barrido de segundos
  // y no hay ni Delay que mover ni rótulo que poner. UNA sola bandera para la
  // barra, sus dos rótulos y el arrastre, para que no puedan descuadrarse entre
  // sí (que es exactamente el bug que costó tiempo en la burbuja de medios).
  readonly property bool barHasTotal: root.stopwatch ? root.barTotalMs > 0 : true
  readonly property bool draggable: root.barHasTotal && !root.finished
  // Base de la cuenta: el total si nunca ha arrancado, la foto si está pausado.
  // CON UNA EXCEPCIÓN que es la que hace que los dos modos no se puedan fundir en
  // uno: la cuenta atrás arranca en su total (por eso la base es el total) pero
  // el cronómetro arranca SIEMPRE en cero. Sin esta línea, un cronómetro con
  // objetivo de 3 h empezaría la ronda en 3 h, o sea que ya haber finished.
  readonly property real baseMs: root.stopwatch
    ? (root._begun ? root._frozen : 0)
    : (root._begun ? root._frozen : root.totalMs)
  // Lo que QUEDA. Antes del primer arranque se deriva SIEMPRE del total, nunca de
  // la foto: así el número y la barra del panel no pueden descuadrarse de la
  // duración (la foto solo cuenta cuando la cuenta ya empezó, que es cuando de
  // verdad vale algo: pausa o Delay arrastrado).
  //
  // En cronómetro, "lo que queda" es hasta el objetivo; sin objetivo no queda
  // nada (0) porque no hay final, que es lo que hace que la barra sea el
  // barrido de segundos. Los dos modos se calculan uno del otro, pero cada uno
  // solo del suyo, así que no hay ciclo: aquí el cronómetro sale de
  // `elapsedMs` y en la cuenta atrás `elapsedMs` sale de `remainingMs`.
  readonly property real remainingMs: root.stopwatch
    ? (root.barTotalMs > 0 ? Math.max(0, root.barTotalMs - root.elapsedMs) : 0)
    : (root.running ? Math.max(0, root._deadline - root.now)
      : (root._begun ? root._frozen : root.totalMs))
  readonly property real elapsedMs: root.stopwatch
    ? root._frozen + (root.running ? Math.max(0, root.now - root._startedAt) : 0)
    : Math.max(0, root.barTotalMs - root.remainingMs)

  // 0..1 para la barra de los paneles y el anillo de la cara del pill.
  //  - countdown: lo que QUEDA (se vacía de 1 a 0, como un depósito).
  //  - cronómetro con objetivo: lo que lleva CORRIDO sobre el total (1→0 al
  //    llegar, pero por encima: no se vacía, se llena y luego cae, que es lo que
  //    distingue un cronómetro de una cuenta atrás).
  //  - cronómetro sin objetivo: barrido de segundos dentro del minuto (0→1 y a
  //    reiniciar), que es lo único con sentido cuando no hay total: parece una
  //    esfera de segundos en vez de una barra que miente.
  readonly property real progress: root.stopwatch
    ? (root.barTotalMs > 0
      // Topado a 1: el tick que remata la cuenta puede caer hasta 200 ms después
      // del objetivo, y una barra al 107 % parece un error de dibujo.
      ? Math.min(1, root.elapsedMs / root.barTotalMs)
      : (Math.floor(root.elapsedMs / 1000) % 60) / 60)
    : (root.barTotalMs > 0 ? root.remainingMs / root.barTotalMs : 0)

  // ── Sonido de fin ──────────────────────────────────────────────────────────
  // Ruta absoluta por `Quickshell.shellPath`, como el resto de scripts de la
  // shell (bluenight.sh, powerprofile.sh…): así funciona igual aunque el repo se
  // mueva de sitio o la shell se lance desde otro directorio. El fichero va en el
  // repo (sounds/chrono-done.wav) y lo genera scripts/make-chime.py, sin
  // dependencias: si algún día no estuviera, `pw-play` falla en silencio y la
  // la cuenta del pill sigue avisando en rojo, que es el aviso que no falla.
  readonly property string doneSound: Quickshell.shellPath("sounds/chrono-done.wav")

  // ── Textos (UN formateador para los dos paneles) ────────────────────────────
  readonly property string displayText: root.fmt(root.stopwatch ? root.elapsedMs : root.remainingMs)
  readonly property string totalText: root.fmt(root.totalMs)
  // El MISMO número que `totalText`, pero troceado por unidades, para que el
  // panel pueda apagar las que están a cero. No sustituye a `totalText`: la
  // la cara del pill y el IPC quieren el string entero, y una fila de textos
  // para eso sería tontería.
  readonly property var totalParts: root.parts(root.totalMs)
  // El total que rotula el extremo derecho de la barra (el de la ronda en curso).
  readonly property string barTotalText: root.fmt(root.barTotalMs)
  readonly property string hintText: root.finished ? Lang.tr("chrono.st.done")
    : root.running ? Lang.tr("chrono.st.running")
    : root.active ? Lang.tr("chrono.st.paused")
    : Lang.tr("chrono.st.ready")

  // mm:ss, y h:mm:ss a partir de una hora. Compartido por los dos paneles para
  // que el número se lea igual en el pill y en sus paneles. La cuenta vive en
  // util/Dates.js (`fmtDur`), que también usa el grabador: un `.js` no tiene
  // estado, así que no acopla singletons. `real` por lo mismo que el reloj:
  // aquí entran marcas de tiempo completas, no segundos.
  function fmt(ms: real): string { return Dates.fmtDur(ms) }

  // El número de `fmt` partido en las TRES unidades, siempre las tres, con su
  // texto (`t`, con el separador pegado detrás) y con `off`, que es lo que el
  // panel apaga.
  //
  // Siempre las tres, aunque la hora sea 00: en un reloj de cuenta atrás la hora
  // no es un dato opcional, es la que va delante, y esconderla y enseñarla según
  // el valor hace que el número cambie de ancho cada vez que se cruza la hora.
  //
  // `off` es solo para los ceros DE DELANTE, y no para cualquier cero: apagado
  // significa "aquí no hay nada escrito" (los 00 de relleno de "00:45"), nunca
  // "esto vale cero y lo has puesto tú a propósito" (los 00 minutos de "1:00:00"
  // o los 00 segundos de "1:45:00", que están puestos y se leen). Así que
  // 00:45:00 apaga la hora, 1:00:00 y 1:45:00 no apagan nada, y 00:00:00 —el
  // cronómetro libre— apaga las tres porque no hay nada escrito en ninguna.
  function parts(ms: real): var {
    var total = Math.max(0, Math.floor(ms / 1000))
    var h = Math.floor(total / 3600)
    var m = Math.floor((total % 3600) / 60)
    var s = total % 60
    return [
      { t: dosCifras(h) + ":", off: h === 0 },
      { t: dosCifras(m) + ":", off: h === 0 && m === 0 },
      { t: dosCifras(s), off: h === 0 && m === 0 && s === 0 },
    ]
  }
  function dosCifras(n: int): string { return Dates.pad2(n) }

  // Preset compacto para los chips ("5m", "1h", "45s"): el panel del pill es
  // estrecho (320 px) y las cinco fichas + el botón de arrancar tienen que caber
  // en una fila.
  function presetLabel(sec: int): string {
    // El 0 va antes que el resto porque si no caería en el primer `if` (0 es
    // múltiplo de todo) y salía "0h", que no significa nada. En cronómetro es
    // el caso de verdad: 0 es SIN OBJETIVO.
    if (sec <= 0) return "0"
    // Una hora y pico se escribe como se escribe ("1h45"), no como "6300s": el
    // 1 h 45 es el preset que más se usa y tiene que leerse de un vistazo, sin
    // tener que convertir 6300 segundos en la cabeza.
    var h = Math.floor(sec / 3600)
    var m = Math.floor((sec % 3600) / 60)
    if (h > 0 && m > 0) return h + "h" + (m < 10 ? "0" + m : "" + m)
    if (h > 0) return h + "h"
    if (sec % 60 === 0) return (sec / 60) + "m"
    return sec + "s"
  }

  // ── El tick ─────────────────────────────────────────────────────────────────
  // Reloj de la cuenta (200 ms, solo mientras corre): sin él un cronómetro
  // no puede moverse.
  Timer {
    id: tick
    interval: 200
    repeat: true
    running: root.running
    onTriggered: root._evaluate()
  }

  // Reevalúa el reloj y cierra la cuenta si se pasó el plazo. Se llama también
  // al pausar, para no dejar un resto de hasta 200 ms congelado.
  function _evaluate(): void {
    root.now = Date.now()
    // El plazo es el final en los DOS modos, así que el test es el mismo. La
    // guarda `_deadline > 0` es lo que hace que un cronómetro sin objetivo no
    // muera en el primer tick: sin objetivo no hay plazo, y sin plazo no hay
    // final (si se le pusiera el plazo a la hora de arrancar, `deadline - now`
    // sería cierto desde el primer tick y la cuenta se acabaría al empezar).
    if (root.running && root._deadline > 0 && root._deadline - root.now <= 0) root._finish()
  }

  // ── Arranque / pausa ────────────────────────────────────────────────────────
  function start(): void {
    if (root.running) return
    // Con el aviso de fin sin descartar, la foto vale 0: arrancar de ahí no
    // arrancaría nada. Se recoloca al total y listo (el panel y el IPC nunca
    // ofrecen ▶ en ese estado, pero el camino rápido puede llegar aquí).
    if (root.finished) root.reset()
    root.finished = false
    // La primera vez parte del valor configurado; al reanudar, de la foto. Ojo:
    // `baseMs` se lee ANTES de poner `_begun`, o el ternario elegiría la foto
    // vieja en vez del total.
    root._frozen = root.baseMs
    root._begun = true
    // La ronda se midió contra este total, no contra el que se pueda configurar
    // después (ver `_runTotalMs`). En cronómetro, en cambio, el total de la
    // ronda SE CONSERVA al reanudar: es justo lo que toca el Delay (alargar la
    // sesión o cortar antes), y reponer el del ajuste lo tiraría.
    if (!root.stopwatch || root._runTotalMs <= 0) root._runTotalMs = root.totalMs
    root._startedAt = Date.now()
    root.now = root._startedAt
    // El plazo se pone en los dos modos (ver `_evaluate`). En el cronómetro sin
    // objetivo se deja a 0 = sin final, a propósito.
    if (root.stopwatch) {
      if (root._runTotalMs > 0) root._deadline = root._startedAt + root._runTotalMs
      else root._deadline = 0
    } else root._deadline = root._startedAt + root._frozen
    root.running = true
    root.active = true
    // El panel se recoge y la cuenta pasa a la cara, siempre y no solo en el modo
    // automático: lo que se enciende es lo que se ha pedido mirar, y eso vale
    // aunque hubiera una cara elegida con la rueda o la hora del clic —que se va
    // por delante, porque la de antes era de lo que se estaba mirando y ahora hay
    // algo nuevo que mirar—. Y `pick()` en vez de un relevo, porque esto no es un
    // aviso que haya que retirar luego: es la cara de lo que se acaba de encender,
    // y se queda mientras la cuenta siga viva. El ✓ del grabador es justo al
    // revés —un aviso de tres segundos con la grabación ya apagada— y por eso ese
    // sí tiene que ser relevo.
    Faces.pick(2)
    root.configOpen = false
    root.expanded = false
  }

  function pause(): void {
    if (!root.running) return
    root.now = Date.now()
    if (root.stopwatch) root._frozen += Math.max(0, root.now - root._startedAt)
    else root._frozen = Math.max(0, root._deadline - root.now)
    root.running = false
  }

  // Pausa o reanuda. Es la acción del botón grande y del camino rápido.
  function toggleRun(): void {
    if (root.running) root.pause()
    else root.start()
  }

  // Llegó a 0. No se borra sola: la cuenta se queda avisando en rojo hasta
  // que se descarte (root.dismiss) o se cancele (root.cancel).
  function _finish(): void {
    root.running = false
    root.finished = true
    root.now = Date.now()
    if (root.stopwatch) root._frozen += Math.max(0, root.now - root._startedAt)
    else root._frozen = 0
    root._deadline = root.now
    root.playDone()
    if (root.pomodoro) {
      var nextPhase = root.pomodoroPhase === "work" ? "break" : "work"
      var label = nextPhase === "work" ? "Pomodoro: trabajo" : "Pomodoro: descanso"
      Quickshell.execDetached(["notify-send", "-a", "Chrono", label])
      root.pomodoroPhase = nextPhase
      root.reset()
      Qt.callLater(root.start)
    }
  }

  // ── Aviso de fin (sonido) ─────────────────────────────────────────────────
  // `pw-play` y no `canberra-gtk-play`: el tema de sonidos de freedesktop está
  // en casi todas las distros pero no en todas, y el sonido de la shell se trae
  // consigo (sounds/chrono-done.wav, generado por scripts/make-chime.py) en vez
  // de mendigar el del sistema. Así además el timbre es de la shell, no genérico.
  //
  // POR QUÉ UN PROCESO Y NO `SoundEffect`: `SoundEffect` (QtMultimedia) carga
  // el WAV entero en memoria para poder aplicarle volumen y pitch, y aquí solo
  // hace falta oírlo una vez. `pw-play` lo hace con la pila de PipeWire, que es
  // la misma por la que sale el resto del audio, así que respeta el sink por
  // defecto sin código extra.
  //
  // El apagado es `Settings.timerSound` (un ajuste de la shell), no el mute del
  // sistema: el mute del sink ya silencia esto solo, porque `pw-play` reproduce
  // por ese mismo sink. Con `Settings.timerSound` apagado la cuenta sigue
  // avisando en rojo y saltando, pero callada.
  Process {
    id: soundProc
    command: []
  }

  function playDone(): void {
    if (!Settings.timerSound) return
    // Mismo patrón que Monitors.setScale: parar, poner la orden, arrancar. Sin
    // el `running = false` de antes, dos cuentas seguidas que acaban con el
    // segundo sonido a medias no se oiría entero.
    soundProc.running = false
    soundProc.command = ["pw-play", root.doneSound]
    soundProc.running = true
  }

  // Vuelve al principio sin borrar la cuenta (la cara sigue ahí para poder
  // volver a pulsar ▶).
  function reset(): void {
    root.running = false
    root.finished = false
    root._begun = false
    root._frozen = root.stopwatch ? 0 : root.totalMs
    root._runTotalMs = 0
    root._deadline = 0
    root.now = 0
  }

  // Borra la cuenta entera: la cara del pill vuelve a la hora.
  function cancel(): void {
    root.expanded = false
    root.configOpen = false
    root.active = false
    root.reset()
  }

  function togglePomodoro(): void {
    root.pomodoro = !root.pomodoro
    root.pomodoroPhase = "work"
    root.reset()
    if (root.pomodoro) root.start()
  }

  // Descartar el aviso de fin: la cuenta vuelve a su número inicial.
  function dismiss(): void {
    if (!root.finished) return
    root.reset()
  }

  // ── Ajustes (panel del pill) ────────────────────────────────────────────────
  // Solo se persiste: `durationSec` (y con ella `totalMs`/`remainingMs`) llega
  // por binding, así que el número grande y la barra del panel siguen a la
  // duración sin ningún bookkeeping que mantener. `_frozen` no se toca aquí a
  // propósito: solo cuenta cuando la cuenta ya ha empezado.
  function setDuration(sec: int): void {
    var v = Math.max(root.minSec, Math.min(root.maxSec, Math.round(sec)))
    if (v !== Settings.timerLastSec) Settings.set("timerLastSec", v)
    // Escribir un valor —venga de un preset, de los ±, de las cajas o del IPC—
    // es la señal de que ya es tuyo, y apaga la marca de "de serie". Se guarda
    // el NÚMERO antes que la marca a propósito: si se apagara primero, elegir el
    // 1 h 45 estando ya en 1 h 45 no escribiría nada en el disco y el panel
    // saltaría de 1:45 al 5 min que hubiera quedado guardado.
    if (Settings.timerSecUntouched) Settings.set("timerSecUntouched", false)
  }

  // El objetivo del cronómetro, con su propio tope: 0 significa SIN OBJETIVO, y
  // por eso aquí no hay un mínimo de 1 s como en la duración.
  function setTarget(sec: int): void {
    var v = Math.max(0, Math.min(root.maxSec, Math.round(sec)))
    if (v === root.targetSec) return
    Settings.set("timerTargetSec", v)
  }

  // Escribe el valor del MODO ACTUAL. Todo lo que pone un número pasa por aquí
  // (los presets, los ±, el editor, las flechas y el IPC), y por eso ninguno de
  // esos sitios necesita saber en qué modo está la cuenta.
  function setValue(sec: int): void {
    if (root.stopwatch) root.setTarget(sec)
    else root.setDuration(sec)
  }

  // El paso de los ± y de las flechas CRECE con la magnitud, porque con un paso
  // fijo de un minuto llegar a tres horas eran 175 clics: esa es la razón de que
  // el número grande sea editable y no solo un hilero de botones. Regla: un
  // minuto por debajo de 10 min, cinco hasta la hora, media hora por encima. En
  // cronómetro el paso es de una hora entera, porque un objetivo se elige en
  // horas y porque hace falta un solo `−` para quitar la última y volver al
  // cronómetro libre.
  // `mult` son los pasos grandes: 5 para RePág/AvPág, 1 para las flechas.
  function stepSec(mult: int): int {
    if (root.stopwatch) return 3600 * (mult === undefined ? 1 : mult)
    var s = root.editSec < 600 ? 60 : (root.editSec < 3600 ? 300 : 1800)
    return s * (mult === undefined ? 1 : mult)
  }

  function adjust(mult: int): void {
    root.setValue(root.editSec + root.stepSec(mult))
  }

  // ── El tiempo escrito a mano ────────────────────────────────────────────────
  // Esto ya NO es la vía del panel: el número se escribe en tres cajas de reloj
  // (horas, minutos, segundos), que no tienen que traducir nada a una unidad. Se
  // queda porque es la vía del IPC (`qs ipc call shell timer 1h30`), donde sí
  // llega texto de verdad, y porque es lo que hace que ese verbo entienda un
  // argumento humano en vez de un entero de segundos.
  //
  // Se entiende casi todo lo que se le ocurre a uno, porque el objetivo es que
  // no haya que traducir la idea a la unidad del botón:
  //   "3h"  "90"  "90m"  "45s"  "1h30"  "1:30"  "2:30:00"  "0"
  //
  // Las reglas, y por qué son estas:
  //  - CON dos puntos se lee como lo que se ve en pantalla: mm:ss o h:mm:ss.
  //    Es la forma menos ambigua.
  //  - SIN dos puntos, cada grupo es "número + unidad opcional", y una unidad
  //    suelta manda sobre su grupo (h = horas, m = minutos, s = segundos). Se
  //    pueden encadenar: "1h30" es una hora y media.
  //  - Un número SIN letra son MINUTOS, que es la unidad de los presets y del
  //    paso de los ±, así que "90" es el café de una hora y media y no 90
  //    segundos. Los 90 segundos, que en cronómetro son un caso normal, se
  //    escriben "90s" y se leen igual de bien.
  //  - "0" es 0. En cronómetro es SIN OBJETIVO; en cuenta atrás lo sube el
  //    mínimo de 1 s, que es el de siempre.
  // Devuelve -1 si no se entiende, y el IPC contesta que no, sin tocar nada: un
  // consumidor que se traga lo que no entiende deja la cuenta en un valor que
  // nadie pidió.
  function parseTime(text: string): int {
    var s = String(text).toLowerCase().replace(/[\s,]/g, "")
    if (s === "") return -1
    if (s.indexOf(":") >= 0) {
      var p = s.split(":")
      if (p.length < 2 || p.length > 3) return -1
      for (var i = 0; i < p.length; i++) {
        if (!/^\d{1,4}$/.test(p[i])) return -1
      }
      // 2 grupos = mm:ss, 3 = h:mm:ss. Los segundos del último grupo no
      // multiplican, que es lo que hace que "1:30" sea un minuto y medio.
      return p.length === 2
        ? parseInt(p[0]) * 60 + parseInt(p[1])
        : parseInt(p[0]) * 3600 + parseInt(p[1]) * 60 + parseInt(p[2])
    }
    var re = /(\d+)([hms]?)/g
    var total = 0
    var tail = 0
    var n = 0
    var m
    while ((m = re.exec(s)) !== null) {
      // Lo que no case aquí es basura ("3x", "-5"): si el grupo no empieza justo
      // donde terminó el anterior, el texto no es un tiempo.
      if (m.index !== tail) return -1
      var v = parseInt(m[1])
      total += m[2] === "h" ? v * 3600 : m[2] === "m" ? v * 60 : m[2] === "s" ? v : v * 60
      tail = m.index + m[0].length
      n++
    }
    if (n === 0 || tail !== s.length) return -1
    return total
  }

  // Aplica lo escrito al valor del modo actual. Devuelve si se entendió, que es
  // lo que el IPC usa para contestar sin haber tocado nada.
  function applyTyped(text: string): bool {
    var v = root.parseTime(text)
    if (v < 0) return false
    root.setValue(v)
    return true
  }

  // Las formas que se aceptan, para documentarlas al lado de `parseTime` (que es
  // quien las entiende) en vez de dejarlas escritas en un sitio que se quedan
  // mintiendo. Lo devuelve el verbo `timer parse` del IPC.
  readonly property string parseHint: "1h · 90 · 1:30 · 45s"

  // Cambiar de modo reinicia la cuenta (el cronómetro no tiene total con el que
  // seguir una cuenta atrás, y al revés tampoco): es lo único que puede
  // hacerse con ambas manos sobre la misma propiedad sin inventar un "traslado"
  // de formato que solo confunde.
  function setMode(m: string): void {
    if (m !== "countdown" && m !== "stopwatch") return
    if (m === root.mode) return
    Settings.set("timerLastMode", m)
    root.reset()
  }

  function cycleMode(): void {
    root.setMode(root.stopwatch ? "countdown" : "stopwatch")
  }

  // Delay (arrastrar la barra del panel de opciones): mueve el plazo a mano.
  function setRemaining(ms: real): void {
    if (root.stopwatch) {
      // En cronómetro el Delay no puede mover el tiempo transcurrido (eso ya
      // pasó), así que lo que mueve es el FINAL: el total de la ronda pasa a
      // ser lo ya corrido + lo pedido, que es "dame veinte minutos más" o
      // "termina ya". Sin objetivo (o sin objetivo en esta ronda) no hay Delay:
      // no hay final que mover, y por eso la barra no es arrastrable.
      if (root._runTotalMs <= 0) return
      // El tope aquí es el máximo absoluto del reloj, y NO el total de la ronda
      // como en la cuenta atrás. Es lo que hace que este Delay sirva: acotarlo
      // a la ronda lo dejaría solo able para ACORTAR, y "dame diez minutos
      // más" (que es lo que se arrastra hacia la derecha) no cabe en un tope
      // que es justo lo que ya has hecho.
      var w = Math.max(0, Math.min(root.maxSec * 1000, Math.round(ms)))
      if (w === root.remainingMs) return
      root._runTotalMs = root.elapsedMs + w
      if (root.running) {
        // Corriendo, el final es un instante: ahora + lo que queda. Con w a 0 el
        // plazo es el presente y lo remata el tick siguiente, que además pasa
        // por `_finish()` y suma bien el tramo final. Al pausar y reanudar, en
        // cambio, `start()` rearma el plazo desde `_runTotalMs`, así que el
        //Delay en pausa no necesita ni tocar `_deadline` ni llamarla.
        root._deadline = Date.now() + w
      } else if (w === 0) {
        // En pausa, arrastrar a 0 ES el final (el tercer camino al final). Se
        // marca a mano en vez de llamar a `_finish()` porque el tiempo
        // transcurrido ya está congelado en `_frozen` y `_finish()` sumaría
        // otra vez el tramo desde el último arranque: con la cuenta pausada una
        // hora, añadiría esa hora, que no se contó nunca.
        root.finished = true
        root.now = Date.now()
        root.playDone()
      } else root.finished = false
      return
    }
    // El tope es el total de la BARRA (el de la ronda), no el configurado: si se
    // arrastra el Delay de una cuenta de 5 m con la duración ya puesta en 4 s,
    // el extremo de la derecha es 5 m y es hasta ahí donde se puede llegar.
    var v = Math.max(0, Math.min(root.barTotalMs, Math.round(ms)))
    if (v === root.remainingMs) return
    if (root.running) root._deadline = Date.now() + v
    else {
      root._frozen = v
      // Un delay hasta 0 en pausa ES el final: la cuenta muere allí. Ojo: este
      // camino NO pasa por `_finish()` (no hay `running` que apagar), pero es
      // igual de final, así que también suena. Es el segundo camino al final, y
      // el único que no estaba cuando se añadió el sonido.
      if (v === 0) {
        root.finished = true
        root.now = Date.now()
        root._deadline = root.now
        root.playDone()
      } else root.finished = false
    }
  }

  // ── Abrir / cerrar superficies ──────────────────────────────────────────────
  // "Lo último gana", igual que el resto de la shell: al abrir una se descarta
  // cualquier OSD, banner o superficie abierta para que la píldora esté libre.
  // La tabla entera está en services/Surfaces.qml; aquí solo se dice cuál se
  // abre. Los dos paneles del pill (el de configuración y el de control) son el
  // MISMO estado, así que entre ellos se turnan las banderas sin pasar por
  // `Surfaces` (abrir uno nunca tiene que cerrar a este servicio).
  function openConfig(): void {
    Surfaces.open("chrono")
    root.expanded = false
    root.configOpen = true
  }

  function closeConfig(): void {
    root.configOpen = false
  }

  function openOptions(): void {
    Surfaces.open("chrono")
    root.configOpen = false
    root.expanded = true
  }

  function closeOptions(): void {
    root.expanded = false
  }

  // Mod+Shift+T: config si no hay nada, opciones si ya hay una cuenta corriendo.
  function toggle(): void {
    if (root.configOpen) root.closeConfig()
    else if (root.expanded) root.closeOptions()
    else if (root.active) root.openOptions()
    else root.openConfig()
  }

  // Mod+Ctrl+T: sin panel de por medio, arranca (o pausa) al instante con la
  // última configuración guardada.
  function quickToggle(): void {
    if (root.active) root.toggleRun()
    else root.start()
  }

  // Clic fuera / Escape sobre la config: si no hay cuenta, cierra; si la hay,
  // deja demolesto lo que hubiera (la cuenta sigue siendo tuya en el pill).
  function closeAll(): void {
    root.configOpen = false
    root.expanded = false
  }

  // ── Depuración (IPC `timerstate`) ───────────────────────────────────────────
  function state(): string {
    return "modo=" + root.mode
      + " dur=" + root.presetLabel(root.durationSec)
        + (root.editIsDefault ? "(serie)" : "")
      + " obj=" + root.presetLabel(root.targetSec)
      + " config=" + (root.configOpen ? "1" : "0")
      + " opciones=" + (root.expanded ? "1" : "0")
      + " activa=" + (root.active ? "1" : "0")
      + " run=" + (root.running ? "1" : "0")
      + " fin=" + (root.finished ? "1" : "0")
      + " t=" + root.displayText
      + (root.stopwatch ? "" : "/" + root.totalText)
      + " prog=" + root.progress.toFixed(2)
      + " sonido=" + (Settings.timerSound ? "1" : "0")
  }
}
