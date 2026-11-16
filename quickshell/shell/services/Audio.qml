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
  property bool osdMic: false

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
    command: ["setpriv", "--pdeathsig", "TERM", "--", "pactl", "subscribe"]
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
  // Proceso de lectura encapsulado (components/widgets/StdioProcess.qml).
  StdioProcess {
    id: readProcess
    onFinished: (out) => {
      audio.onVolumeData(out)
      if (audio._readAgain) audio.readVolume()
    }
  }

  // Si llega un cambio mientras la lectura anterior sigue en curso, no se tira:
  // se marca para releer en cuanto termine. Sin esto, mantener pulsada la tecla de
  // volumen (una pulsación cada 40 ms) deja el estado congelado en el penúltimo
  // paso, porque la lectura en curso se come los eventos intermedios.
  property bool _readAgain: false

  function readVolume(): void {
    if (readProcess.running) { audio._readAgain = true; return }
    audio._readAgain = false
    // Salida + entrada en una sola pasada, separadas con marcadores para poder
    // parsear cada bloque con sus propios vol/mute.
    readProcess.command = ["sh", "-c",
      "echo __SINK__; pactl get-sink-volume @DEFAULT_SINK@; pactl get-sink-mute @DEFAULT_SINK@; echo __SOURCE__; pactl get-source-volume @DEFAULT_SOURCE@; pactl get-source-mute @DEFAULT_SOURCE@"]
    readProcess.start()
  }

  // Un evento del watcher: interesan los cambios de sink (volumen/mute, con
  // OSD), de source (volumen del micro, para la hoja de Sonido) y de
  // sink-input (una app empieza/para o cambia su volumen → refrescar el
  // mezclador, con rebote).
  function onPactlEvent(line: string): void {
    if (line.indexOf("sink-input") >= 0) {
      if (audio.appsWatching) appsDebounce.restart()
      return
    }
    if (line.indexOf("on sink") < 0 && line.indexOf("on source #") < 0) return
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
    var srcBlock = data.substring(sou + 11)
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
    audio.osdMic = false
    // "Lo último gana" (services/Surfaces.qml): descarta el otro OSD, el banner
    // y todas las superficies, y enciende el propio al final, nunca antes.
    //
    // En la barra extendida el OSD es un toast y NO debe cerrar el panel o el
    // modal que haya abierto: solo se retiran los otros avisos.
    //
    // Solo se descarta si este OSD no estaba ya puesto: si lo estaba, apagar y
    // encender `osdActive` lo leería el icono como una apertura nueva y su giro
    // arrancaría en cada paso de volumen (con la tecla mantenida, un giro
    // perpetuo). Con el OSD ya puesto no hay nada que descartar —lo demás ya
    // se descartó al abrirlo— y basta con refrescar el nivel y el temporizador.
    if (!audio.osdActive) {
      if (!Settings.extendedBar) {
        // En modo isla el OSD toma el pill. Si había un banner, se pausa y
        // se reanuda al acabar (no se pierde); si no, se sustituye como antes.
        if (Notifications.osdActive) Notifications.interrupt()
        else Surfaces.supersede()
        if (Notifications.interrupted) Surfaces.closeAll()
      }
    }
    audio.osdLevel = audio.volumePct
    audio.osdMuted = audio.muted
    audio.osdActive = true
    osdHide.restart()
  }

  // OSD para el micrófono (mute/volumen de entrada). Reutiliza el mismo pill
  // que el volumen de salida, pero con icono de micrófono.
  function showSourceOsd(): void {
    if (!audio.osdActive) {
      if (!Settings.extendedBar) {
        if (Notifications.osdActive) Notifications.interrupt()
        else Surfaces.supersede()
        if (Notifications.interrupted) Surfaces.closeAll()
      }
    }
    audio.osdMic = true
    audio.osdLevel = audio.sourceVolumePct
    audio.osdMuted = audio.sourceMuted
    audio.osdActive = true
    osdHide.restart()
    progressAnim.stop()
    root.bannerProgress = 1
    progressAnim.duration = Settings.osdDuration
    progressAnim.start()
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

  // Silenciar/activar el micro desde el icono de su slider en la hoja Sonido.
  // Igual que el mute de salida, actualiza el estado enseguida y deja que el
  // watcher confirme el valor real sin disparar OSD.
  function setSourceMuted(m: bool): void {
    audio.sourceMuted = m
    Quickshell.execDetached(["sh", "-c",
      "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ " + (m ? "1" : "0")])
    audio.showSourceOsd()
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
    var lines = data.substring(def + 12).split("\n")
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
    Quickshell.execDetached(["pactl", "set-default-sink", name])
    audio.refreshDevices()
    audio.readVolume()   // el slider del panel refleja la nueva salida
  }

  function setDefaultSource(name: string): void {
    audio.defaultSourceName = name
    Quickshell.execDetached(["pactl", "set-default-source", name])
    audio.refreshDevices()
    audio.readVolume()   // el slider de entrada refleja el micro nuevo
  }

  // ── Volumen por aplicación (mezclador de la hoja de Sonido) ────────────────
  // Los streams que están sonando ahora (sink-inputs). Uno por fila, con su
  // índice de Pulse (el identificador estable para `set-sink-input-volume`), el
  // nombre de la app y su volumen/mute. Event-driven: el watcher `pactl
  // subscribe` ya emite "on sink-input #NN", que aquí dispara un refresco
  // (con rebote, para no apilar `pactl list` en una ráfaga de cambios).
  // El mezclador expone un ListModel VIVO con actualización granular, no un
  // array que se reasigna entero: reasignar un array `var` obliga al Repeater
  // a destruir y recrear TODOS los delegados, y eso mataba cualquier arrastre
  // de slider a los ~130 ms del primer evento (el press se perdía y el dedo
  // se quedaba sin controlar nada). Con set()/clear()+append() por propiedad
  // las filas conservan su identidad y el gesto sobrevive a los refrescos.
  readonly property ListModel appsModel: ListModel {}
  // El mezclador solo necesita actualizarse mientras se muestra la hoja de
  // Sonido. `pactl subscribe` sigue vivo para el volumen global, pero evitamos
  // lanzar `pactl list sink-inputs` en cada evento con el panel cerrado.
  property bool appsWatching: false

  Process {
    id: appsProc
    command: []
    stdout: SplitParser {
      // SplitParser entrega UNA línea por onRead; se acumula el bloque completo
      // y se parsea al terminar el proceso (onExited), igual que devicesProc.
      onRead: (data) => { audio._appsBuf += data + "\n" }
    }
    onExited: (code, status) => {
      audio.parseApps(audio._appsBuf)
      audio._appsBuf = ""
      if (audio._appsReadAgain && audio.appsWatching) {
        audio._appsReadAgain = false
        appsDebounce.restart()
      } else audio._appsReadAgain = false
    }
  }
  property string _appsBuf: ""
  // Si llegan eventos de sink-input mientras `pactl list` sigue en curso, no
  // se pierde el último cambio: se repite una lectura al terminar la actual.
  property bool _appsReadAgain: false

  function refreshApps(): void {
    if (appsProc.running) { audio._appsReadAgain = true; return }
    audio._appsReadAgain = false
    audio._appsBuf = ""
    appsProc.command = ["pactl", "list", "sink-inputs"]
    appsProc.running = true
  }

  function watchApps(enabled: bool): void {
    if (audio.appsWatching === enabled) return
    audio.appsWatching = enabled
    if (enabled) audio.refreshApps()
    else {
      appsDebounce.stop()
      audio._appsReadAgain = false
    }
  }

  // Rebote del refresco por eventos: una tanda de cambios de volumen/mute en
  // un mismo stream llega como varios eventos seguidos y se colapsa en una
  // sola lectura.
  Timer {
    id: appsDebounce
    interval: 130
    onTriggered: audio.refreshApps()
  }

  function parseApps(data: string): void {
    var streams = []
    var block = data
    var re = /Sink Input #(\d+)[\s\S]*?(?=Sink Input #\d+|$)/
    var m
    while ((m = re.exec(block)) !== null) {
      audio._pushApp(m, streams)
      block = block.substring(m.index + m[0].length)
    }

    // Una aplicación puede abrir varios sink-inputs (p. ej. varias pestañas del
    // navegador). Para el mezclador presentamos UNA fila por ejecutable y
    // aplicamos volumen/mute a todos sus streams a la vez.
    var groups = []
    for (var s = 0; s < streams.length; s++) {
      var stream = streams[s]
      var key = String(stream.name).toLowerCase()
      var group = null
      for (var g = 0; g < groups.length; g++) {
        if (groups[g].key === key) { group = groups[g]; break }
      }
      if (!group) {
        group = {
          key: key,
          name: stream.name,
          ids: [],
          volumeTotal: 0,
          streamCount: 0,
          mutedCount: 0
        }
        groups.push(group)
      }
      group.ids.push(stream.idx)
      group.volumeTotal += stream.volumePct
      group.streamCount++
      if (stream.muted) group.mutedCount++
    }

    var out = []
    for (var i = 0; i < groups.length; i++) {
      var item = groups[i]
      out.push({
        name: item.name,
        ids: item.ids,
        volumePct: Math.round(item.volumeTotal / item.streamCount),
        streamCount: item.streamCount,
        muted: item.mutedCount === item.streamCount,
        mixedMute: item.mutedCount > 0 && item.mutedCount < item.streamCount
      })
    }

    // El orden de sink-inputs no es una lista de usuario estable; ordenar por
    // nombre mantiene cada aplicación en el mismo sitio al refrescar el mixer.
    out.sort(function(a, b) {
      var an = String(a.name).toLowerCase()
      var bn = String(b.name).toLowerCase()
      return an < bn ? -1 : an > bn ? 1 : 0
    })
    audio.applyApps(out)
  }

  // Aplica el resultado ordenado al modelo vivo. Mismo número de filas → solo
  // se actualizan las propiedades que difieren (los delegados NO se tocan);
  // clear+append queda para altas y bajas reales de apps, que es lo único que
  // debe costarse una recreación de filas.
  function applyApps(out: var): void {
    var m = audio.appsModel
    if (m.count === out.length) {
      for (var i = 0; i < out.length; i++) {
        var o = out[i]
        var r = m.get(i)
        if (r.name !== o.name || r.volumePct !== o.volumePct || r.muted !== o.muted
            || r.mixedMute !== o.mixedMute || r.streamCount !== o.streamCount
            || audio._idsDiffer(r.ids, o.ids))
          m.set(i, o)
      }
    } else {
      m.clear()
      for (var j = 0; j < out.length; j++) m.append(out[j])
    }
  }

  function _idsDiffer(a: var, b: var): bool {
    if (!a || !b || a.length !== b.length) return true
    for (var i = 0; i < a.length; i++)
      if (Number(a[i]) !== Number(b[i])) return true
    return false
  }

  function _pushApp(m: var, out: var): void {
    var idx = parseInt(m[1], 10)
    if (isNaN(idx)) return
    var chunk = m[0]
    // El nombre: el binario (Discord, spotify, chrome) es más amigable y
    // estable que application.name (que en Discord es "WEBRTC VoiceEngine").
    var bin = chunk.match(/application\.process\.binary\s*=\s*"([^"]+)"/)
    var aname = chunk.match(/application\.name\s*=\s*"([^"]+)"/)
    var name = bin ? bin[1] : (aname ? aname[1] : ("App " + idx))
    // `application.process.binary` puede venir como ruta completa. En la fila
    // del mezclador interesa el nombre legible del ejecutable, no `/usr/bin/…`.
    if (name.indexOf("/") >= 0) name = name.substring(name.lastIndexOf("/") + 1)
    name = name.replace(/\.(exe|bin)$/i, "")
    var vol = chunk.match(/Volume:[\s\S]*?(\d+)\s*%/)
    var mt = chunk.match(/Mute:\s*(yes|no)/)
    out.push({
      idx: idx,
      name: name,
      volumePct: vol ? parseInt(vol[1], 10) : 100,
      muted: mt ? mt[1] === "yes" : false
    })
  }

  // Volumen de un grupo de streams de la misma app. Al arrastrar se conserva
  // el control sencillo de una fila por app y todos sus sink-inputs quedan al
  // mismo nivel. `ids` procede del parser de pactl, no de texto del usuario.
  function setAppGroupVolume(ids: var, pct: int): void {
    if (!ids || ids.length === 0) return
    var t = Math.max(0, Math.min(100, pct)) + "%"
    var command = ["sh", "-c",
      "value=\"$1\"; shift; for id do pactl set-sink-input-volume \"$id\" \"$value\"; done",
      "sh", t]
    for (var i = 0; i < ids.length; i++) {
      var idx = parseInt(ids[i], 10)
      if (!isNaN(idx)) command.push(String(idx))
    }
    if (command.length > 5) Quickshell.execDetached(command)
  }

  // Mute de los streams agrupados; si el grupo estaba parcialmente silenciado,
  // el primer clic lo lleva a mute completo y el siguiente lo reactiva entero.
  function setAppGroupMuted(ids: var, m: bool): void {
    if (!ids || ids.length === 0) return
    var state = m ? "1" : "0"
    var command = ["sh", "-c",
      "state=\"$1\"; shift; for id do pactl set-sink-input-mute \"$id\" \"$state\"; done",
      "sh", state]
    for (var i = 0; i < ids.length; i++) {
      var idx = parseInt(ids[i], 10)
      if (!isNaN(idx)) command.push(String(idx))
    }
    if (command.length > 5) Quickshell.execDetached(command)
  }

  // Compatibilidad con acciones puntuales sobre un solo sink-input.
  function setAppVolume(idx: int, pct: int): void {
    audio.setAppGroupVolume([idx], pct)
  }

  // Silenciar/activar un solo sink-input.
  function setAppMuted(idx: int, m: bool): void {
    audio.setAppGroupMuted([idx], m)
  }

  // ── Escrituras de volumen coalescidas ─────────────────────────────────────
  // Al arrastrar el slider llega un cambio por cada % recorrido; cada uno
  // fork-ejecutaba `sh -c wpctl …` (decenas de procesos por gesto, con las
  // lecturas pactl del watcher detrás). El resultado era jank y escrituras que
  // podían aplicarse fuera de orden. Ahora el ÚLTIMO valor gana en una ventana
  // corta: un solo proceso por ventana y siempre el nivel que dejó el dedo.
  property real _pendingVol: -1         // −1 = sin escritura pendiente
  property real _pendingSrcVol: -1
  Timer {
    id: volFlush
    interval: 30
    onTriggered: {
      if (audio._pendingVol >= 0) {
        var v = audio._pendingVol
        audio._pendingVol = -1
        Quickshell.execDetached(["sh", "-c",
          "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " + v.toFixed(2) + " -l 1.0"])
      }
      if (audio._pendingSrcVol >= 0) {
        var s = audio._pendingSrcVol
        audio._pendingSrcVol = -1
        Quickshell.execDetached(["sh", "-c",
          "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 0; wpctl set-volume @DEFAULT_AUDIO_SOURCE@ " + s.toFixed(2) + " -l 1.0"])
      }
    }
  }

  // Volumen absoluto para el slider del panel: SIN OSD (el watcher pactl lo
  // confirmará; suppressUntil evita que el OSD salte durante el arrastre y
  // cierre el panel). El estado local se actualiza al instante (el slider no
  // depende del proceso) y la escritura sale coalescida por el Timer.
  function setVolume(pct: int): void {
    audio.suppressUntil = Date.now() / 1000 + 3
    var target = Math.min(1.0, Math.max(0.0, pct / 100))
    audio.volume = target
    audio.muted = false
    audio._pendingVol = target
    if (!volFlush.running) volFlush.start()
  }

  // Volumen absoluto del micro para el slider de la hoja de Sonido (sin OSD).
  function setSourceVolume(pct: int): void {
    var target = Math.min(1.0, Math.max(0.0, pct / 100))
    audio.sourceVolume = target
    audio.sourceMuted = false
    audio._pendingSrcVol = target
    if (!volFlush.running) volFlush.start()
  }

  Component.onCompleted: {
    // Watcher de eventos + lectura inicial (semilla de estado).
    pactlWatcher.running = true
    audio.readVolume()
  }
}
