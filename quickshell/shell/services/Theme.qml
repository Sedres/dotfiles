pragma Singleton

import Quickshell
import QtQuick

// Fichas de diseño de la shell: los valores que NO son un gusto del usuario sino
// una decisión del proyecto. Vive aparte de `Settings` a propósito, porque las dos
// cosas se portan de forma distinta:
//
//   Settings  lo que el usuario puede cambiar (se persiste en config/settings.json)
//   Theme     lo que significa algo ("esto va en rojo = mira esto")
//
// Que no se mezclen importa por dos razones. Una: `Settings` es un archivo de
// configuración y sus `default*` están para que se puedan leer de un vistazo; si
// ahí mingleasen colores y fuentes, buscar "el rojo" y buscar "lo configurable"
// serían la misma búsqueda con dos respuestas. Dos: un token de `Theme` que
// dependiera de `Settings` (el borde sí: sale del foreground) crearía un ciclo
// de singletons, y los singletons no tienen orden de construcción.
//
// Ni `Theme` depende de `Settings` ni al revés. `Theme` es solo lectura: no
// escribe disco, no tiene relojes, no abre nada. Por eso tampoco necesita que
// nadie lo "siembre" en shell.qml para existir: lo referencia el primer
// componente que lo use.
Singleton {
  id: theme

  // ---------------------------------------------------------------------------
  // Colores semánticos
  // ---------------------------------------------------------------------------
  // El rojo de "mira aquí": crítico, error, peligro. Estaba escrito a mano en 18
  // sitios de 10 ficheros, así que cambiarlo de tono obligaba a cazarlos todos —
  // y era cuestión de tiempo que uno se quedara atrás y "rojo" dejara de
  // significar una sola cosa. No es configurable porque no es un gusto: es un
  // aviso. (Para el gusto están `Settings.accent` y compañía.)
  readonly property color danger: "#ff8f8f"

  // El rojo de "está grabando". También semántico, y también duplicado: los dos
  // paneles del grabador declaraban su propio `recColor` con el mismo valor, que
  // es exactamente la forma que tiene un bug de aparecer.
  readonly property color recording: "#ff5f5f"

  // Ficha seleccionada: fondo y borde con la tinta del estado. La pareja
  // 0.18/0.45 es el idioma de "esto está activo" en el panel rápido (wifi,
  // bluetooth, escalas, perfiles de energía, vpn…): tokenizada para que
  // "activo" signifique siempre la misma intensidad, sea cual sea el matiz.
  readonly property real selectBg: 0.18
  readonly property real selectBorder: 0.45

  // El verde de "va bien / está protegido": el perfil de ahorro y el túnel de la
  // VPN en el panel de ajustes, y el escudo de la VPN sobre el icono de red en la
  // burbuja de estado. Estaba solo en el panel; sube aquí porque ahora lo lee
  // también el NetIcon y dos copias del mismo verde se desincronizan solas.
  readonly property color ok: "#6fd98f"

  // ---------------------------------------------------------------------------
  // Fuentes de iconos
  // ---------------------------------------------------------------------------
  // Los glifos de la shell NO son SVG: son caracteres de una fuente, y el nombre
  // de la fuente estaba escrito a mano en 28 sitios (Phosphor) y 17 (Symbols). El
  // riesgo no era el tamaño del texto, era que un glifo acabara puesto en la
  // fuente que no tocaba y en pantalla saliera un cuadrado vacío.
  readonly property string fontPhosphor: "Phosphor-Bold"
  readonly property string fontSymbols: "Symbols Nerd Font"

  // ---------------------------------------------------------------------------
  // La silueta
  // ---------------------------------------------------------------------------
  // El pelo de 1 px que dibuja el contorno de todas las superficies: la cápsula
  // del island, las burbujas, el selector de reproductores, los botones. Ocho
  // sitios idénticos, todos con el mismo 0.14.
  //
  // Es una FUNCIÓN y no un color fijo a propósito: la silueta sale del
  // foreground del usuario, así que si alguien pone un tema claro tiene que
  // aclararse con él. `Theme.silhouette(Settings.foreground)` mantiene la
  // dependencia en el punto de uso, donde se lee de un vistazo, y deja el 0.14
  // en un solo sitio.
  function silhouette(base, alpha) {
    return Qt.alpha(base, alpha === undefined ? 0.14 : alpha)
  }

  // La "píldora": el radio de un rectángulo tan redondeado que los extremos son
  // dos semicírculos. No es un valor de la escala de Material sino la REGLA
  // `height / 2`, que además es lo que dice la ficha del deslizador ("corner
  // size = trackHeight / 2"). Es una función y no un número para que no se
  // escriba un 16 o un 20 suelto en cada sitio con una altura distinta.
  function pill(h) {
    return h / 2
  }

  // El color del nivel de batería: rojo al criticarse, naranja al bajar, el
  // acento en lo normal y verde con la carga llena.
  //
  // Vive aquí y no en el componente que la dibuja porque hay dos cosas que la
  // necesitan —el arco de la isla y el aviso de los ajustes rápidos— y dos
  // copias de una regla de umbrales es una de las que se desincronizan sin que
  // nadie se entere: el arco se pone rojo y el número no, o al revés, y no se
  // sabe cuál de los dos va tarde.
  function batteryColor(level) {
    return level <= 15 ? Qt.color("#f28b82")   // crítico
         : level <= 30 ? Qt.color("#fab387")   // bajo
         : level <= 60 ? Settings.accent       // normal
         : Qt.color("#a6e3a1")                 // bueno
  }

  // ---------------------------------------------------------------------------
  // DESLIZADOR — M3 Expressive
  // ---------------------------------------------------------------------------
  //
  // Las cifras son las de la ficha oficial del componente, no un ojo de autor:
  //
  //   https://github.com/material-components/material-components-android/blob/
  //     master/docs/components/Slider.md
  //
  //   pista     16 dp de alto, radio = alto/2 → extremos de semicírculo
  //   manija    4 dp de ANCHO × 44 dp de alto
  //   hueco     6 dp entre la manija y la pista
  //   esquinas  2 dp en las esquinas de la pista que miran a la manija
  //
  // La manija NO toca la pista: vuela con 6 px de aire a los lados, y por eso es
  // una barra vertical de 4 px y no el botón redondo de un slider clásico. Es el
  // detalle que hace el componente reconocible, y es también lo que hace que el
  // sitio que lo usa tenga que reservar 44 px de alto aunque la pista mida 16.
  //
  // Son los MISMOS números que usa el panel de ajustes, y están escritos aquí y
  // allí por el mismo motivo: si los dos dibujaran la figura con medidas
  // distintas, la misma pieza se vería de dos maneras según dónde saliera, que
  // es justo lo que se quiso evitar.
  readonly property int sliderTrackH: 16      // alto de la pista
  readonly property int sliderThumbW: 4       // la manija es una BARRA fina
  readonly property int sliderThumbH: 44      // ... pero alta
  readonly property int sliderGap: 6          // hueco manija ↔ pista
  readonly property int sliderInside: 2       // radio de las esquinas de la pista

  // ---------------------------------------------------------------------------
  // MOVIMIENTO — la curva de Material
  // ---------------------------------------------------------------------------
  //
  // M3 Expressive pide movimiento de muelle para estos gestos, y en esta máquina
  // no hay muelle: `SpringAnimation` no anima ni `x`, ni `width`, ni `rotation`,
  // ni `scale`, ni `opacity` —comprobado con un `ShellRoot` de prueba—, así que
  // se queda clavada en el valor de partida. En su lugar va la curva estándar de
  // la especificación, `cubic-bezier(0.2, 0, 0, 1)`, que es lo más parecido a un
  // muelle crítico que se puede pedir aquí.
  //
  //   https://m3.material.io/styles/motion/easing-and-duration/tokens-specs
  readonly property var curveStandard: [0.2, 0, 0, 1]
  readonly property int durShort2: 100        // cambio de color, realce
  readonly property int durShort4: 200        // morph de forma
  readonly property int durMedium1: 250       // cambio de estado de un control
  // Duraciones usadas por el island (morphs de superficie).
  readonly property int durFade: 150          // fundido de contenidos
  readonly property int durMorph: 160         // morph de forma (entrada)
  readonly property int durClose: 300         // recogida del pill
  // Otras duraciones usadas por el island.
  readonly property int durTiny: 130
  readonly property int durShort: 140
  readonly property int durShort3: 180
  readonly property int durShort5: 220
  readonly property int durMedium2: 240
  readonly property int durMedium3: 260
  readonly property int durLong: 320
  readonly property int durLong2: 340
  readonly property int durShort6: 170
  readonly property int durShort7: 190
  readonly property int durMedium4: 280
}
