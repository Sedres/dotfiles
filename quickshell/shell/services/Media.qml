pragma Singleton

import Quickshell
import Quickshell.Services.Mpris
import QtQuick

import qs.services

// Reproductor multimedia (MPRIS) para la burbuja de medios del island.
//  - Backend: el servicio NATIVO de Quickshell (Quickshell.Services.Mpris),
//    que ya viene en el paquete: monitoriza en D-Bus los reproductores
//    org.mpris.MediaPlayer2.* (NameOwnerChanged) y sus PropertiesChanged
//    (título, artista, estado, Seeked…) SIN polling ni subprocesos. El
//    comentario original ("Quickshell 0.3 no trae módulo D-Bus") era inexacto:
//    el módulo existe desde 0.3.0 y está en el paquete de Arch verificado aquí.
//  - La posición la DERIVA el propio módulo en C++ (base + reloj y velocidad
//    real); aquí solo se fuerza la reevaluación de las bindings mientras suena
//    (Timer de 250 ms que emite `positionChanged`, patrón que el propio módulo
//    documenta, mucho más barato que el reloj interno + poll de 1 s de antes).
//  - Unidades: el módulo da position/length en SEGUNDOS; aquí se exponen en µs
//    (misma API que antes, `real` porque los µs no caben en int de 32 bits).
//  - Selección: `selectedPlayer` (nombre D-Bus) si sigue vivo; si no, el primer
//    reproductor NO detenido (o el primero). Si el elegido se detiene, la
//    burbuja se retira (available=false) como antes; si la lista queda vacía,
//    también.
//  - Acciones: playPause/next/previous/stop son métodos nativos del módulo;
//    seekTo(ms) escribe `player.position` en segundos (el módulo elige
//    SetPosition absoluto cuando conoce el trackId y cae a Seek relativo si no
//    — elimina la sonda manual `_canSetPosition` y el Timer `seekSync`).
//  - `expanded`/`panelWidth`/`panelHeight` son la fuente de verdad del morph
//    de la burbuja (MediaBubble) y del área "fantasma" del PanelCatcher.
Singleton {
  id: media

  // ── Estado del reproductor ─────────────────────────────────────────────────
  property bool expanded: false         // burbuja de medios expandida
  readonly property bool isOpen: expanded
  property var players: []              // TODOS los reproductores (selector):
                                        // [{player, identity, title, status}]
  property string selectedPlayer: ""    // nombre D-Bus del elegido

  // Dimensiones del panel expandido (morph de la burbuja de medios):
  // mini-player compacto horizontal (380×204). El alto cuenta con la cabecera,
  // la carátula de 54, la etiqueta de fuente, el título/artista, el espectro,
  // la barra de progreso a la altura del resto del sistema
  // (`Theme.sliderThumbH`), los tiempos a los lados y los controles debajo.
  readonly property int panelWidth: 380
  readonly property int panelHeight: 204

  // ── Acceso al reproductor elegido (reactivo al selector y al bus) ──────────
  property int _selectedIndex: -1
  readonly property var player:
    media._selectedIndex >= 0 && media._selectedIndex < Mpris.players.values.length
      ? Mpris.players.values[media._selectedIndex]
      : null
  readonly property bool _hasPlayer: media.player !== null
    && media.player !== undefined

  readonly property string status: !media._hasPlayer ? "stopped"
    : media.player.isPlaying ? "playing"
    : media.player.playbackState === MprisPlaybackState.Paused ? "paused"
    : "stopped"

  readonly property bool playing: media.status === "playing"

  // La burbuja se muestra mientras haya un reproductor elegido y ese
  // reproductor no esté detenido (igual que antes). Al dejar de haber
  // contenido, la burbuja se retira (colapsa).
  readonly property bool available: media._hasPlayer && media.status !== "stopped"
  onAvailableChanged: { if (!media.available) media.expanded = false }

  readonly property string title: media._hasPlayer ? media.player.trackTitle : ""
  readonly property string artist: media._hasPlayer ? media.player.trackArtist : ""
  readonly property string artUrl: media._hasPlayer ? media.player.trackArtUrl : ""
  readonly property string trackId: media._hasPlayer
    ? String(media.player.metadata["mpris:trackid"] || "") : ""
  readonly property string identity: media._hasPlayer ? media.player.identity : ""
  readonly property string playerName: media._hasPlayer ? media.player.dbusName : ""

  // Longitud en µs (el módulo la da en segundos; sin soporte → 0).
  readonly property real lengthUs: media._hasPlayer && media.player.lengthSupported
    ? Math.round(media.player.length * 1000000)
    : 0

  // ── Posición en vivo ───────────────────────────────────────────────────────
  // `position` del módulo (segundos) se actualiza SOLO por señales (Seeked);
  // mientras suena, este Timer de 250 ms fuerza la reevaluación de las
  // bindings que la leen (patrón documentado por el módulo: emitir
  // positionChanged manualmente). Coste: un Timer, cero subprocesos.
  Timer {
    id: posClock
    interval: PowerProfile.saving ? 1000 : 250
    repeat: true
    running: media.playing
    onTriggered: { if (media.player) media.player.positionChanged() }
  }

  // Posición actual en µs (posición estimada en vivo mientras suena).
  readonly property real displayPosUs: media._hasPlayer
    ? Math.round(media.player.position * 1000000)
    : 0

  readonly property real progress: media.lengthUs > 0
    ? Math.max(0, Math.min(1, media.displayPosUs / media.lengthUs))
    : 0

  readonly property int lengthMs: Math.round(media.lengthUs / 1000)
  readonly property int elapsedMs: Math.round(media.displayPosUs / 1000)

  // ── Selección de reproductor (selector del panel) ──────────────────────────
  function _statusOf(p: var): string {
    return p.isPlaying ? "playing"
      : p.playbackState === MprisPlaybackState.Paused ? "paused"
      : "stopped"
  }

  // Reconstruye la lista del selector y resuelve la selección. Es barato
  // (arrays de pocos elementos) y solo corre con eventos reales del bus.
  function rebuildPlayers(): void {
    var vals = Mpris.players.values
    var out = []
    for (var i = 0; i < vals.length; i++) {
      var p = vals[i]
      out.push({ player: p.dbusName, identity: p.identity || "",
                 title: p.trackTitle || "", status: media._statusOf(p) })
    }
    media.players = out

    if (vals.length === 0) {
      media._selectedIndex = -1
      media.selectedPlayer = ""
      return
    }

    // El elegido si sigue vivo; si no, el primer reproductor NO detenido.
    var idx = -1
    for (var j = 0; j < vals.length; j++) {
      if (vals[j].dbusName === media.selectedPlayer) { idx = j; break }
    }
    if (idx < 0) {
      for (var k = 0; k < vals.length; k++) {
        if (vals[k].playbackState !== MprisPlaybackState.Stopped) { idx = k; break }
      }
      if (idx < 0) idx = 0
      media.selectedPlayer = vals[idx].dbusName
    }
    if (idx !== media._selectedIndex) media._selectedIndex = idx
  }

  // Cambiar de reproductor desde el selector del panel.
  function selectPlayer(name: string): void {
    if (name === media.selectedPlayer) return
    var vals = Mpris.players.values
    for (var i = 0; i < vals.length; i++) {
      if (vals[i].dbusName === name) {
        media.selectedPlayer = name
        media._selectedIndex = i
        media.rebuildPlayers()   // actualiza la marca activa del selector
        return
      }
    }
  }

  Connections {
    target: Mpris.players
    function onObjectInsertedPost() { media.rebuildPlayers() }
    function onObjectRemovedPost() { media.rebuildPlayers() }
  }
  // Mantiene el selector al día (título/estado del elegido) sin polling.
  Connections {
    target: media.player
    function onTrackTitleChanged() { media.rebuildPlayers() }
    function onPlaybackStateChanged() { media.rebuildPlayers() }
    function onIdentityChanged() { media.rebuildPlayers() }
  }

  // ── Abrir / cerrar (burbuja) ───────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    // Antes solo cerraba el panel y la vista "hoy", los dos que comparten
    // capturador de clics con ella: el resto (menú de energía, fondos, lanzador,
    // los dos paneles del pill y el overlay de captura) se quedaba abierto, y
    // como todos morfifican el mismo island, la burbuja se quedaba pegada a un
    // pill que ya no era el suyo.
    Surfaces.open("media")
    media.expanded = true
  }
  function close(): void {
    media.expanded = false
  }
  function toggle(): void {
    if (media.expanded) media.close()
    else media.open()
  }

  // ── Controles (métodos nativos del módulo MPRIS) ───────────────────────────
  function playPause(): void { if (media._hasPlayer) media.player.togglePlaying() }
  function next(): void { if (media._hasPlayer) media.player.next() }
  function previous(): void { if (media._hasPlayer) media.player.previous() }
  function stop(): void { if (media._hasPlayer) media.player.stop() }

  // Seek: se pide en SEGUNDOS al módulo (SetPosition absoluto si conoce el
  // trackId; si no, Seek relativo). Solo se escribe si el reproductor lo
  // soporta realmente; si no, no hay dónde buscarlo.
  function seekTo(ms: int): void {
    if (!media._hasPlayer || media.lengthUs <= 0) return
    var targetS = ms / 1000
    if (media.player.canSeek && media.player.positionSupported) {
      media.player.position = targetS
    } else if (media.player.canSeek) {
      media.player.seek(targetS - media.displayPosUs / 1000000)
    }
  }

  Component.onCompleted: media.rebuildPlayers()
}