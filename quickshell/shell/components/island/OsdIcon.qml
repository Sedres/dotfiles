import QtQuick

import qs.services

// Icono del OSD con glifos de Nerd Font (sin assets, familia `fontFamily`):
//   kind = "volume"      altavoz con N ondas según `level` (se cambia de glifo)
//   kind = "muted"       altavoz tachado (coloreado en rojo desde Island)
//   kind = "brightness"  sol ligado al nivel (estilo Ambxst): en el set "md" el
//                        glifo cambia con el nivel (brightness_1..7), igual que
//                        el panel de ajustes; en "ph"/"fa" (un solo glifo de
//                        sol) gira media vuelta (0..180°) y crece, animado con
//                        OutQuart.
//
// `iconSet` elige el estilo de glifos:
//   "md"  Material Design: los MISMOS glifos del panel de ajustes rápidos
//        (brightness_1..7 y volume_low/medium/high con Symbols Nerd Font).
//        Por defecto: coherencia de diseño con el panel.
//   "ph"  Phosphor (fuente Phosphor-Bold): los mismos iconos del OSD de Ambxst
//        (altavoz relleno con ondas y sol).
//   "fa"  Font Awesome: altavoz relleno y universal (f026/f027/f028, sol f185)
//
// Animaciones:
//   - Al abrir el OSD el altavoz gira una vuelta y entra con un spring.
//   - El sol (sets ph/fa) gira según el nivel y crece con él (0,8→1,0), siempre
//     suave con `Behavior` + OutQuart: nunca rebota ni se queda torcido.
Item {
  id: icon

  property string kind: "volume"   // volume | muted | brightness
  property color color: "white"
  property int level: 0            // 0..100 (ondas del altavoz y tamaño del sol)
  property bool osdOpen: false     // visible mientras el OSD está abierto
  property bool snap: false        // salta al instante al alternar tipo de OSD
  property string fontFamily: Theme.fontSymbols
  // "md" es el de verdad: lo dice la cabecera del fichero y lo que trae
  // Settings.defaultOsdIconSet. Estaba puesto "fa" aquí, que además era un valor
  // inalcanzable (la única instancia del shell siempre sobrescribe con
  // Settings.osdIconSet), y el comentario no mencionaba "ph", que sí existe.
  property string iconSet: "md"    // "md" | "ph" | "fa"

  // ── Glifos Font Awesome ────────────────────────────────────────────────────
  readonly property string faOff: String.fromCodePoint(0xF026) // altavoz/X (mute, sin sonido)
  readonly property string faLow: String.fromCodePoint(0xF027) // altavoz + 1 onda
  readonly property string faHigh: String.fromCodePoint(0xF028) // altavoz + 2 ondas
  readonly property string faSun: String.fromCodePoint(0xF185) // sol octofoil

  // ── Glifos Material Design ─────────────────────────────────────────────────
  // mdMute/mdOff/mdLow/mdMedium/mdHigh y mdBrightness viven en Glyphs. Estaban
  // declarados aquí Y en QuickSettingsPanel, y la cabecera de este fichero
  // dice que el set "md" usa "los MISMOS glifos del panel de ajustes
  // rápidos": era una invariante sin nada que la hiciera cumplir.
  readonly property int mdBrightnessIdx: Math.max(1, Math.min(7, Math.ceil(icon.level / 100 * 7)))
  readonly property bool useMd: icon.iconSet === "md"

  // ── Glifos Phosphor (los mismos del OSD de Ambxst, fuente Phosphor-Bold) ──
  readonly property string phMute: String.fromCodePoint(0xE45C) // altavoz con X (mute y 0 %)
  // (0xE44E "sin ondas" no se usa: el 0 % ya va con el glifo de X)
  readonly property string phLow: String.fromCodePoint(0xE44C)  // altavoz + 1 onda (<33 %)
  // phHigh es Glyphs.speakerHigh: el mismo altavoz que usa RecordPanel y
  // ChronoPanel, y antes cada uno tenía su copia del código numérico.
  readonly property string phSun: String.fromCodePoint(0xE472)  // sol relleno
  readonly property bool usePh: icon.iconSet === "ph"

  readonly property bool useMic: icon.kind === "mic" || icon.kind === "mic-muted"

  // Fuente del glifo: Phosphor cuando se usa su set; si no, la configurada.
  readonly property string glyphFont: icon.useMic ? Theme.fontPhosphor
    : (icon.usePh ? Theme.fontPhosphor : icon.fontFamily)

  // Tamaño del sol según brillo ("md" no escala: el glifo brightness_1..7 ya
  // aporta el cambio, igual que en el panel; "ph" usa el rango de Ambxst 0,8→1,0
  // y "fa" casi no crece).
  readonly property real sunScale: icon.useMd
    ? 1
    : (icon.usePh ? 0.8 + icon.level / 100 * 0.2 : 0.85 + icon.level / 100 * 0.2)

  // Rotación ligada al nivel (solo sets con glifo único de sol, ph/fa): media
  // vuelta de 0% a 100% como en Ambxst. El set md no rota (el glifo cambia).
  readonly property real sunRotation: (icon.kind === "brightness" && !icon.useMd)
    ? Math.max(0, Math.min(180, icon.level / 100 * 180))
    : 0

  // Glifo según tipo, nivel y estilo (más volumen = más ondas; más brillo = más sol).
  readonly property string glyph: {
    if (icon.useMic) {
      return icon.kind === "mic-muted" ? Glyphs.micOff : Glyphs.mic
    }
    if (icon.kind === "brightness") {
      if (icon.useMd) return Glyphs.mdBrightness[icon.mdBrightnessIdx - 1]
      if (icon.usePh) return icon.phSun
      return icon.faSun
    }
    // Phosphor: umbrales de Ambxst pero con el 0 % tratado como mute (X roja).
    if (icon.usePh) {
      if (icon.kind === "muted") return icon.phMute // X en silencio o al 0 % (roja)
      if (icon.level < 33) return icon.phLow        // 1 onda: tercio bajo
      return Glyphs.speakerHigh                   // 2 ondas: tercio medio/alto
    }
    if (icon.useMd) {
      if (icon.kind === "muted") return Glyphs.mdMute // X solo en silencio real
      if (icon.level <= 0) return Glyphs.mdOff        // 0% = sin audio
      if (icon.level <= 33) return Glyphs.mdLow       // 1 onda: tercio bajo
      if (icon.level <= 66) return Glyphs.mdMedium    // 2 ondas: tercio medio
      return Glyphs.mdHigh                            // 3 ondas: tercio alto
    }
    // fa
    if (icon.kind === "muted") return icon.faOff      // X solo en silencio real
    if (icon.level <= 0) return icon.faOff            // 0% = sin audio
    if (icon.level < 50) return icon.faLow           // 1 onda: justo antes de la mitad
    return icon.faHigh                                // 2 ondas: desde la mitad
  }

  // ── Aparición / cierre ─────────────────────────────────────────────────────
  opacity: icon.osdOpen ? 1 : 0
  scale: icon.kind === "brightness" ? 1 : (icon.osdOpen ? 1 : 0.2)
  Behavior on opacity { NumberAnimation { duration: 140 } }
  Behavior on scale { NumberAnimation { duration: 480; easing.type: Easing.OutBack } }

  // Tamaño del glifo del OSD normalizado por tinta (set "md"): los glifos de
  // volumen tienen menos tinta (h ~26-30) que los de brillo (h ~38) a igual
  // pixelSize, y el altavoz se vería enano. Se escala cada glifo para igualar
  // la altura de tinta del brillo más alto (~38/40). En ph/fa se mantiene el
  // tamaño del host (rellenar la caja). La tabla vive en `Glyphs.mdInk`.
  readonly property real glyphPixelSize: {
    if (!icon.useMd) return Math.ceil(icon.height)
    var ink = Glyphs.mdInk(icon.glyph.codePointAt(0))
    if (!ink) return Math.ceil(icon.height)
    return Math.max(Math.ceil(icon.height), Math.round(Math.ceil(icon.height) * 38 / ink))
  }

  // Host del glifo: solo el sol gira según el nivel y crece (volumen se queda
  // quieto y usa la escala del root). Ambas animadas con Behavior + OutQuart,
  // igual que el OSD de Ambxst (300 ms).
  Item {
    id: glyphHost
    anchors.fill: parent
    scale: icon.kind === "brightness" ? icon.sunScale : 1
    rotation: icon.sunRotation
    Behavior on scale {
      enabled: !icon.snap
      NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
    }
    Behavior on rotation {
      enabled: !icon.snap
      NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
    }

    Text {
      anchors.centerIn: parent
      text: icon.glyph
      color: icon.color
      font.family: icon.glyphFont
      font.pixelSize: icon.glyphPixelSize
    }
  }

  // ── Giro del altavoz al abrir (vuelta completa, acumulativo) ───────────────
  NumberAnimation {
    id: spinAnim
    target: icon
    property: "rotation"
    duration: 480
    easing.type: Easing.OutCubic
  }

  function spin(clockwise: bool): void {
    // Paramos cualquier animación de rotación previa y partimos SIEMPRE de 0°,
    // para que el giro no acumule desviaciones entre aperturas del OSD.
    spinAnim.running = false
    icon.rotation = 0
    spinAnim.from = 0
    spinAnim.to = clockwise ? 360 : -360
    spinAnim.start()
  }

  // Al abrir el OSD, el altavoz gira una vuelta completa.
  onOsdOpenChanged: {
    if (icon.osdOpen) {
      if (icon.kind === "volume" || icon.kind === "muted") icon.spin(true)
    } else {
      // Al cerrar: frenamos el giro del altavoz y resetamos a 0°.
      // (El sol no se toca: su rotación es una ligadura al nivel.)
      spinAnim.running = false
      icon.rotation = 0
    }
  }
}