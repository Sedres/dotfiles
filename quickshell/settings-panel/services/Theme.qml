pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Tokens del panel. Paleta + las medidas de DISEÑO, y las medidas son de
// Material 3 Expressive (lo que lleva Android 16/17), no un ojo de autor.
//
// ── De dónde salen los números ───────────────────────────────────────────────
//
// Forma. La escala de radios de Material 3, tal cual:
//   https://m3.material.io/styles/shape/corner-radius-scale
//   0 · 4 · 8 · 12 · 16 · 20 · 28 · 32 · 48
//
// Deslizador. Defaults del propio componente, leídos de su documentación:
//   https://github.com/material-components/material-components-android/blob/
//     master/docs/components/Slider.md
//   pista 16dp con radio = mitad, esquinas interiores 2dp, marcas 4dp,
//   manija 4dp de ancho × 44dp de alto con 2dp de elevación y —esto es lo que
//   define el aspecto expresivo— un HUECO de 6dp entre la manija y la pista.
//
// Interruptor. Mismo sitio: manija `colorOutline` apagado / `colorOnPrimary`
// encendido, pista `colorSurfaceContainerHighest` apagada / `colorPrimary`
// encendida, glifo opcional de 16dp sobre la manija, y un contorno sobre la
// pista apagada que desaparece al encender. La pista es de 52×32 con manija de
// 24, que es el tamaño de M3; el detalle expresivo es que la manija CRECE al
// pulsar y lleva el glifo.
//
// Escalas de color. Los "surface container" de M3 en su gama oscura, que van
// del 4% al 17% de la tinta. Aquí van en alfa sobre el color de fondo, que es lo
// que permite que un fondo translúcido —y se puede cambiar desde este mismo
// panel— se vea a través de todas las superficies.
//
// ── Lo que NO es un token ────────────────────────────────────────────────────
// Cualquier valor que se escriba a mano en un componente en vez de salir de
// aquí. Eso es exactamente lo que hace que dos piezas del mismo panel dejen de
// cuadrar entre ellas, y por eso está prohibido por construcción: si un número
// no está en este archivo, primero se decide aquí y luego se usa.
Singleton {
  id: root

  readonly property string shellSettingsFile: Quickshell.env("HOME") + "/.config/quickshell/shell/config/settings.json"

  // ── Paleta: la del escritorio, no la del panel ──────────────────────────
  // Se leen de config/settings.json de la shell para que el panel combine con
  // el resto. Defaults = los de la shell (Settings.qml).
  property color background: "#000000"
  property color foreground: "#e8edf4"
  property color accent: "#6fc2ff"
  property color muted: "#8b95a5"

  // El cristal del tema activo, con las mismas fórmulas que `Settings.qml` de la
  // shell (`surface`, `glassEdge`, `glassTintColor`): así un menú del panel y
  // uno de la shell se ven igual con el mismo tema.
  property bool glass: false
  property bool glassBlur: true
  property real glassOpacity: 0.6
  property real glassBorder: 0.2
  property real glassHighlight: 0.1
  property real glassTint: 0.08
  readonly property color glassSurface: Qt.alpha(root.background, root.glassOpacity)
  readonly property color glassEdge: Qt.rgba(root.foreground.r, root.foreground.g,
                                             root.foreground.b, root.glassBorder)
  readonly property color glassTintColor: Qt.alpha(root.accent, root.glassTint)
  // Fondo de la ventana del panel: el mismo que el de las superficies de la
  // shell. Con cristal es translúcido (y niri/Quickshell difuminan lo de detrás);
  // sin cristal, sólido.

  // Fondo de la ventana del panel. Con cristal, gris neutro: el fondo del tema
  // (marrón en Liquid glass) no se usa aquí. Clásico no cambia.
  readonly property color panelFill: glass ? "#121212" : background
  // Fondo de la ventana del panel con cristal: un tinte oscuro neutro y casi
  // opaco, para que el texto se lea como en una terminal (kitty) aunque haya
  // algo luminoso detrás. El blur de niri sigue difuminando lo de atrás.
  readonly property color windowTint: Qt.alpha("#101418", 0.84)

  property int _loadSeq: 0
  property int _wantedSeq: 0

  FileView {
    id: watch
    path: root.shellSettingsFile
    watchChanges: true
    onFileChanged: root.loadFromFile()
  }

  Component.onCompleted: loadFromFile()

  function loadFromFile(): void {
    root._loadSeq++
    root._wantedSeq = root._loadSeq
    reader.running = true
  }

  Process {
    id: reader
    command: ["cat", root.shellSettingsFile]
    stdout: StdioCollector {
      onStreamFinished: root._apply(this.text)
    }
  }

  function _apply(raw: string): void {
    if (root._wantedSeq !== root._loadSeq) return
    var t = (raw || "").trim()
    if (t === "") return
    var obj
    try { obj = JSON.parse(t) } catch (e) { return }
    if (typeof obj.background === "string") root.background = obj.background
    if (typeof obj.foreground === "string") root.foreground = obj.foreground
    if (typeof obj.accent === "string") root.accent = obj.accent
    if (typeof obj.muted === "string") root.muted = obj.muted
    if (obj.glass !== undefined) root.glass = !!obj.glass
    if (obj.glassBlur !== undefined) root.glassBlur = !!obj.glassBlur
    if (typeof obj.glassOpacity === "number") root.glassOpacity = obj.glassOpacity
    if (typeof obj.glassBorder === "number") root.glassBorder = obj.glassBorder
    if (typeof obj.glassHighlight === "number") root.glassHighlight = obj.glassHighlight
    if (typeof obj.glassTint === "number") root.glassTint = obj.glassTint
  }

  // Error y peligro. El MISMO rojo que el `Theme` de la shell, no uno parecido:
  // en el sitio donde se avisa de que algo falló, un rojo distinto al del resto
  // del escritorio se lee como un error de tono y no como un aviso.
  readonly property color danger: "#ff8f8f"

  // ══════════════════════════════════════════════════════════════════════════
  // FORMA — escala de radios de Material 3
  // ══════════════════════════════════════════════════════════════════════════
  readonly property int radiusNone: 0
  readonly property int radiusXs: 4      // menús desplegables, marcas de deslizador
  readonly property int radiusS: 8       // botón pequeño, chip con icono
  readonly property int radiusM: 12      // campo de texto, aviso flotante
  readonly property int radiusL: 16      // botón, fila suelta
  readonly property int radiusXl: 20     // botón grande
  readonly property int radiusXxl: 28    // TARJETA de grupo y el panel entero
  readonly property int radiusXxxl: 32

  // El pelo de 1 px. Es el único valor de medida que se repite en todos los
  // bordes del panel, y por eso es un token y no un 1 escrito a mano: 1 px es
  // el borde más fino que se ve, y a 2 px un contorno ya se lee como una
  // sombra.
  readonly property int hairline: 1

  // La "píldora": el radio de un rectángulo tan redondeado que los extremos son
  // dos semicírculos. En M3 no es un valor de la escala sino la regla
  // `height / 2`, que además es lo que dice la ficha del deslizador
  // ("corner size = trackHeight / 2"). Se pone como función para que no se
  // escriba el 16 a mano en 38 sitios distintos con alturas distintas.
  function pill(h: real): real { return h / 2 }

  // ══════════════════════════════════════════════════════════════════════════
  // SUPERFICIES — los "surface container" de M3, en alfa sobre el fondo
  // ══════════════════════════════════════════════════════════════════════════
  // Cuatro niveles, como los cuatro contenedores de M3. `outline` y
  // `outlineVariant` son los dos contornos: el fuerte separa superficies y el
  // débil solo insinúa un borde.
  readonly property real sLow: 0.04      // surfaceContainerLow: la barra lateral
  readonly property real sBase: 0.07     // surfaceContainer: las tarjetas
  readonly property real sHigh: 0.10     // surfaceContainerHigh: el elemento activo
  readonly property real sHighest: 0.14  // surfaceContainerHighest: ventanas y menús
  readonly property real outline: 0.30
  readonly property real outlineVariant: 0.14

  function surface(alpha: real): color { return Qt.alpha(root.foreground, alpha) }

  // La tinta del contorno tiene que poder aclararse con el fondo, para que con
  // un tema claro no se quede un borde negro sobre una superficie clara. Por eso
  // es una FUNCIÓN y no un color fijo.
  function outlineColor(alpha: real): color {
    return Qt.alpha(root.foreground, alpha === undefined ? root.outlineVariant : alpha)
  }

  // Superficie de una ficha, en reposo y con el ratón encima. Los dos niveles
  // (0.07 y 0.12) son los que ya usaba la shell en QuickSettingsPanel, así que
  // el panel y el resto del escritorio comparten la misma respuesta al hover.
  readonly property real cardRest: 0.07
  readonly property real cardHover: 0.12
  function card(hovered: bool): color {
    return Qt.alpha(root.foreground, hovered ? root.cardHover : root.cardRest)
  }

  // El acento, en las tres intensidades que usan los controles. En M3 el color
  // de un control activo es `primary` y su container es `primaryContainer`, que
  // es el mismo tono con menos saturación y más claro; aquí sale con
  // alfa, que es lo que permite que funcione con cualquier acento que elija el
  // usuario sin tener que derivar un tono nuevo.
  readonly property color accentSoft: Qt.alpha(root.accent, 0.16)   // primaryContainer
  readonly property color accentMild: Qt.alpha(root.accent, 0.28)   // pressed / hover de un container
  readonly property real accentStrong: 0.42 // borde de un control activo

  // El "onPrimary": lo que se escribe ENCIMA de un relleno de acento. En un
  // tema oscuro con acento claro suele ser el fondo, y comparar el brillo
  // beats tener dos colores en la config: si el acento es claro, el fondo; si es
  // oscuro, el texto. Sin esto, un acento oscuro dejaba texto oscuro sobre
  // relleno oscuro, ilegible.
  readonly property color onAccent: {
    var a = Qt.lighter(root.accent, 1.0)
    return (a.r * 0.299 + a.g * 0.587 + a.b * 0.114) > 0.55
      ? root.background : root.foreground
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TIPOGRAFÍA — escala de M3 leída en escritorio
  // ══════════════════════════════════════════════════════════════════════════
  // titleLarge es el de la página, titleMedium el de la tarjeta de grupo,
  // bodyLarge el de la fila, bodyMedium el de su descripción, labelLarge el de
  // los valores y labelMedium el terciario. Todo en entero: `font.pixelSize` no
  // acepta decimales y los trunca por su cuenta.
  readonly property int tTitleL: 22     // título de la página
  readonly property int tTitleM: 16     // título de la tarjeta de grupo
  readonly property int tBodyL: 16      // etiqueta de la fila
  readonly property int tBodyM: 13      // descripción de la fila
  readonly property int tLabelL: 14     // valor, unidad, botón
  readonly property int tLabelM: 12     // terciario: unidades, contadores

  // ══════════════════════════════════════════════════════════════════════════
  // REPARTO
  // ══════════════════════════════════════════════════════════════════════════
  // Los márgenes son de 4: 24 px (6 u) de aire entre el panel y su contenido, 16
  // px (4 u) dentro de una tarjeta, 12 px (3 u) entre tarjetas. La rejilla de 4
  // es la de Android y todo el panel se apoya en ella: no hay un solo margen
  // que no sea múltiplo de 4.
  readonly property int pageMargin: 24
  readonly property int sidebarWidth: 320
  readonly property int cardGap: 12     // entre tarjetas de grupo
  readonly property int cardPadX: 20    // aire horizontal DENTRO de una tarjeta
  readonly property int cardPadY: 16
  // Aire entre la cabecera de la página —título, descripción y contador— y la
  // primera tarjeta. Son 20 y no 4 porque la cabecera NO es una superficie: es
  // texto sobre el fondo, y su superficie es la misma que la de la página. Con
  // 4, el contador y la primera tarjeta se leían como un solo bloque de texto y
  // de fichas; el aire que de verdad separa las dos cosas es el que hay dentro
  // de la cabecera (96 de alto para unas tres líneas centradas, unos 14 por
  // lado), y 4 por encima de eso no llegaban ni a 20.
  //
  // 20 = 5 unidades de la rejilla. Es el mismo aire que deja el buscador de la
  // barra lateral con el resto, y por eso las dos columnas empiezan a la misma
  // distancia del borde de arriba de su superficie.
  readonly property int headGap: 20
  // Ancho máximo de la columna de tarjetas. La columna se ESTIRA hasta llenar
  // la página —con 24 de aire a cada lado, el mismo `pageMargin` que la barra
  // lateral usa arriba— y este techo solo evita que en una ventana muy ancha
  // la etiqueta y su control acaben tan lejos que dejen de leerse como la misma
  // fila.
  //
  // De dónde sale el 1080, medido: la tarjeta necesita 40 de aire interno, 56
  // del botón de volver y 360 del control, y con 1080 quedan 624 para el
  // título y su descripción, que es el doble de la etiqueta más larga del
  // panel («Sombra: desplazamiento vertical», 31 caracteres). El doble es el
  // punto en el que seguir estirando ya no aporta nada al leer.
  //
  // Con la ventana que da niri (1422) menos la barra lateral (320) y los dos
  // márgenes (48) quedan 1054, o sea 26 por debajo del techo: aquí la columna
  // ocupa la página entera. Antes se quedaba en 760, que son 147 de aire a cada
  // lado —el 28% de la columna sin usar, y la razón de que las tarjetas se
  // leyeran como un bloque centrado en vez de como el contenido de la página.
  readonly property int rowMaxWidth: 1080
  // Aire vertical entre el rótulo y su descripción. 4 px es una unidad de la
  // rejilla, y con los 2 que había los descendentes de un 16 px y los
  // ascendentes de un 13 px se tocaban: título y descripción se leían como un
  // solo texto de dos tamaños en vez de como dos cosas.
  readonly property int labelGap: 4
  // Entre filas sueltas. 4 por lo mismo: son una lista y tienen que leerse como
  // filas separadas; a 2 no se distinguía dónde terminaba una.
  readonly property int rowGap: 4
  // Separación entre el bloque etiqueta+descripción y los controles cuando la
  // fila tiene deslizador acoplado. En ancho de escritorio, apilar esos dos
  // bloques acerca el slider al texto que explica qué modifica; en una sola
  // línea horizontal quedaban separados por casi doscientas unidades.
  readonly property int stackGap: 8
  readonly property int stackPadY: 12
  // 76 y no 68: es la manija del deslizador (44) más 16 de aire por arriba y por
  // abajo. 68 eran 12 de aire, que en la rejilla de 4 es medio paso y se leía
  // justo. Con 76, 16 = 4 unidades exactas.
  readonly property int rowMinHeight: 76

  // Alto mínimo de celda interactiva. M3 pone 48 dp para el dedo; aquí el
  // puntero es fino y la ventana es de escritorio, pero se deja un suelo de 40
  // para que el blanco de un control que se puede pulsar no sea más pequeño que
  // el blanco que se ve.
  readonly property int touchTarget: 40

  // Hueco que se reserva a la IZQUIERDA del control, para el botón ↺. Lo usan
  // el margen de la etiqueta y el cálculo del ancho del control, así que ambos
  // tienen que salir de este mismo token y no de dos números escritos a mano.
  //
  // 56 = el botón de 40 + 8 de separación del control + 8 de aire desde el
  // texto. Con 48 el texto acababa justo donde empezaba el botón: no se
  // solapaban, pero se leían como una sola pieza.
  readonly property int restoreW: 56

  // Ancho de la columna de control. Es el dato que hace que la etiqueta se
  // parta en dos líneas o no, así que sale de la medida y no del gusto: con la
  // columna estirada a 1080, quitando 40 de aire interno, 56 del botón de
  // volver y los 360 del control, quedan 624 para el texto; en la ventana
  // actual, que da 1054 de columna, son 598.
  // Alto máximo de un desplegable: ocho filas. Caben en la tarjeta sin tapar el
  // campo que lo abre, y a partir de ahí la lista se desplaza.
  readonly property int dropdownMaxHeight: 8 * 40 + 7 * 2 + 8
  readonly property int controlWidth: 320
  // Ancho que se garantiza primero a la etiqueta. Si la ventana se estrecha, el
  // control baja de 360 hasta dejar al texto 180 px; si también se agotaran,
  // prevalece la etiqueta antes que recortar u ocultar el control.
  readonly property int labelMinWidth: 240
  readonly property int controlWidthNarrow: 200

  // ══════════════════════════════════════════════════════════════════════════
  // CAPA DE ESTADO — M3
  // ══════════════════════════════════════════════════════════════════════════
  //
  // La capa de estado es el velo que se echa ENCIMA de una pieza cuando se le
  // pasa el ratón por encima, cuando se pulsa o cuando tiene el foco. Las
  // opacidades son las de la especificación, no un ojo de autor:
  //
  //   https://m3.material.io/styles/interaction/states/applying-states
  //
  //   hover     8 %    pressed  10 %    focus  10 %    dragged  16 %
  //
  // Antes solo había hover, y solo en algunos controles: los tramos del
  // segmentado no tenían NINGUNO. Sin realce de pulsación, pulsar un tramo no
  // producía ninguna señal hasta que la píldora se movía, y con el movimiento
  // que tenía, no se veía ni que había cambiado ni a qué.
  readonly property real stateHover: 0.08
  readonly property real stateFocus: 0.10
  readonly property real statePressed: 0.10
  readonly property real stateDragged: 0.16

  // ══════════════════════════════════════════════════════════════════════════
  // ELEVACIÓN — M3
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Las cifras son de la escala de sombras de M3: 1, 2, 3, 4, 6, 8 y 12 dp de
  // desplazamiento para los niveles 1 a 5. Aquí solo se usa el nivel 1, el de
  // Las piezas small como el indicador del segmentado, y por eso solo hacen
  // falta los dos números de siempre: el desplazamiento y el difuminado.
  //
  // La sombra se pinta a mano, con un degradado, y no con `MultiEffect`. Motivo
  // medido: ni la shell ni el panel usan hoy ningún efecto de Qt —ni una
  // sombra, ni un `ShaderEffect`—, así que el soporte no está probado en este
  // Quickshell; y `Shape`, que sí está, ya se comprobó que no traza bien aquí.
  // Un degradado debajo de la pieza da la misma lectura de "esto está
  // levantado" y no depende de que el efecto funcione.
  readonly property int raiseOffset: 2      // dp: cuánto baja la sombra
  readonly property int raiseBlur: 6         // px: qué tan difusa sale
  readonly property real raiseAlpha: 0.34    // tinta de la sombra al máximo
  // Cuánto tarda en apagarse el aviso de "esto acaba de cambiar". 620 ms es
  // bastante más que un `motionLong` (320) a propósito: si se apaga antes de
  // haberlo visto, no confirma nada; y como se va solo, no deja nada encendido
  // que ya no signifique nada.
  readonly property int changeFlash: 620

  // ══════════════════════════════════════════════════════════════════════════
  // INTERRUPTOR — M3
  // ══════════════════════════════════════════════════════════════════════════
  readonly property int switchTrackW: 52
  readonly property int switchTrackH: 32
  readonly property int switchKnob: 24        // en reposo
  readonly property int switchKnobPressed: 28 // el detalle expresivo: CRECE
  readonly property int switchIcon: 16        // glifo de estado, documentado
  readonly property int switchPad: 2          // aire entre manija y borde

  // ══════════════════════════════════════════════════════════════════════════
  // DESLIZADOR — M3 Expressive
  // ══════════════════════════════════════════════════════════════════════════
  readonly property int sliderTrackH: 16      // alto de la pista
  readonly property int sliderThumbW: 4       // la manija es una BARRA fina
  readonly property int sliderThumbH: 44      // ... pero alta
  readonly property int sliderGap: 6          // hueco manija ↔ pista
  readonly property int sliderInside: 2       // radio de las esquinas de la pista
  readonly property int sliderStop: 4         // marca de los topes
  // Alto total que ocupa el control. La manija mide 44 y es lo que manda: la
  // fila tiene que reservarla aunque el resto de la línea mida 16.
  readonly property int sliderH: 44

  // ══════════════════════════════════════════════════════════════════════════
  // MOVIMIENTO
  // ══════════════════════════════════════════════════════════════════════════
  //
  // ── Por qué aquí no hay ningún muelle ──────────────────────────────────────
  //
  // M3 Expressive es movimiento de MUELLE, y se puso `SpringAnimation` en todo
  // el panel pensando que eso era lo que había. MEDIDO: en este build
  // —Quickshell 0.3.1 con Qt 6.11.2— `SpringAnimation` no anima NADA. No es que
  // vaya lento o que pase de rebote: no mueve ni `x`, ni `width`, ni
  // `rotation`, ni `scale`, ni `opacity`. Los cinco se quedan clavados en su
  // valor de partida mientras la misma propiedad con `NumberAnimation` sí llega
  // al final. Se comprobó con un `ShellRoot` de prueba, muestreando las cinco
  // propiedades en cada salto.
  //
  // Los diez `SpringAnimation` que tenía el panel eran otros tantos noops: la
  // píldora del segmentado no se deslizaba nunca, la manija del interruptor no
  // crecía al pulsarla, la del deslizador no se ensanchaba y el galón del
  // desplegable no giraba. Todo eso pasaba desapercibido porque el resto de la
  // señal —el color de fondo, el de la etiqueta— sí cambiaba, y con eso bastaba
  // para que pareciera que el control respondía.
  //
  // Lo que hay en su lugar es la curva ESTÁNDAR de la propia especificación de
  // Material, `cubic-bezier(0.2, 0, 0, 1)`, que es la que M3 usa para los
  // cambios de estado. Es lo más parecido a un muelle crítico que se puede
  // pedir con `Easing.BezierSpline`: arrancada lenta, más rápida en el centro y
  // cola larga de frenada. Comprobado: con 300 ms va 0 → 37 → 163 → 200.
  //
  //   https://m3.material.io/styles/motion/easing-and-duration/tokens-specs
  //
  // ── Cuál curva en cada caso ───────────────────────────────────────────────
  //   estándar  cambio de estado: encendido, hover, el aro de «acabas de tocar
  //             esto». Es el noventa por ciento de los movimientos del panel.
  //   entra     aparece una pieza: el menú del desplegable. Sin frenada, para
  //             que no sobre un resto de sitio al final.
  //   sale      desaparece una pieza.
  readonly property var curveStandard: [0.2, 0, 0, 1]
  readonly property var curveEnter: [0.05, 0.7, 0.1, 1]
  readonly property var curveExit: [0.3, 0, 0.8, 0.15]

  // Tokens de duración de M3, con el nombre de la especificación. Se nombran
  // solo los que se usan: los demás no sirven de nada y dan la impresión de un
  // catálogo copiado entero.
  readonly property int durShort2: 100     // cambio de color, hover
  readonly property int durShort4: 200     // morph de forma, giro, realce
  readonly property int durMedium1: 250    // cambio de estado de un control
  readonly property int durMedium2: 300    // desplazamiento entre tramos
  readonly property int durMedium4: 400    // entrada de una pieza

  // Los tres nombres cortos que usa el panel, puestos sobre los tokens de
  // arriba. Antes
  // eran 120, 220 y 320, y ninguna era un token de M3; ahora cada una es una
  // cifra de la especificación, que es lo que hace que un número de aquí sea
  // comprobable contra la fuente.
  readonly property int motionShort: durShort2
  readonly property int motionMed: durMedium1
  readonly property int motionLong: durMedium4
}
