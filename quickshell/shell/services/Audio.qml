pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.components.widgets
import qs.services

// Audio de la shell: volumen/mute del sink por defecto (event-driven, sin polling).
//
//  - Acciones (teclas/IPC): disparan `wpctl` (proceso corto) y el OSD al instante.
//  - Cambios EXTERNOS (otro terminal, mixer, teclas del sistema…):
//    `pactl subscribe` es un watcher de eventos nativo del servidor Pulse
//    (pipewire-pulse). Se queda bloqueado en read() y emite una línea por
//    cambio REAL (volumen, mute). Al recibir el evento se lee el estado actual
//    (2 llamadas pactl) y se decide si mostrar OSD.
//  Cero timers de sondeo: solo se lee cuando ocurre algo.
//
// (No se usa Quickshell.Services.Pipewire: en esta distro no expone los
// volúmenes del sink.)
Singleton {
  id: audio

  // ── Estado actual ──────────────────────────────────────────────────────────
  property real volume: 0.5
  property bool muted: false
  readonly property int volumePct: Math.round(audio.volume * 100)

  // Volumen de entrada (micro): solo lo lee/usa la hoja de Sonido (sin OSD).
  property real sourceVolume: 0.5
  property bool sourceMuted: false
  readonly property int sourceVolumePct: Math.round(audio.sourceVolume * 100)

  // ── Estado del OSD ─────────────────────────────────────────────────────────
  property bool osdActive: false
  property int osdLevel: 0
  property bool osdMuted: false

  // Hasta esta marca de tiempo (epoch s) no se re-dispara el OSD por los
  // eventos (evita reinicios tras una acción propia).
  property double suppressUntil: 0
  property bool _initialized: false

  // ── Auto-cierre del OSD ────────────────────────────────────────────────────
  Delayer {
    id: osdHide
    threshold: Settings.osdDuration
    onDone: audio.osdActive = false
  }

  // ── Watcher de eventos nativo: pactl subscribe ─────────────────────────────
  Process {
    id: pactlWatcher
    command: ["pactl", "subscribe"]
    stdout: SplitParser {
      onRead: (data) => audio.onPactlEvent(data)
    }
    onExited: (code, status) => watcherRetry.gone()
  }

  // ── Lectura puntual de volumen/mute (solo bajo demanda) ────────────────────
  //
  // OJO con el `SplitParser`: entrega UNA LÍNEA por `onRead`, no el bloque entero.
  // Por eso aquí se acumula en `_readBuf` y se parsea al TERMINAR el proceso
  // (`onExited`), igual que hace `devicesProc` más abajo.
  //
  // Antes no se acumulaba: `onVolumeData` recibía una línea suelta, buscaba los
  // dos marcadores `__SINK__` y `__SOURCE__` juntos, no los encontraba nunca y
  // volvía por el `return` del principio. O sea que `Audio.volume` se quedaba
  // SIEMPRE en su valor por defecto (0.5) y el watcher no abría el OSD nunca:
  // la shell llevaba el volumen de mentira. Con las teclas de volumen yendo
  // directas a `wpctl` (ver keybinds.kdl) esto era imprescindible: sin leer el
  // cambio real, ni el OSD salía ni el slider del panel se movía.
  Process {
    id: readProcess
    command: []
    stdout: SplitParser {
      onRead: (data) => { audio._readBuf += data + "\n" }
    }
    onExited: (code, status) => {
      audio.onVolumeData(audio._readBuf)
      audio._readBuf = ""
      if (audio._readAgain) audio.readVolume()
    }
  }
  property string _readBuf: ""

  // Si llega un cambio mientras la lectura anterior sigue en curso, no se tira:
  // se marca para releer en cuanto termine. Sin esto, mantener pulsada la tecla de
  // volumen (una pulsación cada 40 ms) deja el estado congelado en el penúltimo
  // paso, porque la lectura en curso se come los eventos intermedios.
  property bool _readAgain: false

  function readVolume(): void {
    if (readProcess.running) { audio._readAgain = true; return }
    audio._readAgain = false
    audio._readBuf = ""
    // Salida + entrada en una sola pasada, separadas con marcadores para poder
    // parsear cada bloque con sus propios vol/mute.
    readProcess.command = ["sh", "-c",
      "echo __SINK__; pactl get-sink-volume @DEFAULT_SINK@; pactl get-sink-mute @DEFAULT_SINK@; echo __SOURCE__; pactl get-source-volume @DEFAULT_SOURCE@; pactl get-source-mute @DEFAULT_SOURCE@"]
    readProcess.running = true
  }

  // Un evento del watcher: interesan los cambios de sink (volumen/mute, con
  // OSD) y de source (volumen del micro, para la hoja de Sonido).
  function onPactlEvent(line: string): void {
    if (line.indexOf("on sink") < 0 && line.indexOf("on source") < 0) return
    audio.readVolume()
  }

  function onVolumeData(data: string): void {
    var sin = data.indexOf("__SINK__")
    var sou = data.indexOf("__SOURCE__")
    if (sin < 0 || sou < 0) return

    var sinkBlock = data.substring(sin + 8, sou)
    var sinkVol = audio._matchPct(sinkBlock)
    var sinkMute = audio._matchMute(sinkBlock) === "yes"
    if (sinkVol < 0) return

    // Guard de estado ANTES de marcar la primera lectura: la lectura semilla de
    // cada arranque rellena el estado pero NO muestra OSD (evita un flash de
    // audio al iniciar la shell).
    var wasInitialized = audio._initialized
    audio._initialized = true
    if (sinkVol !== audio.volume || sinkMute !== audio.muted) {
      // Cambio externo (teclas del sistema, wpctl a mano…). Solo si ya había
      // estado inicializado se muestra OSD (y sin pasar `suppressUntil`).
      audio.volume = sinkVol
      audio.muted = sinkMute
      if (wasInitialized && Date.now() / 1000 >= audio.suppressUntil) audio.showOsd()
    }

    // Entrada (micro): estado para la hoja de Sonido, sin OSD.
    var srcBlock = data.substring(sou + 10)
    var srcVol = audio._matchPct(srcBlock)
    if (srcVol >= 0) {
      audio.sourceVolume = srcVol
      audio.sourceMuted = audio._matchMute(srcBlock) === "yes"
    }
  }

  // Primer "NN%" de un bloque pactl (volumen) o -1 si no lo hay.
// `_matchMute` devuelve la CADENA "yes"/"no", así que quien la usa tiene que
  // compararla con `=== "yes"`. Asignarla tal cual a una propiedad `bool` la
  // volvía siempre `true`: en QML cualquier cadena no vacía es verdadera, y
  // "no" también lo es. Por eso el aviso salía con el altavoz tachado estando
  // el sonido puesto, y la comparación de "ha cambiado" (`sinkMute !== muted`)
  // daba siempre true porque comparaba cadena contra booleano.
  // `real`, no `number`: `number` no es un tipo de QML, así que la anotación se
  // ignoraba y la función se quedaba sin tipo de retorno declarado.
  function _matchPct(block: string): real {
    var m = block.match(/\/\s*(\d+)\s*%/)
    return m ? Math.min(1, parseInt(m[1], 10) / 100) : -1
  }

  function _matchMute(block: string): string {
    var m = block.match(/Mute:\s*(yes|no)/)
    return m ? m[1] : ""
  }

  // ── Reconexión del watcher (si el proceso muere o se reinicia) ─────────────
  WatcherRetry {
    id: watcherRetry
    proc: pactlWatcher
  }

  // ── OSD ────────────────────────────────────────────────────────────────────
  function showOsd(): void {
    // "Lo último gana" (services/Surfaces.qml): descarta el otro OSD, el banner
    // y todas las superficies, y enciende el propio al final, nunca antes.
    //
    // Solo se descarta si este OSD no estaba ya puesto: si lo estaba, apagar y
    // encender `osdActive` lo leería el icono como una apertura nueva y su giro
    // arrancaría en cada paso de volumen (con la tecla mantenida, un giro
    // perpetuo). Con el OSD ya puesto no hay nada que descartar —lo demás ya
    // se descartó al abrirlo— y basta con refrescar el nivel y el temporizador.
    if (!audio.osdActive) Surfaces.supersede()
    audio.osdLevel = audio.volumePct
    audio.osdMuted = audio.muted
    audio.osdActive = true
    osdHide.restart()
  }

  // Anti-duplicado en StepGuard (clave "volume", reloj propio: volumen y
  // brillo seguidos no se filtran entre sí).

  // ── Acciones (IPC / teclas) ────────────────────────────────────────────────
  function setVolumeRel(delta: real): void {
    if (!StepGuard.allow("volume", delta > 0)) return
    audio.suppressUntil = Date.now() / 1000 + 3
    var target = Math.min(1.0, Math.max(0.0, audio.volume + delta))
    audio.volume = target
    audio.muted = false
    Quickshell.execDetached(["sh", "-c",
      "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " + target.toFixed(2) + " -l 1.0"])
    audio.showOsd()
  }

  function toggleMute(): void {
    audio.suppressUntil = Date.now() / 1000 + 3
    audio.muted = !audio.muted
    Quickshell.execDetached(["sh", "-c", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"])
    audio.showOsd()
  }

  // Silenciar/activar SIN OSD: el clic en el icono del slider del panel
  // (el OSD no debe saltar ni cerrar el panel; el watcher pactl confirma y
  // `suppressUntil` evita que su evento abra el OSD).
  function setMuted(m: bool): void {
    audio.suppressUntil = Date.now() / 1000 + 3
    audio.muted = m
    Quickshell.execDetached(["sh", "-c",
      "wpctl set-mute @DEFAULT_AUDIO_SINK@ " + (m ? "1" : "0")])
  }

  // ── Dispositivos de audio (hoja de Sonido del panel) ───────────────────────
  // Enumeración a demanda: solo cuando se abre la hoja o al cambiar la salida
  // predeterminada (cero sondeo). `pactl list sinks/sources` en modo texto
  // (más simple que JSON y sin el ruido de carnés no-UTF8) con las secciones
  // y los predeterminados en una sola pasada.
  property var sinks: []
  property var sources: []
  property string defaultSinkName: ""
  property string defaultSourceName: ""

  Process {
    id: devicesProc
    command: []
    stdout: SplitParser {
      // SplitParser entrega UNA línea por onRead; acumulamos el bloque
      // completo y lo parseamos al terminar el proceso (onExited).
      onRead: (data) => { audio._devBuf += data + "\n" }
    }
    onExited: (code, status) => {
      audio.parseDevices(audio._devBuf)
      audio._devBuf = ""
    }
  }
  property string _devBuf: ""

  function refreshDevices(): void {
    // Sin guarda de watcher: si pactl subscribe aún no ha arrancado, la
    // lectura siguiente (al reabrir la hoja) reintentará. `pactl list` con
    // el servidor caído simplemente no deja marcadores → lista vacía.
    if (devicesProc.running) return
    audio._devBuf = ""
    devicesProc.command = ["sh", "-c",
      "echo __SINKS__; pactl list sinks; echo __SOURCES__; pactl list sources; echo __DEFAULTS__; pactl get-default-sink; pactl get-default-source"]
    devicesProc.running = true
  }

  // Convierte la salida en arrays {name, description, muted, volumePct}; los
  // monitores `.monitor` (los sinks internos) no son entradas reales para
  // "Entrada" y se descartan.
  function parseDevices(data: string): void {
    var sin = data.indexOf("__SINKS__")
    var sou = data.indexOf("__SOURCES__")
    var def = data.indexOf("__DEFAULTS__")
    if (sin < 0 || sou < 0 || def < 0) return

    var sinks = []
    var sinkBlock = data.substring(sin + 9, sou)
    var re = /Sink #\d+[\s\S]*?(?=Sink #\d+|$)/
    var m
    while ((m = re.exec(sinkBlock)) !== null) {
      audio._pushSink(m[0], sinks)
      sinkBlock = sinkBlock.substring(m.index + m[0].length)
    }
    audio.sinks = sinks

    var sources = []
    var srcBlock = data.substring(sou + 10, def)
    re = /Source #\d+[\s\S]*?(?=Source #\d+|$)/
    while ((m = re.exec(srcBlock)) !== null) {
      audio._pushSource(m[0], sources)
      srcBlock = srcBlock.substring(m.index + m[0].length)
    }
    audio.sources = sources

    // Las dos líneas de default van al final; el SplitParser puede colar
    // líneas basura (p. ej. "_") según cómo lleguen los chunks del echo y de
    // pactl, así que se filtran en lugar de asumir lines[0]/lines[1].
    var sink = ""
    var src = ""
    var lines = data.substring(def + 11).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var l = lines[i].trim()
      if (!l || l === "_" || l.indexOf("Invalid") >= 0 || l.indexOf("ASCII") >= 0) continue
      if (!sink) sink = l
      else if (!src) src = l
    }
    audio.defaultSinkName = sink
    audio.defaultSourceName = src
  }

  function _pushSink(chunk: string, out: var): void {
    var n = chunk.match(/Name:\s*(\S+)/)
    if (!n) return
    var d = chunk.match(/Description:\s*(.+)/)
    var m2 = chunk.match(/Mute:\s*(yes|no)/)
    var v = chunk.match(/Volume:[\s\S]*?(\d+)\s*%/)
    out.push({
      name: n[1],
      description: d ? d[1].trim() : n[1],
      muted: m2 ? m2[1] === "yes" : false,
      volumePct: v ? parseInt(v[1], 10) : -1
    })
  }

  function _pushSource(chunk: string, out: var): void {
    var n = chunk.match(/Name:\s*(\S+)/)
    if (!n || n[1].indexOf(".monitor") >= 0) return
    var d = chunk.match(/Description:\s*(.+)/)
    out.push({
      name: n[1],
      description: d ? d[1].trim() : n[1]
    })
  }

  // Cambiar el dispositivo predeterminado (pipelines de por medio estables:
  // PipeWire aplica al instante y el watcher no emite evento de "default").
  function setDefaultSink(name: string): void {
    audio.defaultSinkName = name
    Quickshell.execDetached(["sh", "-c", "pactl set-default-sink '" + name + "'"])
    audio.refreshDevices()
    audio.readVolume()   // el slider del panel refleja la nueva salida
  }

  function setDefaultSource(name: string): void {
    audio.defaultSourceName = name
    Quickshell.execDetached(["sh", "-c", "pactl set-default-source '" + name + "'"])
    audio.refreshDevices()
    audio.readVolume()   // el slider de entrada refleja el micro nuevo
  }

  // Volumen absoluto para el slider del panel: SIN OSD (el watcher pactl lo
  // confirmará; suppressUntil evita que el OSD salte durante el arrastre y
  // cierre el panel).
  function setVolume(pct: int): void {
    audio.suppressUntil = Date.now() / 1000 + 3
    var target = Math.min(1.0, Math.max(0.0, pct / 100))
    audio.volume = target
    audio.muted = false
    Quickshell.execDetached(["sh", "-c",
      "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " + target.toFixed(2) + " -l 1.0"])
  }

  // Volumen absoluto del micro para el slider de la hoja de Sonido (sin OSD).
  function setSourceVolume(pct: int): void {
    var target = Math.min(1.0, Math.max(0.0, pct / 100))
    audio.sourceVolume = target
    audio.sourceMuted = false
    Quickshell.execDetached(["sh", "-c",
      "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0; wpctl set-volume @DEFAULT_AUDIO_SOURCE@ " + target.toFixed(2) + " -l 1.0"])
  }

  Component.onCompleted: {
    // Watcher de eventos + lectura inicial (semilla de estado).
    pactlWatcher.running = true
    audio.readVolume()
  }
}