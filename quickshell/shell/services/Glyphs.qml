pragma Singleton

import Quickshell
import QtQuick

// Diccionario de glifos: el carácter exacto de cada icono, escrito UNA vez.
//
// Por qué existe: los glifos de la shell no son SVG, son caracteres de una
// fuente, y el código numérico estaba escrito a mano en 142 sitios. El problema
// no era estético: el mismo icono estaba declarado con nombres distintos en
// ficheros distintos (`playGlyph` en tres paneles, `soundOn` y `phHigh` para el
// mismo altavoz, `stopGlyph` y `closeGlyph` para la misma X), así que cambiar
// un glifo era buscar y rezar — y si un panel se quedaba atrás, la shell mostraba
// dos iconos distintos para la misma cosa y no había nada que lo delatara.
//
// Qué hay aquí y qué no: SOLO lo que más de un fichero necesita. Si un glifo lo
// usa un solo componente, vive en ese componente, que es quien lo entiende.
// Meterlo aquí por sistema sería mover código sin quitar ninguna duplicación.
//
// OJO con la fuente: el código numérico no dice nada de qué fuente lo dibuja, y
// un glifo puesto en la fuente que no toca sale como un cuadrado vacío. Cada
// grupo de abajo dice la fuente, y quien lo usa tiene que poner
// `font.family: Theme.fontPhosphor` (o `Theme.fontSymbols`) en el Text. Por eso
// `Theme` y `Glyphs` son dos singletons y no uno: la fuente y el glifo son dos
// decisiones distintas que a veces cambian por separado.
Singleton {
  id: glyphs

  // ── Phosphor (Theme.fontPhosphor) ─────────────────────────────────────────
  // El idioma de iconos de la shell: los del OSD de Ambxst.
  // Batería: una barra (bajo), dos (medio), tres (alto) y el de cargando.
  //
  // Los CÓDIGOS están COMPROBADOS DENTRO DE LA APP, no de memoria ni de la tabla
  // del proyecto. En ese rango de esta fuente hay huecos: 0xE0C1 y 0xE0C7 no
  // tienen glifo y Qt los pinta como un garabato, mientras que el motor de
  // ImageMagick, al no encontrarlos, se va SILENCIOSAMENTE a otra fuente que sí
  // los tiene y los enseña como una batería lo bastante parecida como para dar
  // por bueno el código equivocado. Por eso se miran aquí, en la app.
  readonly property string batteryLow: String.fromCodePoint(0xE0C4)         // una barra
  readonly property string batteryMedium: String.fromCodePoint(0xE0C6)      // dos barras
  readonly property string batteryHigh: String.fromCodePoint(0xE0C2)        // tres barras
  readonly property string batteryCharging: String.fromCodePoint(0xE0BA)    // ph-battery-charging

  readonly property string bluetooth: String.fromCodePoint(0xE0DA)         // ph-bluetooth
  readonly property string bluetoothConnected: String.fromCodePoint(0xE0DC) // ph-bluetooth-connected
  readonly property string check: String.fromCodePoint(0xE182)            // ph-check
  // Cable: md-lan (tres ordenadores en red), el mismo símbolo que usa NetIcon
  // para la conexión cableada. Vive aquí para que el tile de red y el icono de
  // la isla no puedan divergir.
  readonly property string ethernet: String.fromCodePoint(0xF0317)        // md-lan
  readonly property string lightning: String.fromCodePoint(0xE2DE)        // ph-lightning
  readonly property string mic: String.fromCodePoint(0xE326)              // ph-microphone
  readonly property string micOff: String.fromCodePoint(0xE328)           // ph-microphone-slash
  // Pantalla/monitor: md-monitor. Lo usan la card de monitor de la hoja
  // «Pantalla» y la fila «Pantalla» del panel (la que aparece sin backlight).
  readonly property string monitor: String.fromCodePoint(0xF0379)         // md-monitor
  readonly property string music: String.fromCodePoint(0xE340)            // ph-music-notes
  readonly property string pause: String.fromCodePoint(0xE39E)            // ph-pause
  readonly property string play: String.fromCodePoint(0xE3D0)             // ph-play
  // Los tres del escudo de la VPN. También COMPROBADOS DENTRO DE LA APP (la
  // familia entera va en 0xE40A…0xE412 y está riddled de huecos: 0xE414 no
  // tiene glifo y Qt lo pinta como un garabato). La pareja on/off es la que
  // usa Android para el VPN de los ajustes rápidos: escudo con check = hay
  // túnel, escudo tachado = no lo hay.
  readonly property string shield: String.fromCodePoint(0xE40A)           // ph-shield
  readonly property string shieldCheck: String.fromCodePoint(0xE40C)      // ph-shield-check
  readonly property string shieldSlash: String.fromCodePoint(0xE410)      // ph-shield-slash
  readonly property string speakerHigh: String.fromCodePoint(0xE44A)      // ph-speaker-high
  readonly property string speakerOff: String.fromCodePoint(0xE45A)       // ph-speaker-slash
  readonly property string wifiHigh: String.fromCodePoint(0xE4EA)         // ph-wifi-high
  readonly property string close: String.fromCodePoint(0xE4F6)            // ph-x

  // ── Symbols Nerd Font, set "md" (Theme.fontSymbols) ───────────────────────
  // Los MISMOS glifos que usa el OSD en su set "md" (el por defecto). Aquí está
  // la mitad de la razón de ser de este fichero: OsdIcon.qml y
  // QuickSettingsPanel.qml declaraban cada uno su copia de estos cinco, y el
  // comentario de OsdIcon dice literalmente que son "los mismos del panel de
  // ajustes rápidos". Era una invariante sin nada que la hiciera cumplir.
  readonly property string mdMute: String.fromCodePoint(0xF075F)          // altavoz tachado
  readonly property string mdOff: String.fromCodePoint(0xF0581)           // sin ondas
  readonly property string mdLow: String.fromCodePoint(0xF057F)           // 1 onda
  readonly property string mdMedium: String.fromCodePoint(0xF0580)        // 2 ondas
  readonly property string mdHigh: String.fromCodePoint(0xF057E)          // 3 ondas
  // "Ajustes"/"ecualizador": las tres barritas deslizantes (md-tune). Es el
  // glifo de la fila "Avanzado" de las hojas de red. Comprobado en el cmap de
  // la fuente de este equipo (0xF062E).
  readonly property string mdTune: String.fromCodePoint(0xF062E)          // md-tune
  // Engranaje (md-settings): el botón de ajustes de una red GUARDADA en la
  // lista de Wi‑Fi, que abre su IPv4 sin conectarse. Comprobado en el `cmap`
  // de la fuente de este equipo con `fc-list ':charset=f0493'` (0xF0493).
  readonly property string mdSettings: String.fromCodePoint(0xF0493)       // md-settings
  // brightness_1..7, en orden. Se indexa con el nivel 0..100 mapeado a 1..7.
  readonly property var mdBrightness: [
    String.fromCodePoint(0xF00DA), // brightness_1
    String.fromCodePoint(0xF00DB), // brightness_2
    String.fromCodePoint(0xF00DC), // brightness_3
    String.fromCodePoint(0xF00DD), // brightness_4
    String.fromCodePoint(0xF00DE), // brightness_5
    String.fromCodePoint(0xF00DF), // brightness_6
    String.fromCodePoint(0xF00E0)  // brightness_7
  ]

  // Batería, en los mismos tramos del 10 % que usa Android: el índice es el
  // tramo (0 = vacía, 10 = llena) y cada icono es una batería DIBUJADA que se
  // llena de verdad con su tramo. No es una aproximación estética: el propio
  // icono dice el porcentaje, y por eso sustituye al viejo glifo del panel, que
  // solo tenía tres barras y mentía por redondeo. En carga, la misma escala con
  // el rayo dentro. Los códigos salen del `cmap` de la fuente de este equipo
  // (comprobados uno a uno), no de memoria.
  readonly property var mdBattery: [
    String.fromCodePoint(0xF008E), // 0 %   battery-outline
    String.fromCodePoint(0xF007A), // 10 %  battery-10
    String.fromCodePoint(0xF007B), // 20 %  battery-20
    String.fromCodePoint(0xF007C), // 30 %  battery-30
    String.fromCodePoint(0xF007D), // 40 %  battery-40
    String.fromCodePoint(0xF007E), // 50 %  battery-50
    String.fromCodePoint(0xF007F), // 60 %  battery-60
    String.fromCodePoint(0xF0080), // 70 %  battery-70
    String.fromCodePoint(0xF0081), // 80 %  battery-80
    String.fromCodePoint(0xF0082), // 90 %  battery-90
    String.fromCodePoint(0xF0079)  // 100 % battery
  ]
  readonly property var mdBatteryCharging: [
    String.fromCodePoint(0xF0084), // 0 %   battery-charging
    String.fromCodePoint(0xF089C), // 10 %  battery-charging-10
    String.fromCodePoint(0xF0086), // 20 %  battery-charging-20
    String.fromCodePoint(0xF0087), // 30 %  battery-charging-30
    String.fromCodePoint(0xF0088), // 40 %  battery-charging-40
    String.fromCodePoint(0xF089D), // 50 %  battery-charging-50
    String.fromCodePoint(0xF0089), // 60 %  battery-charging-60
    String.fromCodePoint(0xF089E), // 70 %  battery-charging-70
    String.fromCodePoint(0xF008A), // 80 %  battery-charging-80
    String.fromCodePoint(0xF008B), // 90 %  battery-charging-90
    String.fromCodePoint(0xF0085)  // 100 % battery-charging-100
  ]

  // ── Symbols Nerd Font, set "fa" (Theme.fontSymbols) ───────────────────────
  // Font Awesome. Menos usado: solo donde Phosphor no tiene un equivalente claro.
  readonly property string faPower: String.fromCodePoint(0xF011)          // power-off
  readonly property string mdDelete: String.fromCodePoint(0xF01B4)        // md-delete

  // Altura de tinta de los glifos md a pixelSize 40, para normalizar tamaños:
  // los de volumen tienen menos tinta (h ~26-30) que los de brillo (h ~38) y
  // a igual pixelSize el altavoz se vería enano. La tabla vivía copiada en
  // OsdIcon y LevelSlider; aquí es la única fuente (medida en la Symbols Nerd
  // Font instalada, uno a uno). 0 = glifo desconocido.
  readonly property var mdInk40: ({
    0xF057E: 30, 0xF0581: 30, 0xF057F: 26, 0xF0580: 26, 0xF075F: 26,
    0xF00DA: 34, 0xF00DB: 34, 0xF00DC: 34, 0xF00DD: 38, 0xF00DE: 38,
    0xF00DF: 37, 0xF00E0: 38
  })
  function mdInk(cp: int): int { return glyphs.mdInk40[cp] || 0 }
}
