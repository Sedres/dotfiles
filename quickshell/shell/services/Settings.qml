pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import "../util/Base64.js" as B64

// Modelo de configuración de la shell (pill con la hora).
//   - Guarda los valores en config/settings.json (JSON editable a mano).
//   - Expone propiedades reactivas que el pill y el panel consumen.
//   - Cualquier cambio se persiste automáticamente con Settings.set().
Singleton {
  id: settings

  // ---------------------------------------------------------------------------
  // Rutas
  // ---------------------------------------------------------------------------
  readonly property string settingsFile: Quickshell.shellPath("config/settings.json")

  // ---------------------------------------------------------------------------
  // Valores por defecto
  // ---------------------------------------------------------------------------
  readonly property string defaultClockFormat: "hh:mm"
  readonly property color defaultBackground: "#000000"
  readonly property color defaultForeground: "#e8edf4"
  readonly property color defaultAccent: "#6fc2ff"
  readonly property color defaultMuted: "#8b95a5"
  // Apagado por defecto: mientras no lo enciendas, los colores son los tuyos y
  // los del fondo solo se piden cuando le das al botón.
  readonly property bool defaultColorsFromWallpaper: false
  // Que las ventanas de niri (borde y anillo de foco) usen el acento de la
  // shell, que es el que sale de la imagen cuando «Seguir al fondo» está puesto.
  // Apagado por defecto: niri tiene sus colores propios en su layout.kdl y no
  // se tocan si no lo pides. Al apagarlo, niri se queda como esté (igual que
  // «Seguir al fondo» apagado no repinta nada).
  readonly property bool defaultNiriColorsFromWallpaper: false
  // Cómo se lee la imagen para sacar el acento. Los dos que se ofrecen no son
  // violentlyos: `tonal-spot` conserva el matiz de la foto y `vibrant` lo
  // intensifica sin moviéndolo. Los otros siete de matugen se descartaron
  // medidos: `content` y `fidelity` dan un acento gris sin color, `expressive`
  // cambia el matiz a propósito (amarillo sobre la foto azul de la luna), y
  // `neutral`, `monochrome`, `rainbow` y `fruit-salad` tiran el color de la
  // imagen. La tabla entera, con croma y contraste, está en `WallpaperColors`.
  readonly property string defaultColorSchemeType: "tonal-spot"
  // Cuál de los colores de la imagen se toma. `value` es lo que más se ve, y
  // acierta el sujeto casi siempre: en la foto del cerezo sale el rosa de los
  // pétalos, no el oro del cielo. Los otros se eligen a propósito —lo más claro
  // suele ser el cielo, lo más oscuro una sombra— y OJO: esto cambia el MATIZ
  // del acento, no solo su intensidad.
  readonly property string defaultColorSchemePrefer: "dominant"

  // ── Tema y cristal ────────────────────────────────────────────────────────
  // `theme` es el nombre del tema activo (ver services/Themes.qml). Es lo que
  // permite volver a aplicarlo al arrancar y saber cuál está puesto sin
  // comparar colores. Los temas están en services/Themes.qml.
  readonly property string defaultTheme: "default"
  // `glass` enciende la capa de cristal líquido (fondo translúcido + brillo +
  // borde claro). Los demás valores son los mandos del cristal:
  //   opacity    cuánto tapa el fondo (0 = invisible, 1 = opaco)
  //   border     alfa del filo claro
  //   highlight  alfa del brillo superior
  //   tint       alfa del tinte del acento que se mezcla en el cristal
  //   blur       pide blur real al compositor (ext-background-effect-v1)
  readonly property bool defaultGlass: false
  readonly property real defaultGlassOpacity: 0.68
  readonly property real defaultGlassBorder: 0.18
  readonly property real defaultGlassHighlight: 0.10
  readonly property real defaultGlassTint: 0.08
  readonly property bool defaultGlassBlur: true

  // OJO: aquí NO viven los colores ni las fuentes de la shell. Los `default*` de
  // arriba son solo los valores de partida de lo que el usuario puede tocar, y
  // su copia ya guardada manda sobre ellos. Lo que NO es configurable (el rojo de
  // peligro, el de grabación, las dos fuentes de iconos, la silueta) está en el
  // singleton `Theme`, para que "buscar el rojo" y "buscar lo configurable" no
  // den la misma página con dos respuestas distintas.

  // Island
  readonly property int defaultIslandPositionX: 50
  readonly property int defaultIslandTopMargin: 10
  // Estilo de la barra superior:
  //   "island"   la píldora flotante de siempre.
  //   "extended" una barra a todo el ancho con la píldora (ya sin fondo) en el
  //              centro, los espacios a la izquierda y las burbujas al extremo
  //              derecho. Las superficies que hacen morph siguen abriéndose
  //              como siempre: al abrirse, la barra se retira y vuelve la
  //              píldora normal con su cápsula.
  readonly property string defaultShellStyle: "island"
  // Alto de la barra extendida. Es independiente del alto del pill en reposo:
  // el pill se centra dentro de la barra.
  readonly property int defaultExtendedBarHeight: 38
  readonly property int defaultIslandCollapsedWidth: 150
  readonly property int defaultIslandCollapsedHeight: 36
  readonly property int defaultIslandBottomMargin: 2
  readonly property int defaultIslandRadius: 18
  // Burbujas laterales del island (la de estado a la derecha, la de medios a
  // la izquierda), cada una con su modo:
  //   "auto"   la de estado se enseña si hay red o batería; la de medios, solo
  //            si hay un reproductor (el comportamiento de siempre).
  //   "always" siempre visible, aunque no tenga nada que enseñar.
  //   "hover"  solo al pasar el ratón por el pill o por la propia burbuja.
  readonly property string defaultIslandStatusBubbles: "auto"
  readonly property string defaultIslandMediaBubbles: "auto"
  // Indicador de espacios de trabajo de niri. Ya no es una burbuja: es un
  // aviso TRANSITORIO dentro del pill que aparece al cambiar de workspace y se
  // retira solo (el flag de arriba se acaba con `islandWorkspacesDuration`).
  // Sin modo "hover": un indicador de dónde estás se mira sin querer, no se
  // consulta a propósito.
  //   "always" avisa en cada cambio (de serie).
  //   "auto"   solo con más de uno: con uno solo no hay nada que enseñar.
  //   "off"    nunca.
  readonly property string defaultIslandWorkspaces: "always"
  // Cuánto se queda el aviso de espacios en pantalla, como el reloj del OSD:
  // tiempo de lectura, no de protagonismo.
  readonly property int defaultIslandWorkspacesDuration: 1600
  // Auto-ocultar la píldora: se esconde hacia arriba y vuelve al acercar el
  // ratón a su franja. Mientras está escondida deja de reservar su banda, así
  // que las ventanas suben y usan todo el alto. Apagado, está siempre.
  readonly property bool defaultIslandAutoHide: false
  readonly property bool defaultIslandOverCover: true

  // OSD (estado expandido)
  //
  // El alto por debajo tiene un suelo, y el suelo es el barra: 28 de manija más
  // 8 de aire por lado. Por encima es un gusto y manda el ajuste. El 54 de
  // serie está por encima del suelo, así que la píldora no crece por tener un
  // deslizador dentro: es su tamaño de siempre.
  readonly property int defaultIslandExpandedWidth: 250
  readonly property int defaultIslandExpandedHeight: 54
  readonly property int defaultOsdDuration: 2400
  readonly property int defaultOsdMorphDuration: 340
  // Literal a propósito, aunque `Theme.fontSymbols` valga lo mismo: este es el
  // valor de partida de un ajuste, y un default que depende de otro singleton no
  // se puede leer de un vistazo ni grep-ear.
  readonly property string defaultOsdIconFont: "Symbols Nerd Font"
  // Estilo de glifos del icono del OSD: "md" (Material Design, los mismos
  // iconos que el panel de ajustes: sol brightness_1..7 y altavoz por nivel),
  // "ph" (Phosphor, los del OSD de Ambxst) o "fa" (Font Awesome).
  readonly property string defaultOsdIconSet: "md"

  // Notificaciones (banner en el island)
  readonly property int defaultNotifyDuration: 5000
  readonly property int defaultIslandNotificationWidth: 320
  readonly property int defaultIslandNotificationHeight: 64
  // Radio de las esquinas del banner: más generoso que el pill para que la
  // notificación no se vea "cuadrada" (28 = redondeado, 32 = píldora completa).
  readonly property int defaultIslandNotifRadius: 28

  // Menú de energía (Apagar/Reiniciar/Suspender/Bloquear en el island)
  readonly property int defaultIslandPowerWidth: 300
  readonly property int defaultIslandPowerHeight: 84
  // Selector de fondos: panel grande con previsualizaciones 16:9
  readonly property int defaultIslandWallpaperWidth: 700
  readonly property int defaultIslandWallpaperHeight: 350

  // Temporizador / cronómetro (Mod+Shift+T): TODO su panel —config y control—
  // vive en el pill central, y la cuenta en curso es una cara más del pill. Es el
  // mismo caso que el grabador —algo que se configura y se controla en el mismo
  // sitio, con la misma medida en sus dos paneles para que pasar de uno a otro no
  // mueva el pill—, pero con su propia clave y su propia medida: el grabador
  // creció a 380×230 cuando hubo que ponerles nombre a los dos sonidos, y estos
  // paneles no tienen por qué crecer con él.
  readonly property int defaultIslandTimerWidth: 320
  readonly property int defaultIslandTimerHeight: 172
  // Última configuración usada: es lo que arranca el camino rápido Mod+Ctrl+T
  // sin abrir nada (el "usar de nuevo los 5 minutos de siempre").
  readonly property int defaultTimerLastSec: 300
  readonly property string defaultTimerLastMode: "countdown"
  // Si la duración sigue sin tocarse, la cuenta atrás enseña y arranca el 1 h 45
  // de serie (Chrono.defaultSec) en vez de los 5 min de fábrica, que es un
  // número que nadie pidió. Se apaga en cuanto se escribe una duración (cualquier
  // vía: preset, ±, cajas o IPC) y solo entonces `timerLastSec` es de verdad la
  // última cuenta. Vive como marca y no como valor para que el 5 min que hubiera
  // en el archivo no se pierda: elegirlo con un preset lo devuelve.
  readonly property bool defaultTimerSecUntouched: true
  readonly property string defaultPowerOffCmd: "systemctl poweroff"
  readonly property string defaultRebootCmd: "systemctl reboot"
  readonly property string defaultSuspendCmd: "systemctl suspend"
  // Bloquear: por defecto usa la pantalla de bloqueo de la SHELL (Lock.qml, el
  // pill que se transforma). Si se pone aquí un comando ("swaylock", "hyprlock",
  // "loginctl lock-session"…) se deja de usar la interna y se ejecuta ese.
  readonly property string defaultLockCmd: ""
  // Idioma de la shell ("es" | "en"). Lo lee services/Lang.qml; el panel lo
  // cambia como cualquier ajuste (IPC `settings setValue`) y todo cambia en
  // caliente. Solo valen los del diccionario (util/I18nDict.js).
  readonly property string defaultLanguage: "es"

  // Silencio de notificaciones: las notificaciones llegan pero solo quedan en
  // el historial (sin banner/morph del pill). Estado persistido en settings.
  readonly property bool defaultNotifMuted: false
  // Aviso de batería baja (hoja de Rendimiento) y su umbral en %.
  readonly property bool defaultLowBatteryAlert: true
  readonly property int defaultLowBatteryLevel: 15

  // Intensidad de la luz nocturna (0..100) que se recuerda entre sesiones.
  // Es la que propone el interruptor al encender y la que deja el deslizador;
  // el encendido/apagado en sí es de la sesión (lo dice el daemon vivo).
  readonly property int defaultNightIntensity: 63
  // Sonido de fin del temporizador. Apagado = la cuenta del pill sigue avisando
  // en rojo y latiendo, pero en silencio. NO es un "silenciar el sistema": si el sink
  // está muteado, `pw-play` no suena igual, porque reproduce por el sink por
  // defecto (mismo camino que el resto del audio de la shell).
  readonly property bool defaultTimerSound: true

  // Objetivo del cronómetro, en segundos. 0 = sin objetivo: cuenta arriba
  // libre, como siempre. Con objetivo (horas normalmente) cuenta hacia él y
  // al llegar suena el aviso de fin, igual que la cuenta atrás. Es un
  // ajuste aparte de `timerLastSec` porque son dos cosas que se recuerdan
  // por separado: el café de la tarde y la sesión de trabajo no tienen por
  // qué medir lo mismo, y los dos modos se alternan sin borrarse el uno al
  // otro, así que guardar en uno el valor del otro lo machacaría.
  readonly property int defaultTimerTargetSec: 0

  // Grabador de pantalla (Mod+Shift+R): los dos paneles del grabador —la
  // configuración y el de control— nacen del pill central (services/Record), con
  // estas mismas medidas, y la cuenta es una cara del propio pill. Aquí está solo
  // el tamaño, igual que para el temporizador: el resto lo decide el servicio.
  //
  // 380×230 y no los 320×172 de antes: el grabador es el único panel de la shell
  // que tiene que nombrar sus ajustes (los tres modos con su nombre dentro, los
  // dos sonidos en su pastilla) y a 320 de ancho esos nombres no caben sin
  // apretar lo que de verdad se pulsa. El alto es el que hace que el cuerpo se
  // reparta entre el círculo y las fichas sin dejar un agujero al final.
  readonly property int defaultIslandRecordWidth: 380
  readonly property int defaultIslandRecordHeight: 230
  // QUÉ se graba: "screen" (pantalla completa, la de serie) · "region" (el
  // overlay de arrastre) · "window" (el picker de ventanas). Se recuerda entre
  // sesiones como `timerLastMode`: lo que se grabó la última vez es lo que
  // espera al pulsar el botón la siguiente.
  readonly property string defaultRecordLastMode: "screen"
  // Fotogramas por segundo del vídeo. 60 de serie porque el panel va a 144 Hz y
  // un vídeo a 30 se ve a trompicones al mover el ratón; por encima de 60 el
  // archivo crece sin que se note. services/Record se encarga de acotarlo.
  readonly property int defaultRecordFps: 60
  // Audio del sistema. Apagado = solo vídeo, que es lo que quiere quien graba
  // una ventana de código y no su música.
  readonly property bool defaultRecordAudio: true
  // Micrófono. Apagado de serie, y por dos razones que van juntas: con la voz
  // puesta, un grabador se graba a alguien sin querer —por eso el interruptor
  // está a la vista y no escondido en un atajo— y para el uso normal, que es
  // enseñar la pantalla, no aporta nada.
  //
  // Es un ajuste APARTE del audio del sistema y no uno combinado porque son dos
  // capturas distintas: wf-recorder solo sabe abrir UN origen de audio
  // (`-a[=fuente]`), así que el micrófono va en un ffmpeg aparte y se pega al
  // final (ver services/Record, sección del micrófono). Y ojo con ese origen
  // único: sin nombrarlo, wf-recorder abre el micrófono (ver `Record._audioDev`,
  // que pone el monitor del altavoz), así que los dos ajustes no se parecen en
  // nada aunque se puedan tocar en la misma ficha.
  readonly property bool defaultRecordMic: false
  // Backend de captura del audio: "pulse" o "pipewire", y NADA más (wf-recorder
  // solo conoce esos dos, y cualquier otro valor hace que su AudioReader::create
  // devuelva nullptr y se grabe sin audio SIN avisar).
  //
  // "pulse" a propósito y no "pipewire", que sería lo obvio: medido en esta
  // máquina, el backend nativo de PipeWire de wf-recorder 0.6.0 conecta, crea
  // el stream de audio en el .mp4… y no le llega ni un buffer: el vídeo sale
  // mudo, sin un solo error, con el mismo código de salida 0. El de PulseAudio
  // (que aquí habla con PipeWire por su capa de compatibilidad, pipewire-pulse)
  // sí mete la pista aac. Como el fallo es mudo no se puede detectar en
  // ejecución, así que lo de serie es lo que se ha medido que funciona, y esto
  // queda como escape para otra máquina donde el nativo sí sea el bueno.
  readonly property string defaultRecordAudioBackend: "pulse"
  // Carpeta de destino. VACÍA a propósito: "" significa "la de vídeo del
  // sistema", que es la única carpeta donde uno va a buscar un vídeo sin que se
  // lo digan. Ojo con que no siempre es ~/Videos: services/Record la resuelve
  // en cuatro pasos (ajuste → $XDG_VIDEOS_DIR del entorno → el XDG_VIDEOS_DIR de
  // ~/.config/user-dirs.dirs → ~/Videos) porque en una instalación en español la
  // variable no suele estar exportada al entorno y el vídeo acaba en ~/Vídeos.
  readonly property string defaultRecordDir: ""

  // Carpeta de capturas del menú de la shell (Mod+Shift+S). VACÍA a propósito,
  // igual que `recordDir`: "" significa "la de capturas del sistema", que es la
  // única carpeta donde uno va a buscar una captura sin que se lo digan. La
  // resolución —ajuste → $XDG_PICTURES_DIR del entorno → su valor en
  // ~/.config/user-dirs.dirs → ~/Pictures/Screenshots— la hace
  // services/Screenshot, como hace Record con la carpeta de vídeo. NO es el
  // `screenshot-path` de niri: ese es para las capturas NATIVAS de niri, y el
  // menú de la shell captura con sus propios scripts, sin pasar por niri.
  readonly property string defaultScreenshotDir: ""
  // Copiar cada captura al portapapeles, además de guardarla. Encendido por
  // defecto porque es lo que hacía el menú desde siempre —capturar es para
  // pegar—, y apagarlo deja el archivo solo, para quien captura para archivar.
  readonly property bool defaultScreenshotClip: true

  // Fondos de pantalla: ruta absoluta del fondo aplicado ("" = ninguno).
  readonly property string defaultWallpaper: ""
  readonly property string defaultWallpaperDir: ""
  // Modo juego: desactiva animaciones y notificaciones para máximo rendimiento.
  readonly property bool defaultGamingMode: false
  readonly property bool defaultPresentationMode: false
  // Auto-cambio de fondo: cada N minutos se elige uno al azar de la carpeta.


  // Lanzador de aplicaciones (Mod+Space): panel abajo centrado con buscador +
  // rejilla de apps. Terminal p.ej. "kitty --single-instance" para abrir apps
  // con Terminal=true.
  readonly property int defaultIslandLauncherWidth: 760
  readonly property int defaultIslandLauncherHeight: 560
  // Historial del portapapeles
  readonly property int defaultIslandClipboardWidth: 640
  readonly property int defaultIslandClipboardHeight: 480

  // ── Selector de emojis (Mod+.) ─────────────────────────────────────────────
  // Algo más compacto que el historial: la rejilla no necesita tanto alto.
  readonly property int defaultIslandEmojiWidth: 560
  readonly property int defaultIslandEmojiHeight: 400

  // Calculadora (Mod+Shift+C): teclado completo con display de dos líneas,
  // así que pide más alto que los paneles de 172 (temporizador/grabador).
  readonly property int defaultIslandCalcWidth: 340
  readonly property int defaultIslandCalcHeight: 400

  // Terminal para las apps con `Terminal=true` del lanzador.
  //
  // Antes era una cadena fija, que en otra máquina sin esa terminal dejaba las
  // apps de terminal sin poder abrir y sin avisar de por qué. Ahora se busca la
  // primera que exista de una lista de las habituales, en el orden en que se
  // listan aquí. El sondeo se resuelve una vez al arrancar con `command -v` y el
  // resultado se guarda en `detectedTerminal`; el ajuste del usuario
  // (`terminalCmd`) manda siempre sobre esto, así que poner la terminal a mano en
  // el panel sigue teniendo prioridad.
  readonly property string defaultTerminalCmd: "kitty --single-instance"
  // Candidatas con el flag que abre un comando. El orden importa: la primera es
  // la que se usa en este equipo; la última, xterm, está siempre presente y por
  // eso va al final como red de seguridad.
  readonly property var terminalCandidates: [
    "kitty --single-instance",
    "alacritty -e",
    "wezterm start --",
    "gnome-terminal --",
    "konsole -e",
    "xfce4-terminal -x",
    "xterm -e"
  ]
  // Lo que se ha detectado. Vacío hasta que el sondeo acaba, y "" si no hay
  // ninguna terminal de la lista: `Launcher.launch` avisa en vez de abrir en
  // balde.
  property string detectedTerminal: ""
  property bool terminalProbed: false
  // ¿El usuario ha fijado la terminal a mano? Lo marca `applyObject` al leer un
  // `settings.json` que traiga la clave, y `set()`. Es lo que decide si manda su
  // ajuste o el sondeo. Comparar contra el default no vale: con eso no se puede
  // distinguir "no lo ha tocado" de "ha puesto otra terminal a propósito", y en
  // un equipo sin la del default el segundo caso se perdería.
  property bool terminalPinned: false

  // Brillo: mínimo para que la pantalla no se apague (0 = off). Por defecto 0:
  // el usuario puede poner el brillo a 0 si quiere apagar la pantalla.
  readonly property int defaultMinBrightness: 0
  // Hoja de Sonido del panel expandido: su alto y con qué tarjetas se abre.
  // Son AJUSTES y no estado de sesión: se guardan en settings.json y se
  // editan desde el panel de control (sección «Hoja de Sonido»), y la hoja
  // reabre como el usuario la dejó.
  readonly property int defaultSoundHeight: 560
  readonly property bool defaultSoundAppsExpanded: true
  readonly property bool defaultSoundOutputExpanded: false
  readonly property bool defaultSoundInputExpanded: false

  // Bluetooth: estado de encendido del adaptador PERSISTIDO. La shell lo
  // guarda en cada toggle y lo reaplica al arrancar (ver services/BtState);
  // los scripts de init/cuidador lo respetan (no fuerzan power on por su
  // cuenta). Por defecto encendido, como se venía haciendo.
  readonly property bool defaultBtPower: true

  // ---------------------------------------------------------------------------
  // Valores actuales (reactivos)
  // ---------------------------------------------------------------------------
  property string clockFormat: settings.defaultClockFormat
  property color background: settings.defaultBackground
  property color foreground: settings.defaultForeground
  property color accent: settings.defaultAccent
  property color muted: settings.defaultMuted
  // Tema activo y mandos del cristal. Ver services/Themes.qml para el catálogo
  // y la sección «Tema y cristal» de arriba para el significado de cada mando.
  property string theme: settings.defaultTheme
  property bool glass: settings.defaultGlass
  // El cristal que se PINTA: el de la preferencia, apagado en modo juego y en
  // modo ahorro (el blur es lo más caro de la GPU). La preferencia (`glass`) no
  // cambia, así que al salir de esos modos vuelve.
  readonly property bool glassActive: glass && !gamingMode && !PowerProfile.saving

  // Animaciones instantáneas: modo juego o ahorro.
  readonly property bool reduceMotion: gamingMode || PowerProfile.saving
  property real glassOpacity: settings.defaultGlassOpacity
  property real glassBorder: settings.defaultGlassBorder
  property real glassHighlight: settings.defaultGlassHighlight
  property real glassTint: settings.defaultGlassTint
  property bool glassBlur: settings.defaultGlassBlur

  // ── Colores derivados del cristal ─────────────────────────────────────────
  // Las superficies que hacen de «cristal» leen SIEMPRE de aquí, no de
  // `background` a pelo: así el mismo componente sirve para el tema opaco y
  // para el translúcido sin saber cuál está puesto. `surface` es el relleno;
  // `glassEdge` es el filo y `glassTintColor` el tinte del acento, que salen
  // del foreground/acento para que un tema claro también funcione.
  readonly property color surface: glassActive
    ? Qt.alpha(settings.background, settings.glassOpacity)
    : settings.background
  readonly property color glassEdge: Qt.rgba(settings.foreground.r,
    settings.foreground.g, settings.foreground.b, settings.glassBorder)
  readonly property color glassTintColor: Qt.alpha(settings.accent,
    settings.glassTint)
  // Cuando está activo, cambiar de fondo vuelve a calcular los tres colores de
  // arriba desde la imagen nueva (WallpaperColors). El fondo NO se toca: el
  // negro puro es una decisión tuya, no un papel que la imagen pueda saber.
  property bool colorsFromWallpaper: settings.defaultColorsFromWallpaper
  // Las ventanas de niri toman ese mismo acento (ver WallpaperColors).
  property bool niriColorsFromWallpaper: settings.defaultNiriColorsFromWallpaper
  // Los dos mandos de `WallpaperColors`. Cambiarlos vuelve a calcular los tres
  // colores aunque el fondo siga siendo el mismo, que es justo lo que se quiere
  // al probarlos.
  property string colorSchemeType: settings.defaultColorSchemeType
  property string colorSchemePrefer: settings.defaultColorSchemePrefer

  property string shellStyle: settings.defaultShellStyle
  // La barra a todo el ancho (Extendida).
  readonly property bool extendedBar: shellStyle === "extended"
  // Ancho real del pill en modo compacto (lo publica el island; lo leen los
  // catchers para situar los paneles que salen centrados sobre él).
  property real compactPillWidth: 150
  property int extendedBarHeight: settings.defaultExtendedBarHeight
  property int islandPositionX: settings.defaultIslandPositionX
  property int islandTopMargin: settings.defaultIslandTopMargin
  property int islandCollapsedWidth: settings.defaultIslandCollapsedWidth
  property int islandCollapsedHeight: settings.defaultIslandCollapsedHeight
  property int islandBottomMargin: settings.defaultIslandBottomMargin
  property int islandRadius: settings.defaultIslandRadius
  property string islandStatusBubbles: settings.defaultIslandStatusBubbles
  property string islandMediaBubbles: settings.defaultIslandMediaBubbles
  property string islandWorkspaces: settings.defaultIslandWorkspaces
  property int islandWorkspacesDuration: settings.defaultIslandWorkspacesDuration
  property bool islandAutoHide: settings.defaultIslandAutoHide
  // Con auto-ocultación y una ventana que cubre la pantalla, la isla se sube a la
  // capa overlay (ver IslandWindow, `raisedOverCover`). Apagado, se esconde como antes.
  property bool islandOverCover: settings.defaultIslandOverCover

  property int islandExpandedWidth: settings.defaultIslandExpandedWidth
  property int islandExpandedHeight: settings.defaultIslandExpandedHeight
  property int osdDuration: settings.defaultOsdDuration
  property int osdMorphDuration: settings.defaultOsdMorphDuration
  property string osdIconFont: settings.defaultOsdIconFont
  property string osdIconSet: settings.defaultOsdIconSet
  property int minBrightness: settings.defaultMinBrightness
  // Sonido: la hoja de la píldora (alto y tarjetas desplegadas al entrar)
  property int soundHeight: settings.defaultSoundHeight
  property bool soundAppsExpanded: settings.defaultSoundAppsExpanded
  property bool soundOutputExpanded: settings.defaultSoundOutputExpanded
  property bool soundInputExpanded: settings.defaultSoundInputExpanded

  // Notificaciones
  property int notifyDuration: settings.defaultNotifyDuration
  property int islandNotificationWidth: settings.defaultIslandNotificationWidth
  property int islandNotificationHeight: settings.defaultIslandNotificationHeight
  property int islandNotifRadius: settings.defaultIslandNotifRadius
  // Aviso de ventana enfocada

  // Menú de energía
  property int islandPowerWidth: settings.defaultIslandPowerWidth
  property int islandPowerHeight: settings.defaultIslandPowerHeight
  property int islandWallpaperWidth: settings.defaultIslandWallpaperWidth
  property int islandWallpaperHeight: settings.defaultIslandWallpaperHeight
  // Temporizador / cronómetro
  property int islandTimerWidth: settings.defaultIslandTimerWidth
  property int islandTimerHeight: settings.defaultIslandTimerHeight
  property int timerLastSec: settings.defaultTimerLastSec
  property string timerLastMode: settings.defaultTimerLastMode
  property bool timerSecUntouched: settings.defaultTimerSecUntouched
  property bool timerSound: settings.defaultTimerSound
  property int nightIntensity: settings.defaultNightIntensity
  property int timerTargetSec: settings.defaultTimerTargetSec

  // Grabador de pantalla (Mod+Shift+R)
  property int islandRecordWidth: settings.defaultIslandRecordWidth
  property int islandRecordHeight: settings.defaultIslandRecordHeight
  property string recordLastMode: settings.defaultRecordLastMode
  property int recordFps: settings.defaultRecordFps
  property bool recordAudio: settings.defaultRecordAudio
  property bool recordMic: settings.defaultRecordMic
  property string recordAudioBackend: settings.defaultRecordAudioBackend
  property string recordDir: settings.defaultRecordDir
  // Menú de capturas (Mod+Shift+S): carpeta de destino y copia al portapapeles.
  // Estos dos NO tocan `screenshotPath` de niri: el de niri es el sitio donde
  // niri guarda sus capturas NATIVAS, y el menú de la shell captura con sus
  // propios scripts (ver Screenshot.qml y scripts/screenshot-*.sh), que no
  // pasan por el `screenshot-path` del startup.kdl.
  property string screenshotDir: settings.defaultScreenshotDir
  property bool screenshotClip: settings.defaultScreenshotClip
  property string powerOffCmd: settings.defaultPowerOffCmd
  property string rebootCmd: settings.defaultRebootCmd
  property string suspendCmd: settings.defaultSuspendCmd
  property string lockCmd: settings.defaultLockCmd
  property string language: settings.defaultLanguage

  // Fondos de pantalla (selector Mod+Shift+W)
  property string wallpaper: settings.defaultWallpaper
  property string wallpaperDir: settings.defaultWallpaperDir
  property bool gamingMode: settings.defaultGamingMode
  onGamingModeChanged: Quickshell.execDetached(["sh", "-c", "~/.config/quickshell/shell/scripts/toggle_gaming_mode.sh " + (gamingMode ? "on" : "off")])
  property bool presentationMode: settings.defaultPresentationMode


  // Lanzador de aplicaciones (Mod+Space)
  property int islandLauncherWidth: settings.defaultIslandLauncherWidth
  property int islandLauncherHeight: settings.defaultIslandLauncherHeight

  // Mapa unificado de tamaños de superficie (para cambios futuros): se deriva
  // de las propiedades individuales, así que no hay que mantener dos fuentes.
  readonly property var surfaceSizes: ({
    collapsed: { width: islandCollapsedWidth, height: islandCollapsedHeight },
    expanded: { width: islandExpandedWidth, height: islandExpandedHeight },
    power: { width: islandPowerWidth, height: islandPowerHeight },
    wallpaper: { width: islandWallpaperWidth, height: islandWallpaperHeight },
    launcher: { width: islandLauncherWidth, height: islandLauncherHeight },
    clipboard: { width: islandClipboardWidth, height: islandClipboardHeight },
    emoji: { width: islandEmojiWidth, height: islandEmojiHeight },
    calc: { width: islandCalcWidth, height: islandCalcHeight },
    timer: { width: islandTimerWidth, height: islandTimerHeight },
    record: { width: islandRecordWidth, height: islandRecordHeight },
    notification: { width: islandNotificationWidth, height: islandNotificationHeight }
  })
  // Historial del portapapeles
  property int islandClipboardWidth: settings.defaultIslandClipboardWidth
  property int islandClipboardHeight: settings.defaultIslandClipboardHeight
  // Selector de emojis (Mod+.)
  property int islandEmojiWidth: settings.defaultIslandEmojiWidth
  property int islandEmojiHeight: settings.defaultIslandEmojiHeight
  // Calculadora (Mod+Shift+C)
  property int islandCalcWidth: settings.defaultIslandCalcWidth
  property int islandCalcHeight: settings.defaultIslandCalcHeight
  property string terminalCmd: settings.defaultTerminalCmd

  // Notificaciones: silencio (sin banner, solo historial).
  property bool notifMuted: settings.defaultNotifMuted

  // Aviso de batería baja: activado y umbral (%) al que avisa.
  property bool lowBatteryAlert: settings.defaultLowBatteryAlert
  property int lowBatteryLevel: settings.defaultLowBatteryLevel

  // Bluetooth: encendido del adaptador guardado (aplicado al arrancar).
  property bool btPower: settings.defaultBtPower

  // TRUE cuando config/settings.json ya se leyó al arrancar (o no existía).
  // La aplicación de estado (BtState) espera a esto para no pisar los
  // valores antes de tiempo.
  property bool loaded: false

  // ---------------------------------------------------------------------------
  // API
  // ---------------------------------------------------------------------------

  // Aplica un valor y lo persiste. No-op si no cambió realmente.
  function set(key: string, value: var): void {
    if (settings[key] !== undefined && settings[key].toString() === value.toString()) return
    settings[key] = value
    if (key === "terminalCmd") settings.terminalPinned = true
    settings.save()
  }

  // Aplica varios valores y guarda UNA vez. Lo usa `Themes.apply()`: cambiar de
  // tema toca siete campos (paleta + cristal) y persistirlos de uno en uno
  // escribiría el JSON ocho veces, con el FileView releyéndolo en mitad del
  // cambio y el tema aplicándose a medias.
  function setMany(values: var): void {
    if (values === null || values === undefined) return
    for (var key in values) {
      if (settings[key] !== undefined) settings[key] = values[key]
    }
    settings.save()
  }

  // ---------------------------------------------------------------------------
  // Persistencia
  // ---------------------------------------------------------------------------

  function toObject(): var {
    return {
      clockFormat: settings.clockFormat,
      background: settings.background.toString(),
      foreground: settings.foreground.toString(),
      accent: settings.accent.toString(),
      muted: settings.muted.toString(),
      theme: settings.theme,
      glass: settings.glass,
      glassOpacity: settings.glassOpacity,
      glassBorder: settings.glassBorder,
      glassHighlight: settings.glassHighlight,
      glassTint: settings.glassTint,
      glassBlur: settings.glassBlur,
      shellStyle: settings.shellStyle,
      extendedBarHeight: settings.extendedBarHeight,
      islandPositionX: settings.islandPositionX,
      islandTopMargin: settings.islandTopMargin,
      islandCollapsedWidth: settings.islandCollapsedWidth,
      islandCollapsedHeight: settings.islandCollapsedHeight,
      islandBottomMargin: settings.islandBottomMargin,
      islandRadius: settings.islandRadius,
      islandStatusBubbles: settings.islandStatusBubbles,
      islandMediaBubbles: settings.islandMediaBubbles,
      islandWorkspaces: settings.islandWorkspaces,
      islandWorkspacesDuration: settings.islandWorkspacesDuration,
      islandAutoHide: settings.islandAutoHide,
      islandOverCover: settings.islandOverCover,
      islandExpandedWidth: settings.islandExpandedWidth,
      islandExpandedHeight: settings.islandExpandedHeight,
      osdDuration: settings.osdDuration,
      osdMorphDuration: settings.osdMorphDuration,
      osdIconFont: settings.osdIconFont,
      osdIconSet: settings.osdIconSet,
      minBrightness: settings.minBrightness,
      soundHeight: settings.soundHeight,
      soundAppsExpanded: settings.soundAppsExpanded,
      soundOutputExpanded: settings.soundOutputExpanded,
      soundInputExpanded: settings.soundInputExpanded,
      notifyDuration: settings.notifyDuration,
      islandNotificationWidth: settings.islandNotificationWidth,
      islandNotificationHeight: settings.islandNotificationHeight,
      islandNotifRadius: settings.islandNotifRadius,
      islandPowerWidth: settings.islandPowerWidth,
      islandPowerHeight: settings.islandPowerHeight,
      islandWallpaperWidth: settings.islandWallpaperWidth,
      islandWallpaperHeight: settings.islandWallpaperHeight,
      islandTimerWidth: settings.islandTimerWidth,
      islandTimerHeight: settings.islandTimerHeight,
      timerLastSec: settings.timerLastSec,
      timerLastMode: settings.timerLastMode,
      timerSecUntouched: settings.timerSecUntouched,
      timerSound: settings.timerSound,
      nightIntensity: settings.nightIntensity,
      timerTargetSec: settings.timerTargetSec,
      islandRecordWidth: settings.islandRecordWidth,
      islandRecordHeight: settings.islandRecordHeight,
      recordLastMode: settings.recordLastMode,
      recordFps: settings.recordFps,
      recordAudio: settings.recordAudio,
      recordMic: settings.recordMic,
      recordAudioBackend: settings.recordAudioBackend,
      recordDir: settings.recordDir,
      screenshotDir: settings.screenshotDir,
      screenshotClip: settings.screenshotClip,
      powerOffCmd: settings.powerOffCmd,
      rebootCmd: settings.rebootCmd,
      suspendCmd: settings.suspendCmd,
      lockCmd: settings.lockCmd,
      language: settings.language,
      wallpaper: settings.wallpaper,
      wallpaperDir: settings.wallpaperDir,
      gamingMode: settings.gamingMode,
      presentationMode: settings.presentationMode,

      islandLauncherWidth: settings.islandLauncherWidth,
      islandLauncherHeight: settings.islandLauncherHeight,
      // Historial del portapapeles
      islandClipboardWidth: settings.islandClipboardWidth,
      islandClipboardHeight: settings.islandClipboardHeight,
      // Selector de emojis (Mod+.)
      islandEmojiWidth: settings.islandEmojiWidth,
      islandEmojiHeight: settings.islandEmojiHeight,
      // Calculadora (Mod+Shift+C)
      islandCalcWidth: settings.islandCalcWidth,
      islandCalcHeight: settings.islandCalcHeight,
      terminalCmd: settings.terminalCmd,
      notifMuted: settings.notifMuted,
      lowBatteryAlert: settings.lowBatteryAlert,
      lowBatteryLevel: settings.lowBatteryLevel,
      btPower: settings.btPower,
      colorsFromWallpaper: settings.colorsFromWallpaper,
      niriColorsFromWallpaper: settings.niriColorsFromWallpaper,
      colorSchemeType: settings.colorSchemeType,
      colorSchemePrefer: settings.colorSchemePrefer
    }
  }

  function applyObject(obj: var): void {
    if (obj === null || obj === undefined) return
    if (obj.clockFormat !== undefined) settings.clockFormat = obj.clockFormat
    if (obj.background !== undefined) settings.background = obj.background
    if (obj.foreground !== undefined) settings.foreground = obj.foreground
    if (obj.accent !== undefined) settings.accent = obj.accent
    if (obj.muted !== undefined) settings.muted = obj.muted
    if (obj.theme !== undefined) settings.theme = String(obj.theme)
    if (obj.glass !== undefined) settings.glass = !!obj.glass
    if (obj.glassOpacity !== undefined) settings.glassOpacity = Math.max(0, Math.min(1, Number(obj.glassOpacity)))
    if (obj.glassBorder !== undefined) settings.glassBorder = Math.max(0, Math.min(1, Number(obj.glassBorder)))
    if (obj.glassHighlight !== undefined) settings.glassHighlight = Math.max(0, Math.min(1, Number(obj.glassHighlight)))
    if (obj.glassTint !== undefined) settings.glassTint = Math.max(0, Math.min(1, Number(obj.glassTint)))
    if (obj.glassBlur !== undefined) settings.glassBlur = !!obj.glassBlur
    if (obj.shellStyle !== undefined) settings.shellStyle = String(obj.shellStyle)
    if (obj.extendedBarHeight !== undefined) settings.extendedBarHeight = obj.extendedBarHeight
    if (obj.islandPositionX !== undefined) settings.islandPositionX = obj.islandPositionX
    if (obj.islandTopMargin !== undefined) settings.islandTopMargin = obj.islandTopMargin
    if (obj.islandCollapsedWidth !== undefined) settings.islandCollapsedWidth = obj.islandCollapsedWidth
    if (obj.islandCollapsedHeight !== undefined) settings.islandCollapsedHeight = obj.islandCollapsedHeight
    if (obj.islandBottomMargin !== undefined) settings.islandBottomMargin = obj.islandBottomMargin
    if (obj.islandRadius !== undefined) settings.islandRadius = obj.islandRadius
    if (obj.islandStatusBubbles !== undefined) settings.islandStatusBubbles = String(obj.islandStatusBubbles)
    if (obj.islandMediaBubbles !== undefined) settings.islandMediaBubbles = String(obj.islandMediaBubbles)
    if (obj.islandWorkspaces !== undefined) settings.islandWorkspaces = String(obj.islandWorkspaces)
    if (obj.islandWorkspacesDuration !== undefined) settings.islandWorkspacesDuration = obj.islandWorkspacesDuration
    if (obj.islandAutoHide !== undefined) settings.islandAutoHide = !!obj.islandAutoHide
    if (obj.islandOverCover !== undefined) settings.islandOverCover = !!obj.islandOverCover
    if (obj.islandExpandedWidth !== undefined) settings.islandExpandedWidth = obj.islandExpandedWidth
    if (obj.islandExpandedHeight !== undefined) settings.islandExpandedHeight = obj.islandExpandedHeight
    if (obj.osdDuration !== undefined) settings.osdDuration = obj.osdDuration
    if (obj.osdMorphDuration !== undefined) settings.osdMorphDuration = obj.osdMorphDuration
    if (obj.osdIconFont !== undefined) settings.osdIconFont = obj.osdIconFont
    if (obj.osdIconSet !== undefined) settings.osdIconSet = obj.osdIconSet
    if (obj.minBrightness !== undefined) settings.minBrightness = obj.minBrightness
    if (obj.soundHeight !== undefined) settings.soundHeight = obj.soundHeight
    if (obj.soundAppsExpanded !== undefined) settings.soundAppsExpanded = !!obj.soundAppsExpanded
    if (obj.soundOutputExpanded !== undefined) settings.soundOutputExpanded = !!obj.soundOutputExpanded
    if (obj.soundInputExpanded !== undefined) settings.soundInputExpanded = !!obj.soundInputExpanded
    if (obj.notifyDuration !== undefined) settings.notifyDuration = obj.notifyDuration
    if (obj.islandNotificationWidth !== undefined) settings.islandNotificationWidth = obj.islandNotificationWidth
    if (obj.islandNotificationHeight !== undefined) settings.islandNotificationHeight = obj.islandNotificationHeight
    if (obj.islandNotifRadius !== undefined) settings.islandNotifRadius = obj.islandNotifRadius
    if (obj.islandPowerWidth !== undefined) settings.islandPowerWidth = obj.islandPowerWidth
    if (obj.islandPowerHeight !== undefined) settings.islandPowerHeight = obj.islandPowerHeight
    if (obj.islandWallpaperWidth !== undefined) settings.islandWallpaperWidth = obj.islandWallpaperWidth
    if (obj.islandWallpaperHeight !== undefined) settings.islandWallpaperHeight = obj.islandWallpaperHeight
    if (obj.islandTimerWidth !== undefined) settings.islandTimerWidth = obj.islandTimerWidth
    if (obj.islandTimerHeight !== undefined) settings.islandTimerHeight = obj.islandTimerHeight
    if (obj.timerLastSec !== undefined) settings.timerLastSec = obj.timerLastSec
    if (obj.timerLastMode !== undefined) settings.timerLastMode = obj.timerLastMode
    if (obj.timerSecUntouched !== undefined) settings.timerSecUntouched = obj.timerSecUntouched
    if (obj.timerSound !== undefined) settings.timerSound = obj.timerSound
    if (obj.nightIntensity !== undefined) settings.nightIntensity = Math.max(0, Math.min(100, Math.round(obj.nightIntensity)))
    if (obj.timerTargetSec !== undefined) settings.timerTargetSec = obj.timerTargetSec
    if (obj.islandRecordWidth !== undefined) settings.islandRecordWidth = obj.islandRecordWidth
    if (obj.islandRecordHeight !== undefined) settings.islandRecordHeight = obj.islandRecordHeight
    if (obj.recordLastMode !== undefined) settings.recordLastMode = obj.recordLastMode
    if (obj.recordFps !== undefined) settings.recordFps = obj.recordFps
    if (obj.recordAudio !== undefined) settings.recordAudio = obj.recordAudio
    if (obj.recordMic !== undefined) settings.recordMic = obj.recordMic
    if (obj.recordAudioBackend !== undefined) settings.recordAudioBackend = obj.recordAudioBackend
    if (obj.recordDir !== undefined) settings.recordDir = obj.recordDir
    if (obj.screenshotDir !== undefined) settings.screenshotDir = obj.screenshotDir
    if (obj.screenshotClip !== undefined) settings.screenshotClip = !!obj.screenshotClip
    if (obj.powerOffCmd !== undefined) settings.powerOffCmd = obj.powerOffCmd
    if (obj.rebootCmd !== undefined) settings.rebootCmd = obj.rebootCmd
    if (obj.suspendCmd !== undefined) settings.suspendCmd = obj.suspendCmd
    if (obj.lockCmd !== undefined) settings.lockCmd = obj.lockCmd
    if (obj.language !== undefined) settings.language = (obj.language === "en" ? "en" : "es")
    if (obj.wallpaper !== undefined) settings.wallpaper = obj.wallpaper
    if (obj.wallpaperDir !== undefined) settings.wallpaperDir = obj.wallpaperDir
    if (obj.gamingMode !== undefined) settings.gamingMode = !!obj.gamingMode
    if (obj.presentationMode !== undefined) settings.presentationMode = !!obj.presentationMode

    if (obj.islandLauncherWidth !== undefined) settings.islandLauncherWidth = obj.islandLauncherWidth
    if (obj.islandLauncherHeight !== undefined) settings.islandLauncherHeight = obj.islandLauncherHeight
    // Historial del portapapeles
    if (obj.islandClipboardWidth !== undefined) settings.islandClipboardWidth = obj.islandClipboardWidth
    if (obj.islandClipboardHeight !== undefined) settings.islandClipboardHeight = obj.islandClipboardHeight
    // Selector de emojis (Mod+.)
    if (obj.islandEmojiWidth !== undefined) settings.islandEmojiWidth = obj.islandEmojiWidth
    if (obj.islandEmojiHeight !== undefined) settings.islandEmojiHeight = obj.islandEmojiHeight
    // Calculadora (Mod+Shift+C)
    if (obj.islandCalcWidth !== undefined) settings.islandCalcWidth = obj.islandCalcWidth
    if (obj.islandCalcHeight !== undefined) settings.islandCalcHeight = obj.islandCalcHeight
    if (obj.terminalCmd !== undefined) {
      settings.terminalCmd = obj.terminalCmd
      // Venir la clave en el fichero significa que el usuario la puso a mano.
      settings.terminalPinned = true
    }
    if (obj.notifMuted !== undefined) settings.notifMuted = obj.notifMuted
    if (obj.lowBatteryAlert !== undefined) settings.lowBatteryAlert = !!obj.lowBatteryAlert
    if (obj.lowBatteryLevel !== undefined) settings.lowBatteryLevel = Math.max(5, Math.min(50, Math.round(Number(obj.lowBatteryLevel))))
    if (obj.btPower !== undefined) settings.btPower = !!obj.btPower
    if (obj.colorsFromWallpaper !== undefined) settings.colorsFromWallpaper = !!obj.colorsFromWallpaper
    if (obj.niriColorsFromWallpaper !== undefined) settings.niriColorsFromWallpaper = !!obj.niriColorsFromWallpaper
    // Los dos mandos del color del fondo. Aquí se leen tal cual, sin validar:
    // quien sabe qué valores acepta matugen de verdad es `WallpaperColors`, que
    // los normaliza al montar la orden. Validar en los dos sitios sería tener la
    // lista de matugen escrita dos veces, y las listas duplicadas se
    // desincronizan sin que nadie se entere.
    if (obj.colorSchemeType !== undefined) settings.colorSchemeType = String(obj.colorSchemeType)
    if (obj.colorSchemePrefer !== undefined) settings.colorSchemePrefer = String(obj.colorSchemePrefer)
  }

  // Lee config/settings.json y aplica los valores. La lectura va por Process
  // (`cat`): el texto de FileView es la caché de una lectura asíncrona y podía
  // devolver "" (valores en defaults al arrancar) o un contenido viejo cuando
  // el propio save() disparaba onFileChanged (revertía lo recién guardado).
  // `cat` devuelve siempre el contenido real del archivo.
  property int _loadSeq: 0
  property int _wantedSeq: 0

  function loadFromFile(): void {
    settings._loadSeq++
    settings._wantedSeq = settings._loadSeq
    configReader.running = true
  }

  Process {
    id: configReader
    command: ["cat", settings.settingsFile]
    stdout: StdioCollector {
      onStreamFinished: settings._applyLoaded(this.text)
    }
  }

  function _applyLoaded(raw: string): void {
    // Si ya se pidió otra lectura más nueva, esta respuesta es la vieja.
    if (settings._wantedSeq !== settings._loadSeq) return
    var t = (raw || "").trim()
    if (t !== "") {
      var obj
      try { obj = JSON.parse(t) } catch (e) { obj = null }
      if (obj) settings.applyObject(obj)
    }
    // Aunque no haya archivo o sea inválido, la carga terminó: los
    // consumidores (BtState) ya pueden aplicar los valores por defecto.
    settings.loaded = true
  }

  // Escribe el JSON en disco (base64 para evitar problemas de comillas).
  // Escritura atómica (tmp + mv): el watcher nunca ve un archivo incompleto.
  function save(): void {
    var content = JSON.stringify(settings.toObject(), null, 2)
    var b64 = B64.encode(content)
    var file = settings.settingsFile
    var dir = file.substring(0, file.lastIndexOf("/"))
    Quickshell.execDetached(["sh", "-c",
      "mkdir -p '" + dir + "' && printf %s '" + b64 + "' | base64 -d > '" + file + ".tmp' && mv '" + file + ".tmp' '" + file + "'"])
  }

  // Vigila el archivo: si se edita a mano, la shell se actualiza al vuelo.
  FileView {
    id: fileView
    path: settings.settingsFile
    watchChanges: true
    onFileChanged: settings.loadFromFile()
  }

  // ── Sondear la terminal del sistema ───────────────────────────────────────
  // Una sola vez al arrancar, y solo si el usuario NO ha puesto la suya. Se
  // recorre `terminalCandidates` con `command -v` y se queda con la primera que
  // exista; si ninguna, `detectedTerminal` queda a "" y `Launcher.launch` lo dice
  // en vez de lanzar un comando que no va a ninguna parte.
  //
  // Un solo `sh` para toda la lista en vez de uno por candidata: son nueve
  // `command -v` (nueve forks) al arrancar de la sesión, por un valor que no
  // cambia nunca.
  readonly property string _termProbe:
    "for c in " + terminalCandidates.map(t => "'" + t.split(" ")[0] + "'").join(" ") + "; do"
    + " command -v \"$c\" >/dev/null 2>&1 && { echo \"$c\"; exit 0; }; done; echo ''"

  Process {
    id: termProbe
    command: ["sh", "-c", settings._termProbe]
    stdout: StdioCollector {
      onStreamFinished: {
        const bin = String(this.text).trim()
        let cmd = ""
        if (bin !== "") {
          for (let i = 0; i < settings.terminalCandidates.length; i++) {
            if (settings.terminalCandidates[i].split(" ")[0] === bin) {
              cmd = settings.terminalCandidates[i]
              break
            }
          }
        }
        settings.detectedTerminal = cmd
        settings.terminalProbed = true
      }
    }
  }

  // Lo que el lanzador debe usar de verdad: el ajuste del usuario si lo hay
  // puesto a mano, y si no, la terminal detectada, y si tampoco, "" (para que
  // `Launcher.launch` avise).
  readonly property string terminalForApps:
    settings.terminalPinned ? terminalCmd : detectedTerminal

  Component.onCompleted: {
    settings.loadFromFile()
    termProbe.running = true
  }
}