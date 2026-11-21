import QtQuick
import qs.services

// Icono de verdad: un glifo de Phosphor, el mismo set que usa la shell.
//
// Antes esto dibujaba cada icono con `Rectangle` y `Rotation`: salían cosas
// reconocibles (el teclado, la campana) y otras que no — el ↺ de "volver al
// valor de inicio" era un `Canvas` con un arco de tres segmentos que no se
// leía como una flecha de vuelta, y el "grabador" era un círculo con otro
// círculo dentro sin ninguna marca de que fuera a grabar. La shell ya tenía la
// fuente instalada; el panel se reinventaba la rueda.
//
// La fuente: /home/sedres/.local/share/fonts/Phosphor-Bold.ttf, familia
// "Phosphor-Bold" (el mismo `Theme.fontPhosphor` de la shell). Trae los 1530
// iconos de Phosphor, así que el mapa de abajo es el NOMBRE oficial de cada
// icono y no un número inventado: van en el PUA, U+E000 en adelante.
//
// `kind` es el nombre (`"columns"`, `"bell"`, `"keyboard"`…), no un código.
// Leer el nombre en el sitio donde se usa vale por un comentario: si el icono
// está mal se ve en el nombre, y no hace falta ir a la hoja de contactos a
// descifrar un 0xE546.
Item {
  id: root

  // ── API ────────────────────────────────────────────────────────────────
  property string kind: ""
  property color color: Theme.foreground
  property real size: 18

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  readonly property bool known: root.kind !== "" && root.kind in root.glyphs

  // Un nombre mal escrito se quejaba solo. Pasó con los dos apartados, que
  // seguían pidiendo "niri" y "shell" como si fueran iconos, y el síntoma fue
  // un apartado sin icono y nada en el log: `visible: false` no dice nada.
  // Este es el aviso que hacía falta.
  Component.onCompleted: {
    if (root.kind !== "" && !root.known)
      console.warn("Icon.qml: no hay glifo para '" + root.kind +
                   "'. Añádelo al mapa de abajo con su nombre oficial de Phosphor.")
  }

  // ── El set ─────────────────────────────────────────────────────────────
  // Solo los que usa el panel, con el nombre oficial de Phosphor. Ampliarlo es
  // añadir una línea; el nombre debe existir en la fuente, que trae los 1530
  // del set completo.
  readonly property var glyphs: ({
    // ── apartados ──
    "app-window":            0xE5DA,   // niri: una ventana con barra
    "pill":                  0xE700,   // shell: la píldora
    "toolbox":               0xECA0,   // Herramientas: lo que se abre desde la píldora
    "user-circle":           0xE4C4,   // Sesión: la sesión del usuario

    // ── secciones de niri ──
    "columns":               0xE546,   // distribución: dos columnas y hueco
    "monitor":               0xE32E,   // monitores (ph-monitor, v2.1.1)
    "stack":                 0xE466,   // decoración: capas superpuestas
    "sparkle":               0xE6A2,   // efectos: animaciones y desenfoque
    "keyboard":              0xE2D8,
    "hand":                  0xE298,   // touchpad
    "mouse":                 0xE33A,   // ratón externo
    "hand-tap":              0xEC90,   // gestos
    "cursor":                0xE1DC,   // puntero
    "image":                 0xE2CA,   // fondos de pantalla
    "timer":                 0xE492,   // temporizador
    "camera":                0xE10E,   // capturas
    "folder":                0xE24A,   // elegir carpeta

    // ── secciones de la shell ──
    "palette":               0xE6C8,
    "clock":                 0xE19A,
    "bell":                  0xE0CE,
    "squares-four":          0xE464,   // lanzador
    "smiley":                0xE436,   // emojis (verificado en icons.ts oficial)
    "calculator":            0xE538,   // calculadora
    "record":                0xE3EE,
    "power":                 0xE3DA,
    "speaker-high":          0xE44A,   // sonido (Phosphor speaker-high)

    // ── tarjetas de grupo ──
    // Un icono por cada pareja que se agrupa. Todos salen de la misma tabla
    // oficial de Phosphor v2.1.1, igual que los de arriba.
    "link-simple":           0xE2E6,   // «van a juego»: la pareja encadenada
    "arrows-out":            0xE0A2,   // la píldora y el lanzador, que se abren
    "arrows-vertical":       0xEB04,   // abrir y cerrar
    "drop":                  0xE210,   // la sombra
    "cloud":                 0xE1AA,   // el desenfoque
    "gauge":                 0xE628,   // la barra de volumen y brillo
    "sliders-horizontal":    0xE434,   // controles en general
    "globe":                 0xE288,   // el idioma: el mundo, en la tarjeta «Idioma»

    // ── acciones ──
    "arrow-counter-clockwise": 0xE038, // ↺ volver al valor de inicio
    "x":                     0xE4F6,
    "magnifying-glass":      0xE30C,
    "copy":                  0xE1CA,
    "check":                 0xE182,   // ✓ de la opción elegida
    "check-circle":          0xE184,   // ✓ del interruptor encendido
    "caret-down":            0xE136,
    "caret-right":           0xE13A,   // sección cerrada en la barra lateral
    "warning":               0xE4E0,
    "pulse":                 0xE000,   // "cambiados"
    "funnel":                0xE266,   // el filtro de la cabecera
    "gear":                  0xE270,   // el título del panel
    "swap":                  0xE83C,   // ↔ el encadenado de la pareja, encendido
    "target":                0xE47C,   // el anillo de foco
    "bluetooth":             0xE0DA,   // conectividad
    // El mismo 0xE4EA que usa la shell para el icono de la radio (`ph-wifi-high`
    // en su Glyphs.qml): los dos paneles hablan el mismo idioma de iconos y el
    // apartado que se llama «Wi‑Fi» salía sin icono porque este nombre no estaba
    // en el mapa, y un nombre que no está no pinta nada —ni siquiera un hueco.
    "wifi":                  0xE4EA,
    // El apartado «Conectividad», que no es ni wifi ni bluetooth sino los dos.
    // Un icono repetido de los de sus secciones parece un error de copypaste, y
    // este (ph-broadcast) es justo lo que quiere decir un apartado de aquí.
    "broadcast":             0xE0F2,
    // Red cableada (ph-plugs-connected) y ajuste avanzado de conexiones
    // (ph-wrench). Los dos nombres oficiales de Phosphor v2.1.1, comprobados
    // contra la tabla del cmap de la fuente instalada: un codepoint que la
    // fuente no tiene no pinta nada, y sin aviso.
    "plugs-connected":       0xEB5A,
    "wrench":                0xE5D4,

    // ── editor de atajos ──
    // Los de las acciones de una fila y el de la cabecera del apartado. Mismos
    // nombres oficiales que el resto; los tres se han comprobado contra la tabla
    // de Phosphor v2.1.1 (no venían en el mapa porque el panel no tenía botones
    // de icono hasta ahora).
    "plus":                  0xE3D4,   // añadir un atajo
    "pencil-simple":         0xE3B4,   // editar uno
    "trash-simple":          0xE4A8,   // borrarlo
    "key":                   0xE2D6,   // un atajo suelto
    "command":               0xE1C4,   // la acción de niri
    "terminal-window":       0xEAE8,   // la acción de shell
    "brackets-curly":        0xE860,   // el «{ … }» del bind
    "floppy-disk":           0xE248   // guardar
  })

  Text {
    anchors.centerIn: parent
    // `visible` en vez de `opacity: 0`: si el nombre no existe en el mapa no
    // sale nada, que es mejor que un cuadrado vacío en su sitio.
    visible: root.known
    text: root.known ? String.fromCodePoint(root.glyphs[root.kind]) : ""
    color: root.color
    font.family: "Phosphor-Bold"
    // El glifo se dibuja alineado a la línea base, y a 18 px el cuerpo del
    // icono queda por debajo del centro óptico. `size` se compensa para que el
    // tamaño pedido sea el del icono, no el de la caja.
    font.pixelSize: Math.round(root.size * 1.22)
    font.weight: Font.Normal
    renderType: Text.NativeRendering
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    Behavior on color { ColorAnimation { duration: 120 } }
  }
}
