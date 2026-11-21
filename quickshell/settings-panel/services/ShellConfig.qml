pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Ajustes de la SHELL (la píldora/island), en el mismo formato que los de niri
// para que el panel pueda tratarlos igual.
//
// LECTURA: un solo `cat` de config/settings.json al abrir. Es el mismo camino
// que usa Theme.qml, y a propósito NO el IPC `settings getValue` de la shell:
// ese es un proceso por clave: con casi cincuenta ajustes serían casi cincuenta
// arranques de `qs` solo para pintar la página. Un IPC por
// clave saldría más caro que leer el único JSON.
//
// ESCRITURA: por el IPC de la shell (`settings setValue`), NO editando el JSON.
// La diferencia importa: el IPC persiste atómico (tmp + mv) y hace que la shell
// se aplique el valor en caliente, mientras que escribir el archivo a mano
// compite con el guardado de la propia shell —que también escribe ese mismo
// archivo— y un ajuste puede perderse en medio. La shell además convierte el
// tipo (número, true/false o texto), así que aquí solo se le pasa texto.
Singleton {
  id: root

  readonly property string settingsFile:
    Quickshell.env("HOME") + "/.config/quickshell/shell/config/settings.json"

  property var values: ({})
  property bool loaded: false

  signal valuesReloaded()
  // Cambio venido de fuera (otro programa o a mano): las claves que cambiaron
  // sin que este panel las tocara. ConfigPanel re-toma la foto de esas claves
  // (igual que con NiriConfig.onExternalChange).
  signal externalChange(var ids)

  property int _seq: 0

  // Escrituras propias pendientes de confirmación (id → ms de cuando se
  // pidieron). Al llegar el cambio por el vigilante se descuentan: lo propio
  // se confirma y conserva su marca de «cambiado»; lo demás es externo.
  property var _ownPending: ({})

  // ---------------------------------------------------------------------------
  // Definiciones. Curadas a propósito: fuera queda el estado interno que la
  // shell usa para recordar cosas (timerLastSec, recordLastMode, btPower…), que
  // no es configuración sino memoria de la sesión, y ponerlo aquí solo
  // llenaría la página de filas que no significan nada.
  //   type: bool | int | float | enum | string | color
  //   picker: "dir" | "file" — botón con el selector de archivos. Solo en los que
  //           guardan una RUTA. Los comandos (`systemctl poweroff`, `foot -e`)
  //           NO lo llevan: el selector daría el binario sin sus argumentos.
  //   invert: la clave del JSON dice lo contrario de lo que enseña el panel (ver
  //           la nota equivalente en NiriConfig). Encendido = la función está
  //           activada, siempre.
  // ---------------------------------------------------------------------------
  property var defs: [
    // ── Tema de la shell ──
    // No guarda una clave suelta: aplica la paleta y el cristal enteros, así
    // que este ajuste se manda al verbo `theme` de la shell (ver setValue) en
    // vez de a `settings setValue`. El valor que se lee y se pinta es `theme`,
    // la misma clave que usa la terminal (`tema`).
    //
    // `optionsFrom: "temas"` pide el catálogo por IPC a la shell, que es donde
    // vive (shell/services/Themes.qml): añadir un tema allí lo hace aparecer
    // aquí sin duplicar la lista en el panel.
    { id: "theme", type: "enum", control: "dropdown", optionsFrom: "temas",
      default: "default",
      label: Lang.tr("set.theme"),
      desc: Lang.tr("set.theme.d"),
      section: "shell-themes" },
    // ── Generación de color a partir del fondo ──
    { id: "colores-del-fondo", type: "action", action: "colores-del-fondo",
      button: Lang.tr("set.colores-del-fondo.b"),
      label: Lang.tr("set.colores-del-fondo"),
      desc: Lang.tr("set.colores-del-fondo.d"),
      section: "shell-appearance" },
    { id: "colorsFromWallpaper", type: "bool", after: "colores-del-fondo",
      label: Lang.tr("set.colorsFromWallpaper"),
      desc: Lang.tr("set.colorsFromWallpaper.d"),
      section: "shell-appearance" },
    // Los dos mandos de CÓMO se lee la imagen. Los valores que se guardan son los
    // de matugen (`tonal-spot`, `value`) y los rótulos son de aquí: el
    // `settings.json` queda legible y la pantalla, en español.
    //
    // Lo que guardan no es un matiz suelto: es una RECETA. Con la misma foto, las
    // combinaciones de estos dos dan colores distintos, y todas se midieron en los
    // trece fondos de esta máquina: ninguna da un gris sin color ni baja de 12:1
    // sobre el negro. Entre `De la foto` y `Vivo`, el salto es irregular —de +2 a
    // +18 de croma según la foto—, así que no hay una que sea mejor siempre: en la
    // luna `Vivo` está muy bien y en las montañas apenas se nota.
    //
    // En el criterio, «El color del fondo» es el de partida: el color DOMINANTE de
    // la imagen, el que la representa. Los otros cuatro son los `--prefer` de
    // matugen —extremos como el brillo más alto o el más saturado— y fuerzan el
    // matiz a mano; en una foto con un brillo casi gris se llevan el acento a ese
    // gris, de ahí que no sean el de partida.
    { id: "colorSchemeType", type: "enum",
      options: ["tonal-spot", "vibrant"],
      labels: [Lang.tr("set.colorSchemeType.o0"), Lang.tr("set.colorSchemeType.o1")],
      label: Lang.tr("set.colorSchemeType"),
      desc: Lang.tr("set.colorSchemeType.d"),
      section: "shell-appearance" },
    { id: "colorSchemePrefer", type: "enum",
      options: ["dominant", "value", "lightness", "darkness", "saturation"],
      labels: [Lang.tr("set.colorSchemePrefer.o0"), Lang.tr("set.colorSchemePrefer.o1"), Lang.tr("set.colorSchemePrefer.o2"), Lang.tr("set.colorSchemePrefer.o3"), Lang.tr("set.colorSchemePrefer.o4")],
      label: Lang.tr("set.colorSchemePrefer"),
      desc: Lang.tr("set.colorSchemePrefer.d"),
      section: "shell-appearance" },
    // El acento, además de dentro de la shell, en las ventanas de niri. Es un
    // ajuste de la SHELL (vive en su settings.json) aunque su efecto se vea en
    // niri, porque el color lo calcula la shell. No lleva `after`: al encenderlo
    // la propia shell lo aplica (ver WallpaperColors), sin pasar por una acción.
    { id: "niriColorsFromWallpaper", type: "bool",
      label: Lang.tr("set.niriColorsFromWallpaper"),
      desc: Lang.tr("set.niriColorsFromWallpaper.d"),
      section: "shell-appearance" },
    // Ajustes del cristal (los fija el tema, pero se pueden afinar aquí). `glass`
    // en sí no tiene fila: lo decide el tema elegido arriba.
    { id: "glassOpacity", type: "float", min: 0, max: 1, step: 0.05, decimals: 2,
      label: Lang.tr("set.glassOpacity"), desc: Lang.tr("set.glassOpacity.d"),
      section: "shell-appearance" },
    { id: "glassTint", type: "float", min: 0, max: 1, step: 0.01, decimals: 2,
      label: Lang.tr("set.glassTint"), desc: Lang.tr("set.glassTint.d"),
      section: "shell-appearance" },
    { id: "glassHighlight", type: "float", min: 0, max: 1, step: 0.01, decimals: 2,
      label: Lang.tr("set.glassHighlight"), desc: Lang.tr("set.glassHighlight.d"),
      section: "shell-appearance" },
    { id: "glassBorder", type: "float", min: 0, max: 1, step: 0.01, decimals: 2,
      label: Lang.tr("set.glassBorder"), desc: Lang.tr("set.glassBorder.d"),
      section: "shell-appearance" },
    { id: "glassBlur", type: "bool",
      label: Lang.tr("set.glassBlur"), desc: Lang.tr("set.glassBlur.d"),
      section: "shell-appearance" },
    // Intensidad recordada de la luz nocturna (0 = apagada). Se aplica al
    // instante al cambiarla y se propone al encender desde el panel rápido.
    { id: "nightIntensity", type: "int", min: 0, max: 100, step: 1,
      label: Lang.tr("set.nightIntensity"), subtitle: "%",
      desc: Lang.tr("set.nightIntensity.d"),
      section: "general" },
    // Idioma de la shell y del panel (services/Lang.qml en cada app). Cambiarlo
    // repinta todos los textos migrados en caliente, sin reiniciar.
    //
    // Va SIEMPRE en desplegable (`control: "dropdown"`), aunque hoy solo haya
    // dos idiomas. Es una lista que crece: con tres o más, el segmentado reparte
    // la columna en trozos cada vez más estrechos hasta cortar el texto, y el
    // desplegable los enseña todos en una lista que se desplaza. Añadir un
    // idioma es una opción más aquí y sus textos, no tocar el control.
    { id: "language", type: "enum", control: "dropdown", options: ["es", "en"],
      labels: [Lang.tr("set.language.o0"), Lang.tr("set.language.o1")],
      label: Lang.tr("set.language"), desc: Lang.tr("set.language.d"),
      section: "general" },
    // Modo juego: desactiva animaciones y notificaciones para máximo rendimiento.
    { id: "gamingMode", type: "bool",
      label: "Modo juego",
      desc: "Desactiva animaciones de niri y notificaciones para máximo rendimiento.",
      section: "general" },

    // ── Barra superior: estilo ──
    // Estilo de la barra superior: la píldora flotante de siempre o una barra
    // a todo el ancho. El alto solo se usa en la extendida; el pill se centra
    // dentro de ella y sigue midiendo lo que diga «Alto en reposo».
    { id: "shellStyle", type: "enum", options: ["island", "extended", "compact"],
      labels: [Lang.tr("set.shellStyle.o0"), Lang.tr("set.shellStyle.o1"), Lang.tr("set.shellStyle.o2")],
      label: Lang.tr("set.shellStyle"),
      desc: Lang.tr("set.shellStyle.d"),
      section: "shell-island" },
    { id: "extendedBarHeight", type: "int", min: 28, max: 80, step: 1, default: 38,
      label: Lang.tr("set.extendedBarHeight"), subtitle: "px",
      desc: Lang.tr("set.extendedBarHeight.d"),
      section: "shell-island" },
    // ── Barra superior: cuándo aparece ──
    { id: "islandAutoHide", type: "bool",
      label: Lang.tr("set.islandAutoHide"),
      desc: Lang.tr("set.islandAutoHide.d"),
      section: "shell-island" },
    // Con la auto-ocultación, la isla se sube por encima de una ventana que cubre
    // la pantalla (maximizada o a pantalla completa). Apagado, se esconde.
    { id: "islandOverCover", type: "bool",
      label: Lang.tr("set.islandOverCover"),
      desc: Lang.tr("set.islandOverCover.d"),
      section: "shell-island" },
    // Las dos burbujas laterales del pill. Cada una con su modo, porque no
    // tienen por qué ir a la par: la de estado suele querer estar siempre y la
    // de medios puede querer esconderse cuando no suena nada.
    { id: "islandStatusBubbles", type: "enum",
      options: ["auto", "always", "hover"],
      labels: [Lang.tr("set.islandStatusBubbles.o0"), Lang.tr("set.islandStatusBubbles.o1"), Lang.tr("set.islandStatusBubbles.o2")],
      label: Lang.tr("set.islandStatusBubbles"),
      desc: Lang.tr("set.islandStatusBubbles.d"),
      section: "shell-island" },
    { id: "islandMediaBubbles", type: "enum",
      options: ["auto", "always", "hover"],
      labels: [Lang.tr("set.islandMediaBubbles.o0"), Lang.tr("set.islandMediaBubbles.o1"), Lang.tr("set.islandMediaBubbles.o2")],
      label: Lang.tr("set.islandMediaBubbles"),
      desc: Lang.tr("set.islandMediaBubbles.d"),
      section: "shell-island" },
    // El indicador de espacios de niri ya no es una burbuja: es un AVISO
    // transitorio dentro del propio pill que aparece al cambiar de workspace y
    // se retira solo (como el OSD). Sin modo «Con el ratón» a propósito: es un
    // indicador de dónde estás, se mira sin querer y no se consulta a propósito.
    { id: "islandWorkspaces", type: "enum",
      options: ["always", "auto", "off"],
      labels: [Lang.tr("set.islandWorkspaces.o0"), Lang.tr("set.islandWorkspaces.o1"), Lang.tr("set.islandWorkspaces.o2")],
      label: Lang.tr("set.islandWorkspaces"),
      desc: Lang.tr("set.islandWorkspaces.d"),
      section: "shell-island" },
    { id: "islandWorkspacesDuration", type: "int", min: 400, max: 5000, step: 100, label: Lang.tr("set.islandWorkspacesDuration"), subtitle: "ms", desc: Lang.tr("set.islandWorkspacesDuration.d"), section: "shell-island" },
    // ── Barra superior: aspecto ──
    // Redondeo de la píldora.
    { id: "islandRadius", type: "int", min: 0, max: 40, step: 1, label: Lang.tr("set.islandRadius"), subtitle: "px", section: "shell-island" },
    // Colores de la barra y las superficies.
    { id: "background", type: "color", uso: "fondo", label: Lang.tr("set.background"), desc: Lang.tr("set.background.d"), section: "shell-island" },
    { id: "foreground", type: "color", uso: "texto", label: Lang.tr("set.foreground"), desc: Lang.tr("set.foreground.d"), section: "shell-island" },
    { id: "accent",    type: "color", uso: "borde", label: Lang.tr("set.accent"), desc: Lang.tr("set.accent.d"), section: "shell-island" },
    { id: "muted",     type: "color", uso: "texto", label: Lang.tr("set.muted"), desc: Lang.tr("set.muted.d"), section: "shell-island" },
    // Cómo se ve la HORA en la píldora. Vive aquí, en la sección de la barra, y
    // no en la del temporizador: la hora es la cara de la píldora, un ajuste de
    // aspecto; el temporizador es una herramienta, y tenerla allí mezclaba el
    // «cómo se ve» con el «qué hace».
    { id: "clockFormat", type: "enum",
      options: ["hh:mm", "hh:mm:ss", "HH:mm", "HH:mm:ss"],
      label: Lang.tr("set.clockFormat"), desc: Lang.tr("set.clockFormat.d"), section: "shell-island" },
    // Geometría: posición, márgenes y tamaños en reposo y desplegado (abajo, que se tocan menos).
    { id: "islandPositionX", type: "int", min: 0, max: 100, step: 1, label: Lang.tr("set.islandPositionX"), subtitle: "%", desc: Lang.tr("set.islandPositionX.d"), section: "shell-island" },
    { id: "islandTopMargin", type: "int", min: 0, max: 200, step: 1, label: Lang.tr("set.islandTopMargin"), subtitle: "px", section: "shell-island" },
    { id: "islandBottomMargin", type: "int", min: 0, max: 200, step: 1, label: Lang.tr("set.islandBottomMargin"), subtitle: "px", desc: Lang.tr("set.islandBottomMargin.d"), section: "shell-island" },
    { id: "islandCollapsedWidth", type: "int", min: 80, max: 400, step: 2, label: Lang.tr("set.islandCollapsedWidth"), subtitle: "px", section: "shell-island" },
    { id: "islandCollapsedHeight", type: "int", min: 20, max: 80, step: 1, label: Lang.tr("set.islandCollapsedHeight"), subtitle: "px", section: "shell-island" },
    { id: "islandExpandedWidth", type: "int", min: 120, max: 600, step: 5, label: Lang.tr("set.islandExpandedWidth"), subtitle: "px", section: "shell-island" },
    { id: "islandExpandedHeight", type: "int", min: 44, max: 140, step: 2, label: Lang.tr("set.islandExpandedHeight"), subtitle: "px", desc: Lang.tr("set.islandExpandedHeight.d"), section: "shell-island" },
    // ── Fondos ──
    { id: "wallpaperDir", type: "string", picker: "dir", label: Lang.tr("set.wallpaperDir"), desc: Lang.tr("set.wallpaperDir.d"), section: "shell-wallpapers" },
    { id: "islandWallpaperWidth", type: "int", min: 480, max: 1000, step: 20, label: Lang.tr("set.islandWallpaperWidth"), subtitle: "px", section: "shell-wallpapers" },
    { id: "islandWallpaperHeight", type: "int", min: 240, max: 600, step: 10, label: Lang.tr("set.islandWallpaperHeight"), subtitle: "px", section: "shell-wallpapers" },

    // ── OSD: lo que sale al cambiar volumen o brillo ──
    //
    // Estaba dentro de «Avisos», que reunía tres cosas distintas bajo la misma
    // etiqueta: los dos tiempos del OSD, los tres del banner de notificaciones,
    // y el brillo mínimo. Esta última no es un aviso en absoluto —es hasta
    // dónde baja el brillo cuando pulsas— y se colaba en una sección llamada
    // «Avisos» que no la describía. Con el OSD en su propia sección, «Avisos»
    // vuelve a significar una sola cosa, y queda además al lado, que es donde se
    // consulta: las dos cosas salen de la misma pieza de la píldora.
    //
    // El TAMAÑO de la píldora desplegada también es de aquí, no de la barra:
    // `islandExpandedWidth` y `islandExpandedHeight` estaban en «Barra superior»
    // como si fueran de la cápsula que las recoge, pero lo que despliegan es el
    // aviso. Moverlos a esta sección deja «Barra superior» solo con lo de la
    // barra y a este apartado con todo lo del aviso: tamaño, tiempos, estilo e
    // iconos.
    { id: "osdDuration", type: "int", min: 500, max: 10000, step: 100, label: Lang.tr("set.osdDuration"), subtitle: "ms", desc: Lang.tr("set.osdDuration.d"), section: "shell-osd" },
    { id: "osdMorphDuration", type: "int", min: 80, max: 1000, step: 20, label: Lang.tr("set.osdMorphDuration"), subtitle: "ms", desc: Lang.tr("set.osdMorphDuration.d"), section: "shell-osd" },
    { id: "minBrightness", type: "int", min: 0, max: 100, step: 5, label: Lang.tr("set.minBrightness"), subtitle: "%", desc: Lang.tr("set.minBrightness.d"), section: "shell-osd" },
    { id: "osdIconSet", type: "enum", options: ["md", "ph", "fa"],
      labels: [Lang.tr("set.osdIconSet.o0"), Lang.tr("set.osdIconSet.o1"), Lang.tr("set.osdIconSet.o2")], label: Lang.tr("set.osdIconSet"), desc: Lang.tr("set.osdIconSet.d"), section: "shell-osd" },
    { id: "osdIconFont", type: "enum", optionsFrom: "fuentes", label: Lang.tr("set.osdIconFont"), desc: Lang.tr("set.osdIconFont.d"), section: "shell-osd" },

    // ── Hoja de Sonido de la píldora ──
    //
    // El alto de la hoja que abre el slider de volumen y con qué tarjetas se
    // presenta al entrar. La hoja va en un Flickable, así que un alto corto no
    // pierde contenido: solo obliga a desplazar el mezclador o las tarjetas de
    // dispositivos. Los tres acordeones se recuerdan como ajuste (son los
    // mismos que la propia shell guarda en su settings.json).
    { id: "soundHeight", type: "int", min: 400, max: 800, step: 10, default: 560,
      label: Lang.tr("set.soundHeight"), subtitle: "px", desc: Lang.tr("set.soundHeight.d"), section: "shell-sound" },
    { id: "soundAppsExpanded", type: "bool", default: true,
      label: Lang.tr("set.soundAppsExpanded"), desc: Lang.tr("set.soundAppsExpanded.d"), section: "shell-sound" },
    { id: "soundOutputExpanded", type: "bool", default: false,
      label: Lang.tr("set.soundOutputExpanded"), desc: Lang.tr("set.soundOutputExpanded.d"), section: "shell-sound" },
    { id: "soundInputExpanded", type: "bool", default: false,
      label: Lang.tr("set.soundInputExpanded"), desc: Lang.tr("set.soundInputExpanded.d"), section: "shell-sound" },

    // ── El banner de notificaciones ──
    { id: "notifMuted", type: "bool", invert: true, label: Lang.tr("set.notifMuted"), desc: Lang.tr("set.notifMuted.d"), section: "shell-alerts" },
    { id: "notifyDuration", type: "int", min: 1000, max: 20000, step: 250, label: Lang.tr("set.notifyDuration"), subtitle: "ms", desc: Lang.tr("set.notifyDuration.d"), section: "shell-alerts" },
    { id: "islandNotifRadius", type: "int", min: 8, max: 48, step: 1, label: Lang.tr("set.islandNotifRadius"), subtitle: "px", section: "shell-alerts" },
    { id: "islandNotificationWidth", type: "int", min: 240, max: 520, step: 10, label: Lang.tr("set.islandNotificationWidth"), subtitle: "px", section: "shell-alerts" },
    { id: "islandNotificationHeight", type: "int", min: 48, max: 120, step: 4, label: Lang.tr("set.islandNotificationHeight"), subtitle: "px", section: "shell-alerts" },

    // ── Lanzador ──
    { id: "islandLauncherWidth", type: "int", min: 400, max: 1200, step: 20, label: Lang.tr("set.islandLauncherWidth"), subtitle: "px", section: "shell-launcher" },
    { id: "islandLauncherHeight", type: "int", min: 300, max: 1000, step: 20, label: Lang.tr("set.islandLauncherHeight"), subtitle: "px", section: "shell-launcher" },
    { id: "terminalCmd", type: "enum", optionsFrom: "terminales", label: Lang.tr("set.terminalCmd"), desc: Lang.tr("set.terminalCmd.d"), section: "shell-launcher" },

    // ── Paneles pequeños: portapapeles, emojis y calculadora ──
    //
    // Los tres tienen lo mismo dentro —ancho y alto— y eran tres secciones de
    // dos ajustes cada una en la barra lateral, que es la lista más larga del
    // panel para lo que de verdad se toca en ella (casi nunca, y cuando se toca
    // es un número). Agrupados, se leen como lo que son: tres paneles que se
    // abren desde la píldora y solo se les ajusta el tamaño. El resto del
    // comportamiento de cada uno no se configura: sale de su propio servicio.
    { id: "islandClipboardWidth", type: "int", min: 400, max: 900, step: 20, label: Lang.tr("set.islandClipboardWidth"), subtitle: "px", section: "shell-panels" },
    { id: "islandClipboardHeight", type: "int", min: 280, max: 700, step: 20, label: Lang.tr("set.islandClipboardHeight"), subtitle: "px", section: "shell-panels" },

    { id: "islandEmojiWidth", type: "int", min: 400, max: 900, step: 20, label: Lang.tr("set.islandEmojiWidth"), subtitle: "px", section: "shell-panels" },
    { id: "islandEmojiHeight", type: "int", min: 280, max: 700, step: 20, label: Lang.tr("set.islandEmojiHeight"), subtitle: "px", section: "shell-panels" },

    { id: "islandCalcWidth", type: "int", min: 260, max: 520, step: 10, label: Lang.tr("set.islandCalcWidth"), subtitle: "px", section: "shell-panels" },
    { id: "islandCalcHeight", type: "int", min: 280, max: 560, step: 10, label: Lang.tr("set.islandCalcHeight"), subtitle: "px", section: "shell-panels" },

    // ── El menú de energía de la píldora ──
    //
    // Estos cuatro sí van juntos de verdad: son las cuatro líneas del mismo
    // menú, y se cambian por el mismo motivo. Lo que estaba mal era el quinto,
    // el adaptador de Bluetooth, que se coló aquí porque la sección se llamó
    // «Energía» y no porque el interruptor tenga nada que ver con apagar el
    // equipo. Con «Apagar», «Reiniciar», «Suspender» y «Bloquear» en su propia
    // sección, el Bluetooth se queda solo donde pertenece.
    { id: "powerOffCmd", type: "string", label: Lang.tr("set.powerOffCmd"), desc: Lang.tr("set.powerOffCmd.d"), section: "shell-power" },
    { id: "rebootCmd", type: "string", label: Lang.tr("set.rebootCmd"), section: "shell-power" },
    { id: "suspendCmd", type: "string", label: Lang.tr("set.suspendCmd"), section: "shell-power" },
    { id: "lockCmd", type: "string", label: Lang.tr("set.lockCmd"), desc: Lang.tr("set.lockCmd.d"), section: "shell-power" },
    { id: "islandPowerWidth", type: "int", min: 240, max: 480, step: 10, label: Lang.tr("set.islandPowerWidth"), subtitle: "px", section: "shell-power" },
    { id: "islandPowerHeight", type: "int", min: 64, max: 180, step: 4, label: Lang.tr("set.islandPowerHeight"), subtitle: "px", section: "shell-power" },
    // Aviso de batería baja: notifica una vez al bajar del umbral sin cargador.
    { id: "lowBatteryAlert", type: "bool", label: "Aviso de batería baja",
      desc: "Notifica una vez al bajar del umbral sin cargador.", section: "shell-power" },
    { id: "lowBatteryLevel", type: "int", min: 5, max: 50, step: 5, label: "Umbral de batería baja", subtitle: "%", section: "shell-power" },

    // ── Grabador ──
    { id: "recordLastMode", type: "enum", options: ["screen", "region", "window"],
      labels: [Lang.tr("set.recordLastMode.o0"), Lang.tr("set.recordLastMode.o1"), Lang.tr("set.recordLastMode.o2")], label: Lang.tr("set.recordLastMode"), desc: Lang.tr("set.recordLastMode.d"), section: "shell-record" },
    { id: "recordFps", type: "enum", options: ["24", "30", "60"], label: Lang.tr("set.recordFps"), desc: Lang.tr("set.recordFps.d"), section: "shell-record" },
    { id: "recordAudio", type: "bool", label: Lang.tr("set.recordAudio"), section: "shell-record" },
    { id: "recordMic", type: "bool", label: Lang.tr("set.recordMic"), desc: Lang.tr("set.recordMic.d"), section: "shell-record" },
    { id: "recordAudioBackend", type: "enum", options: ["pulse", "pipewire"], label: Lang.tr("set.recordAudioBackend"), desc: Lang.tr("set.recordAudioBackend.d"), section: "shell-record" },
    { id: "recordDir", type: "string", picker: "dir", label: Lang.tr("set.recordDir"), desc: Lang.tr("set.recordDir.d"), section: "shell-record" },
    { id: "islandRecordWidth", type: "int", min: 340, max: 520, step: 10, label: Lang.tr("set.islandRecordWidth"), subtitle: "px", section: "shell-record" },
    { id: "islandRecordHeight", type: "int", min: 224, max: 280, step: 4, label: Lang.tr("set.islandRecordHeight"), subtitle: "px", section: "shell-record" },

    // ── Capturas (menú Mod+Shift+S) ──
    //
    // Los dos ajustes del MENÚ de capturas de la shell: dónde cae el PNG y si se
    // copia al portapapeles. No confundir con el `screenshotPath` de la sección
    // «Capturas» de NiriConfig: ese apunta al `screenshot-path` de startup.kdl,
    // que solo decide dónde guarda niri sus capturas NATIVAS (las de las
    // acciones screenshot-* sin --path); el menú de la shell captura con sus
    // propios scripts (screenshot-region/screen/window-id.sh) y no pasa por
    // niri, así que su carpeta es otro ajuste con otra llave.
    { id: "screenshotDir", type: "string", picker: "dir", label: Lang.tr("set.screenshotDir"), desc: Lang.tr("set.screenshotDir.d"), section: "shell-shots" },
    { id: "screenshotClip", type: "bool", label: Lang.tr("set.screenshotClip"), desc: Lang.tr("set.screenshotClip.d"), section: "shell-shots" },

    // ── Temporizador ──
    { id: "timerLastMode", type: "enum", options: ["countdown", "stopwatch"],
      labels: [Lang.tr("set.timerLastMode.o0"), Lang.tr("set.timerLastMode.o1")], label: Lang.tr("set.timerLastMode"), desc: Lang.tr("set.timerLastMode.d"), section: "shell-time" },
    { id: "timerSound", type: "bool", label: Lang.tr("set.timerSound"), section: "shell-time" },
    { id: "timerTargetSec", type: "int", min: 0, max: 7200, step: 30, label: Lang.tr("set.timerTargetSec"), subtitle: "s", desc: Lang.tr("set.timerTargetSec.d"), section: "shell-time" },
    { id: "islandTimerWidth", type: "int", min: 260, max: 520, step: 10, label: Lang.tr("set.islandTimerWidth"), subtitle: "px", section: "shell-time" },
    { id: "islandTimerHeight", type: "int", min: 120, max: 280, step: 4, label: Lang.tr("set.islandTimerHeight"), subtitle: "px", section: "shell-time" },

    // ── Conectividad ──
    // Cada tipo tiene su sección y sus perfiles guardados junto a sus controles.
    { id: "hojaWifi", type: "action", action: "buscar-redes",
      button: Lang.tr("set.hojaWifi.b"),
      label: Lang.tr("set.hojaWifi"),
      desc: Lang.tr("set.hojaWifi.d"),
      section: "shell-wifi" },
    { id: "btPower", type: "bool", label: Lang.tr("set.btPower"), desc: Lang.tr("set.btPower.d"), section: "shell-bluetooth" },
    { id: "hojaBt", type: "action", action: "buscar-dispositivos",
      button: Lang.tr("set.hojaBt.b"),
      label: Lang.tr("set.hojaBt"),
      desc: Lang.tr("set.hojaBt.d"),
      section: "shell-bluetooth" },

    // ── Cableada ──
    //
    // Igual que wifi/bt: aquí solo hay filas FIJAS, y casi todas INFORMATIVAS.
    // El estado de estas se reescribe al vuelo desde `Devices` (`_estadoVivo`),
    // así que son el estado de sus secciones y no ajustes que se puedan tocar.
    //
    // También aportan algo que Wi‑Fi sí tiene y estas secciones necesitan: con
    // filas fijas, la sección aparece en la BÚSQUEDA —`visibleDefs` decide por
    // los ajustes, y sin uno solo no habría nada que comparar con la consulta—.
    { id: "wiredStatus", type: "action", action: "wired:estado", button: "",
      label: Lang.tr("set.wiredStatus"),
      desc: Lang.tr("set.wiredStatus.d"),
      section: "shell-wired" }
  ]

  // Secciones de la shell, en el orden en que se definen sus ajustes arriba.
  // Cada una aporta aquí su título, su icono y su descripción.
  //
  // DÓNDE se pinta cada sección en la barra lateral NO se decide en esta tabla:
  // lo dice `ConfigPanel.grupos`, que es la única lista —por id, en el orden de
  // la pantalla— de qué apartado lleva qué sección. Una sección que no figure en
  // esa lista NO SE VE, aunque esté en este catálogo; es deliberado. El mundo del
  // que sale el ajuste tampoco se deduce de `nav`: lo resuelve `ConfigPanel` al
  // juntar los dos catálogos.
  //
  // Tamaños de paneles, modo de inicio y carpetas se incluyen junto a la función
  // que modifican. No se exponen nightMode ni dndMode: en Settings.qml solo hay
  // defaults antiguos; no existe valor reactivo, persistencia ni comportamiento
  // conectado a ellos, así que ponerles un control sería ofrecer un interruptor
  // que no hace nada.
  property var nav: [
    { id: "shell-home", title: Lang.tr("sec.home.t"), icon: "squares-four",
      desc: Lang.tr("sec.home.d") },
    { id: "general", title: Lang.tr("sec.general.t"), icon: "sliders-horizontal",
      desc: Lang.tr("sec.general.d") },
    { id: "shell-themes", title: Lang.tr("sec.themes.t"), icon: "sparkle",
      desc: Lang.tr("sec.themes.d") },
    { id: "shell-island", title: Lang.tr("sec.island.t"), icon: "pill",
      desc: Lang.tr("sec.island.d") },
    { id: "shell-appearance", title: Lang.tr("sec.appearance.t"), icon: "palette",
      desc: Lang.tr("sec.appearance.d") },
    { id: "shell-wallpapers", title: Lang.tr("sec.wallpapers.t"), icon: "image",
      desc: Lang.tr("sec.wallpapers.d") },

    { id: "shell-osd", title: Lang.tr("sec.osd.t"), icon: "gauge",
      desc: Lang.tr("sec.osd.d") },
    { id: "shell-alerts", title: Lang.tr("sec.alerts.t"), icon: "bell",
      desc: Lang.tr("sec.alerts.d") },
    { id: "shell-sound", title: Lang.tr("sec.sound.t"), icon: "speaker-high",
      desc: Lang.tr("sec.sound.d") },

    { id: "shell-time", title: Lang.tr("sec.time.t"), icon: "timer",
      desc: Lang.tr("sec.time.d") },

    { id: "shell-launcher", title: Lang.tr("sec.launcher.t"), icon: "squares-four",
      desc: Lang.tr("sec.launcher.d") },
    { id: "shell-panels", title: Lang.tr("sec.panels.t"), icon: "arrows-out",
      desc: Lang.tr("sec.panels.d") },
    { id: "shell-record", title: Lang.tr("sec.record.t"), icon: "record",
      desc: Lang.tr("sec.record.d") },
    { id: "shell-shots", title: Lang.tr("sec.shots.t"), icon: "camera",
      desc: Lang.tr("sec.shots.d") },

    { id: "shell-power", title: Lang.tr("sec.power.t"), icon: "power",
      desc: Lang.tr("sec.power.d") },
    { id: "shell-wifi", title: Lang.tr("sec.wifi.t"), icon: "wifi",
      desc: Lang.tr("sec.wifi.d") },
    { id: "shell-bluetooth", title: Lang.tr("sec.bluetooth.t"), icon: "bluetooth",
      desc: Lang.tr("sec.bluetooth.d") },
    { id: "shell-wired", title: Lang.tr("sec.wired.t"), icon: "plugs-connected",
      desc: Lang.tr("sec.wired.d") },

    // Los atajos de niri.
    //
    // ── Por qué vive AQUÍ y no en el catálogo de niri ──────────────────────
    // No es un ajuste de la shell: los binds están en keybinds.kdl, un archivo
    // de niri. Pero el catálogo de niri (`NiriConfig`) es un motor de `clave
    // valor` y un bind no es eso —tiene cuerpo entre llaves, acciones y flags—,
    // así que meterlo allí habría obligado a que el motor aprendiera una forma
    // que no es la suya. En cambio, este catálogo solo aporta el título, el
    // icono y la descripción: la sección se marca con `world: "binds"` y su
    // contenido entero lo pinta `BindsEditor` por su cuenta, sin pasar por el
    // motor genérico ni por las filas de ajuste.
    //
    // `world` no lo define ninguna otra sección de aquí: se lee en
    // `ConfigPanel._seccionDe`, que sin él dice "shell".
    { id: "shell-binds", title: Lang.tr("sec.binds.t"), icon: "keyboard", world: "binds",
      desc: Lang.tr("sec.binds.d") }
  ]

  // ---------------------------------------------------------------------------
  // API
  // ---------------------------------------------------------------------------

  // Índice id → definición, para no recorrer la tabla entera en cada consulta.
  //
  // `defById` es de las funciones más llamadas del panel: la usa cada fila (para
  // su tipo, su control, su selector de carpeta…) y la usan por dentro los bucles
  // de ConfigPanel (`clustersOf`, `looseOf`, `visibleDefs`, `modifiedIn`…), que
  // la llaman una vez por miembro. Como recorrido lineal eran 49 comparaciones
  // por llamada y miles por cambio de sección; con el índice es una lectura.
  //
  // La tabla es fija —no hay ajustes que aparezcan o desaparezcan—, así que el
  // índice se construye una vez y solo se rehace cuando cambia `defs`, que es al
  // cambiar el idioma (las etiquetas son lo único que se recalcula). Se guarda
  // la PRIMERA definición de cada id, que es exactamente lo que devolvía el
  // recorrido lineal si alguna vez hubiera un id repetido.
  readonly property var _defsById: {
    var m = {}
    for (var i = 0; i < root.defs.length; i++) {
      var d = root.defs[i]
      if (m[d.id] === undefined) m[d.id] = d
    }
    return m
  }

  function defById(id: string): var {
    var d = root._defsById[id]
    return d === undefined ? null : d
  }

  function sectionById(id: string): var {
    for (var i = 0; i < root.nav.length; i++)
      if (root.nav[i].id === id) return root.nav[i]
    return null
  }

  // Inicio no es dueña de ningún ajuste: muestra una selección de los que más
  // se tocan, que siguen viviendo en su página. Los valores son los mismos, así
  // que cambiar uno aquí se refleja en su página y al revés.
  readonly property var homeIds: [
    "shellStyle", "islandAutoHide", "islandStatusBubbles", "islandMediaBubbles",
    "osdDuration", "notifyDuration"
  ]

  function defsOf(sectionId: string): var {
    if (sectionId === "shell-home") return root.homeIds.slice()
    var out = []
    for (var i = 0; i < root.defs.length; i++)
      if (root.defs[i].section === sectionId) out.push(root.defs[i].id)
    return out
  }

  function valueOf(id: string): var {
    if (root.values[id] !== undefined) return root.values[id]
    var d = root.defById(id)
    if (!d) return null
    return _default(d)
  }

  // Valor por defecto de una definición cuando la clave todavía no está en el
  // archivo. Manda el `default` declarado en la propia definición (el mismo
  // campo que usan las de niri); el relleno por tipo de abajo es para las que
  // no traen uno —el bool en false y el número en su `min`— y solo vale como
  // aproximación mientras la clave no se haya escrito. Para niri no hay
  // equivalente (su valor "por defecto" es el que hay escrito en el .kdl, que
  // no es un default sino el estado actual), y por eso el panel usa
  // para restaurar una foto del valor al abrir. Ver `Panel.baseline`.
  function _default(d: var): var {
    if (d.default !== undefined) return d.default
    if (d.type === "bool") return false
    if (d.type === "int" || d.type === "float") return d.min !== undefined ? d.min : 0
    if (d.type === "enum") return d.options && d.options.length > 0 ? d.options[0] : ""
    if (d.type === "color") return "#ffffff"
    return ""
  }

  function isFound(id: string): bool { return root.values[id] !== undefined }

  function setValue(id: string, value: var): void {
    var d = root.defById(id)
    if (!d) return
    // La shell convierte el tipo por su cuenta; se le pasa SIEMPRE texto.
    var v = String(value)
    if (v === "" && (d.type === "int" || d.type === "float")) return

    // El tema no es una clave suelta: `theme` solo es el nombre, y aplicarlo
    // toca siete campos (paleta + cristal). Se manda al verbo `theme`, que los
    // escribe de una vez con `Settings.setMany`; con `settings setValue` la
    // paleta se quedaría como estaba y solo cambiaría la etiqueta.
    if (id === "theme") {
      if (v === "") return
      root._refleja(id, v)
      Quickshell.execDetached(["qs", "-c", "shell", "ipc", "call",
                               "shell", "theme", v])
      return
    }

    root._refleja(id, _typed(d, v))
    Quickshell.execDetached(["qs", "-c", "shell", "ipc", "call",
                             "settings", "setValue", id, v])
  }

  // Reflejo optimista (la fila se repinta al instante), marca de escritura
  // propia y relectura de confirmación. Lo comparten el camino normal
  // (`settings setValue`) y el del tema (`theme`), que escriben por vías
  // distintas pero confirman igual: leyendo el archivo que dejó la shell.
  function _refleja(id: string, value: var): void {
    root.values = Object.assign({}, root.values, { [id]: value })
    var pend = Object.assign({}, root._ownPending)
    pend[id] = Date.now()
    root._ownPending = pend
    // La shell escribe con tmp+mv; a los ~200 ms el archivo ya es el nuevo.
    confirmTimer.restart()
  }

  // Re-lectura de confirmación: tras un cambio, el archivo es la verdad. Si la
  // shell tarda más de lo previsto en escribir, la foto provisional se queda
  // hasta la siguiente.
  Timer {
    id: confirmTimer
    interval: 200
    onTriggered: root.loadFromFile()
  }

  function _typed(d: var, v: string): var {
    if (d.type === "bool") return v === "true"
    if (d.type === "int") { var n = parseInt(v); return isNaN(n) ? v : n }
    if (d.type === "float") { var f = parseFloat(v); return isNaN(f) ? v : f }
    return v
  }

  function loadFromFile(): void {
    root._seq++
    reader.running = true
  }

  Process {
    id: reader
    command: ["cat", root.settingsFile]
    stdout: StdioCollector {
      onStreamFinished: root._apply(this.text)
    }
  }

  function _apply(raw: string): void {
    var t = (raw || "").trim()
    if (t === "") return
    var obj
    try { obj = JSON.parse(t) } catch (e) { return }
    // Qué cambió respecto a lo que se tenía: solo esas claves pueden ser
    // externas (lo propio ya está en `values` por el reflejo optimista).
    var changed = []
    for (var k in obj) {
      if (String(root.values[k]) !== String(obj[k])) changed.push(k)
    }
    root.values = obj
    root.loaded = true
    root.valuesReloaded()
    // Parto: lo escrito por este panel hace poco se confirma; el resto vino
    // de fuera (IPC, terminal, mano) y re-toma la foto para no marcarlo como
    // cambio propio. La escritura de la shell es atómica (tmp+mv), así que lo
    // leído está completo.
    if (changed.length > 0) {
      var now = Date.now()
      var pend = Object.assign({}, root._ownPending)
      var ext = []
      for (var i = 0; i < changed.length; i++) {
        var c = changed[i]
        if (pend[c] !== undefined && now - pend[c] < 2000) delete pend[c]
        else ext.push(c)
      }
      root._ownPending = pend
      if (ext.length > 0) root.externalChange(ext)
    }
  }

  // Vigilancia del archivo: sin esto, un cambio hecho fuera del panel (IPC,
  // terminal, edición a mano) no llegaba nunca —el panel solo releía al
  // arrancar y tras sus propias escrituras—. El idioma es el caso que lo
  // delata: cambiarlo por IPC no movía ni un texto del panel.
  FileView {
    path: root.settingsFile
    watchChanges: true
    onFileChanged: root.loadFromFile()
  }

  Component.onCompleted: root.loadFromFile()
}
