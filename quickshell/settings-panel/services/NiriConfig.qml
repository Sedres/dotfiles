pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Motor de configuración de niri: lee ~/.config/niri/conf.d/*.kdl, expone los
// valores actuales como mapa reactivo y escribe cambios en vivo (recargando
// niri con load-config-file). También vigila los archivos por si los editan
// a mano.
//
// El modelo de navegación (`nav`) agrupa los ajustes en categorías (con icono)
// y secciones (con icono): el panel expande las categorías en la barra lateral
// y muestra a la derecha solo los ajustes de la sección seleccionada.
Singleton {
  id: root

  readonly property string niriDir: Quickshell.env("HOME") + "/.config/niri"

  property var values: ({})
  property var found: ({})
  property var raw: ({})      // id → valor crudo del dump (útil para offset)
  property bool loaded: false

  signal valuesReloaded()

  // Se dispara cuando el ARCHIVO ha cambiado por fuera del panel: alguien
  // editando el .kdl a mano con el panel abierto. Lo consume ConfigPanel para
  // volver a tomar la foto de valores.
  //
  // Esto es lo que hacia falta el boton «Releer», y sin el. Con la foto vieja,
  // una edicion a mano se veia como «cambio guardado» con su flecha de vuelta,
  // y esa flecha deshacia lo que habias escrito a mano. Distinguir ESTA recarga
  // de la que dispara una escritura del propio panel es lo unico que hace
  // falta, y es trivial: la del panel pasa por `onExited`, que va marcada como
  // interna.
  //
  // Lleva WHICHES claves son ajenas, no un «ha pasado algo» a secas. Antes
  // re-snapshotaba la foto entera y eso rompía el deshacer: el aviso del
  // FileView llega DESPUÉS de que salga el proceso, así que para una escritura
  // del propio panel `_writing` ya era false, la recarga se tomaba por externa y
  // la foto se movía al valor recién escrito. Medido: cambiar un ajuste con el
  // panel daba «1 cambio guardado» y un segundo después «0», sin haber pasado
  // nada. O sea, el cambio era indeshecible.
  //
  // Con la lista ya no: se re-snapshotan solo las claves cuyo valor en el
  // archivo NO es el que el panel escribió.
  signal externalChange(var ids)

  // ¿La recarga en curso viene de fuera? Se levanta al leer el volcado.
  property bool _external: false

  // Token que el panel ha escrito por su cuenta en cada clave, para poder
  // distinguir su escritura de la de alguien.
  property var _selfWrote: ({})

  // secuencia para descartar respuestas viejas del proceso
  property int _seq: 0

  // ---------------------------------------------------------------------------
  // COLA DE ESCRITURA (esto es lo que hacía que "funcionara al revés")
  //
  // Antes cada cambio lanzaba su propio `python3 niri-set.py` con
  // execDetached. Dos cambios seguidos a 50 ms (un interruptor, o dos
  // posiciones de un deslizador) lanzan dos procesos a la vez, y cada uno leia el
  // archivo, tocaba su clave y lo reescribia entero. Los dos leían la misma
  // base, así que el que terminaba último machacaba al otro con una versión
  // obsoleta: se perdía el último cambio. Medido: `true` y luego `false` a 50
  // ms acababan en `true`, con el panel diciendo `false` — de ahí el "se activa
  // y hace lo contrario".
  //
  // Ahora hay UN solo proceso de escritura vivo. Lo que llega mientras otro
  // corre se guarda en `_pending` y, si es la MISMA clave, se sobrescribe: para
  // un deslizador arrastrado solo importa el valor final, no cada paso
  // intermedio.
  property bool _writing: false
  property var _pending: ({})

  // Fallo de la última escritura (stderr del script), para poder avisar en vez
  // de dejar el interruptor diciendo una cosa y la config otra.
  property string lastCmd: ""
  property string lastError: ""
  signal writeFailed(string message)

  // ---------------------------------------------------------------------------
  // Definiciones
  //   section = id de la sección a la que pertenece cada ajuste (ver `nav`).
  // ---------------------------------------------------------------------------
  property var defs: [
    // layout → gaps
    { id: "gaps", file: "layout.kdl", block: "layout", key: "gaps", type: "int", min: 0, max: 48, step: 1, label: Lang.tr("nset.gaps"), subtitle: "px", section: "layout" },
    { id: "centerFocusedColumn", file: "layout.kdl", block: "layout", key: "center-focused-column", type: "enum", options: ["never", "always", "on-overflow"],
      labels: [Lang.tr("nset.centerFocusedColumn.o0"), Lang.tr("nset.centerFocusedColumn.o1"), Lang.tr("nset.centerFocusedColumn.o2")], label: Lang.tr("nset.centerFocusedColumn"), section: "layout" },
    { id: "defaultColumnWidth", file: "layout.kdl", block: "layout/default-column-width", key: "proportion", type: "float", min: 0.2, max: 0.9, step: 0.05, label: Lang.tr("nset.defaultColumnWidth"), section: "layout" },

    // ── Decoración: el anillo de foco, antes en «Distribución» ────────────
    //
    // Estaba en «Distribución» porque comparte el MISMO bloque del archivo que
    // los gaps (`layout.kdl`), y eso fue lo que decidí al aplanar el nav: se
    // agrupó por archivo en vez de por concepto. El resultado era una sección
    // llamada «Distribución» que además de decirnos cómo se colocan las ventanas
    // nos decía de qué color se pinta la que tiene el foco, que no es
    // distribución de nada.
    //
    // Va con el borde y no por el archivo, sino porque es lo MISMO: las dos
    // piezas son el crost de la ventana y las dos llevan una pareja de colores
    // activo/inactivo. Si el marco dice «esta es la ventana activa» con su
    // color, el anillo dice lo mismo con el suyo; tenerlos en apartados
    // distintos obligaba a saltar para cambiar algo del mismo tipo.
    { id: "focusRingWidth", file: "layout.kdl", block: "layout/focus-ring", key: "width", type: "int", min: 0, max: 8, step: 1, label: Lang.tr("nset.focusRingWidth"), subtitle: "px", section: "decor" },
    { id: "focusRingActive", file: "layout.kdl", block: "layout/focus-ring", key: "active-color", type: "color", uso: "borde", label: Lang.tr("nset.focusRingActive"), section: "decor" },
    { id: "focusRingInactive", file: "layout.kdl", block: "layout/focus-ring", key: "inactive-color", type: "color", uso: "borde", label: Lang.tr("nset.focusRingInactive"), section: "decor" },

    // ── Decoración: el borde ──
    { id: "borderOn", file: "layout.kdl", block: "layout/border", key: "on", type: "bool", special: "flag", label: Lang.tr("nset.borderOn"), section: "decor" },
    { id: "borderWidth", file: "layout.kdl", block: "layout/border", key: "width", type: "int", min: 0, max: 8, step: 1, label: Lang.tr("nset.borderWidth"), subtitle: "px", section: "decor" },
    { id: "borderActive", file: "layout.kdl", block: "layout/border", key: "active-color", type: "color", uso: "borde", label: Lang.tr("nset.borderActive"), section: "decor" },
    { id: "borderInactive", file: "layout.kdl", block: "layout/border", key: "inactive-color", type: "color", uso: "borde", label: Lang.tr("nset.borderInactive"), section: "decor" },
    { id: "borderUrgent", file: "layout.kdl", block: "layout/border", key: "urgent-color", type: "color", uso: "borde", label: Lang.tr("nset.borderUrgent"), section: "decor" },

    // layout → shadows
    { id: "shadowOn", file: "layout.kdl", block: "layout/shadow", key: "on", type: "bool", special: "flag", label: Lang.tr("nset.shadowOn"), section: "decor" },
    { id: "shadowSoftness", file: "layout.kdl", block: "layout/shadow", key: "softness", type: "int", min: 0, max: 120, step: 1, label: Lang.tr("nset.shadowSoftness"), section: "decor" },
    { id: "shadowSpread", file: "layout.kdl", block: "layout/shadow", key: "spread", type: "int", min: 0, max: 60, step: 1, label: Lang.tr("nset.shadowSpread"), section: "decor" },
    { id: "shadowOffsetY", file: "layout.kdl", block: "layout/shadow", key: "offset", type: "int", min: -40, max: 40, step: 1, label: Lang.tr("nset.shadowOffsetY"), subtitle: "px", special: "offset-y", section: "decor" },
    { id: "shadowColor", file: "layout.kdl", block: "layout/shadow", key: "color", type: "color", uso: "borde", label: Lang.tr("nset.shadowColor"), section: "decor" },
    { id: "windowCornerRadius", file: "window-rules.kdl", block: "window-rule", key: "geometry-corner-radius", type: "int", min: 0, max: 48, step: 1, label: Lang.tr("nset.windowCornerRadius"), subtitle: "px", desc: Lang.tr("nset.windowCornerRadius.d"), section: "decor" },
    { id: "clipToGeometry", file: "window-rules.kdl", block: "window-rule", key: "clip-to-geometry", type: "bool", label: Lang.tr("nset.clipToGeometry"), desc: Lang.tr("nset.clipToGeometry.d"), section: "decor" },

    // input → kb
    { id: "xkbLayout", file: "input.kdl", block: "input/keyboard/xkb", key: "layout", type: "string", label: Lang.tr("nset.xkbLayout"), subtitle: "layout", section: "kb" },
    { id: "numlock", file: "input.kdl", block: "input/keyboard", key: "numlock", type: "bool", special: "flag", label: Lang.tr("nset.numlock"), section: "kb" },
    { id: "xkbSwitchOptions", file: "input.kdl", block: "input/keyboard/xkb", key: "options", type: "string", label: Lang.tr("nset.xkbSwitchOptions"), subtitle: "options", section: "kb" },
    { id: "keyboardRepeatDelay", file: "input.kdl", block: "input/keyboard", key: "repeat-delay", type: "int", min: 150, max: 1200, step: 25, default: 600, label: Lang.tr("nset.keyboardRepeatDelay"), subtitle: "ms", section: "kb" },
    { id: "keyboardRepeatRate", file: "input.kdl", block: "input/keyboard", key: "repeat-rate", type: "int", min: 1, max: 60, step: 1, default: 25, label: Lang.tr("nset.keyboardRepeatRate"), subtitle: "teclas/s", section: "kb" },
    { id: "keyboardTrackLayout", file: "input.kdl", block: "input/keyboard", key: "track-layout", type: "enum", options: ["global", "window"],
      labels: [Lang.tr("nset.keyboardTrackLayout.o0"), Lang.tr("nset.keyboardTrackLayout.o1")], default: "global", label: Lang.tr("nset.keyboardTrackLayout"), desc: Lang.tr("nset.keyboardTrackLayout.d"), section: "kb" },

    // input → touchpad
    { id: "tap", file: "input.kdl", block: "input/touchpad", key: "tap", type: "bool", special: "flag", label: Lang.tr("nset.tap"), section: "touchpad" },
    { id: "tapButtonMap", file: "input.kdl", block: "input/touchpad", key: "tap-button-map", type: "enum", options: ["left-right-middle", "left-middle-right"],
      labels: [Lang.tr("nset.tapButtonMap.o0"), Lang.tr("nset.tapButtonMap.o1")], label: Lang.tr("nset.tapButtonMap"), section: "touchpad" },
    { id: "drag", file: "input.kdl", block: "input/touchpad", key: "drag", type: "bool", label: Lang.tr("nset.drag"), section: "touchpad" },
    { id: "dragLock", file: "input.kdl", block: "input/touchpad", key: "drag-lock", type: "bool", special: "flag", label: Lang.tr("nset.dragLock"), section: "touchpad" },
    { id: "scrollMethod", file: "input.kdl", block: "input/touchpad", key: "scroll-method", type: "enum", options: ["two-finger", "edge", "on-button-down"],
      labels: [Lang.tr("nset.scrollMethod.o0"), Lang.tr("nset.scrollMethod.o1"), Lang.tr("nset.scrollMethod.o2")], label: Lang.tr("nset.scrollMethod"), section: "touchpad" },
    { id: "scrollFactor", file: "input.kdl", block: "input/touchpad", key: "scroll-factor", type: "float", min: 0.1, max: 3.0, step: 0.05, label: Lang.tr("nset.scrollFactor"), section: "touchpad" },
    { id: "naturalScroll", file: "input.kdl", block: "input/touchpad", key: "natural-scroll", type: "bool", special: "flag", label: Lang.tr("nset.naturalScroll"), section: "touchpad" },
    { id: "accelSpeed", file: "input.kdl", block: "input/touchpad", key: "accel-speed", type: "float", min: -1, max: 1, step: 0.05, label: Lang.tr("nset.accelSpeed"), section: "touchpad" },
    { id: "accelProfile", file: "input.kdl", block: "input/touchpad", key: "accel-profile", type: "enum", options: ["adaptive", "flat"],
      labels: [Lang.tr("nset.accelProfile.o0"), Lang.tr("nset.accelProfile.o1")], label: Lang.tr("nset.accelProfile"), section: "touchpad" },
    { id: "dwt", file: "input.kdl", block: "input/touchpad", key: "dwt", type: "bool", special: "flag", label: Lang.tr("nset.dwt"), desc: Lang.tr("nset.dwt.d"), section: "touchpad" },
    { id: "dwtp", file: "input.kdl", block: "input/touchpad", key: "dwtp", type: "bool", special: "flag", label: Lang.tr("nset.dwtp"), desc: Lang.tr("nset.dwtp.d"), section: "touchpad" },
    { id: "clickMethod", file: "input.kdl", block: "input/touchpad", key: "click-method", type: "enum", options: ["none", "clickfinger", "left", "right", "middle"],
      labels: [Lang.tr("nset.clickMethod.o0"), Lang.tr("nset.clickMethod.o1"), Lang.tr("nset.clickMethod.o2"), Lang.tr("nset.clickMethod.o3"), Lang.tr("nset.clickMethod.o4")], label: Lang.tr("nset.clickMethod"), section: "touchpad" },
    { id: "disabledOnExternalMouse", file: "input.kdl", block: "input/touchpad", key: "disabled-on-external-mouse", type: "bool", special: "flag", invert: true, label: Lang.tr("nset.disabledOnExternalMouse"), desc: Lang.tr("nset.disabledOnExternalMouse.d"), section: "touchpad" },

    // Ratón externo. El bloque `mouse {}` ya existe en input.kdl, pero estaba
    // vacío: sus ajustes son reales y niri los pasa a libinput.
    { id: "mouseNaturalScroll", file: "input.kdl", block: "input/mouse", key: "natural-scroll", type: "bool", special: "flag", label: Lang.tr("nset.mouseNaturalScroll"), section: "mouse" },
    { id: "mouseAccelSpeed", file: "input.kdl", block: "input/mouse", key: "accel-speed", type: "float", min: -1, max: 1, step: 0.05, default: 0, label: Lang.tr("nset.mouseAccelSpeed"), section: "mouse" },
    { id: "mouseAccelProfile", file: "input.kdl", block: "input/mouse", key: "accel-profile", type: "enum", options: ["adaptive", "flat"],
      labels: [Lang.tr("nset.mouseAccelProfile.o0"), Lang.tr("nset.mouseAccelProfile.o1")], default: "adaptive", label: Lang.tr("nset.mouseAccelProfile"), section: "mouse" },
    { id: "mouseScrollFactor", file: "input.kdl", block: "input/mouse", key: "scroll-factor", type: "float", min: 0.1, max: 3, step: 0.05, default: 1, label: Lang.tr("nset.mouseScrollFactor"), section: "mouse" },
    { id: "mouseLeftHanded", file: "input.kdl", block: "input/mouse", key: "left-handed", type: "bool", special: "flag", label: Lang.tr("nset.mouseLeftHanded"), section: "mouse" },
    { id: "mouseMiddleEmulation", file: "input.kdl", block: "input/mouse", key: "middle-emulation", type: "bool", special: "flag", label: Lang.tr("nset.mouseMiddleEmulation"), desc: Lang.tr("nset.mouseMiddleEmulation.d"), section: "mouse" },
    { id: "mouseScrollMethod", file: "input.kdl", block: "input/mouse", key: "scroll-method", type: "enum", options: ["no-scroll", "on-button-down"],
      labels: [Lang.tr("nset.mouseScrollMethod.o0"), Lang.tr("nset.mouseScrollMethod.o1")], default: "no-scroll", label: Lang.tr("nset.mouseScrollMethod"), section: "mouse" },

    // Foco, puntero y esquinas activas. Van en la MISMA sección porque los tres
    // responden a la misma pregunta —por dónde entra el foco y a dónde salta— y
    // antes las esquinas activas tenían sección propia con un solo interruptor
    // dentro, que es justo la categoría de un ajuste que se ha querido quitar.
    // `off` desactiva las esquinas activas; el panel lo presenta en positivo.
    { id: "focusFollowsMouse", file: "input.kdl", block: "input", key: "focus-follows-mouse", type: "bool", special: "flag", default: false, label: Lang.tr("nset.focusFollowsMouse"), desc: Lang.tr("nset.focusFollowsMouse.d"), section: "navigation" },
    { id: "warpMouseToFocus", file: "input.kdl", block: "input", key: "warp-mouse-to-focus", type: "bool", special: "flag", default: false, label: Lang.tr("nset.warpMouseToFocus"), desc: Lang.tr("nset.warpMouseToFocus.d"), section: "navigation" },
    { id: "workspaceAutoBackAndForth", file: "input.kdl", block: "input", key: "workspace-auto-back-and-forth", type: "bool", special: "flag", default: false, label: Lang.tr("nset.workspaceAutoBackAndForth"), desc: Lang.tr("nset.workspaceAutoBackAndForth.d"), section: "navigation" },
    { id: "hotCornersEnabled", file: "input.kdl", block: "gestures/hot-corners", key: "off", type: "bool", special: "flag", invert: true, label: Lang.tr("nset.hotCornersEnabled"), desc: Lang.tr("nset.hotCornersEnabled.d"), section: "navigation" },

    // Aspecto del cursor que dibuja niri. Estaba aparte de la aceleración del
    // ratón, en una sección «Cursor» de dos ajustes; ahora comparte sección con
    // el ratón, que es con quien se consulta: los dos son «cómo responde el
    // puntero», uno en su forma y otro en su movimiento.
    { id: "cursorTheme", file: "cursor.kdl", block: "cursor", key: "xcursor-theme", type: "enum", optionsFrom: "cursores", label: Lang.tr("nset.cursorTheme"), desc: Lang.tr("nset.cursorTheme.d"), section: "mouse" },
    { id: "cursorSize", file: "cursor.kdl", block: "cursor", key: "xcursor-size", type: "int", min: 16, max: 128, step: 1, label: Lang.tr("nset.cursorSize"), subtitle: "px", section: "mouse" },

    // anim → windows
    //
    // Las curvas salen de las CINCO que dice el propio niri en su binario:
    // "Niri only supports five animation curves: `ease-out-quad`, `ease-out-cubic`,
    // `ease-out-expo`, `linear` and `cubic-bezier`". Antes la lista ofrecía
    // `ease-out`, `ease-in-out` y `ease-out-back`, que no existen: se elegían,
    // el panel las escribía, niri las aceptaba SIN AVISAR y no pasaba nada.
    // Ese era un "no funciona" silencioso. `cubic-bezier` se queda fuera a
    // propósito: son cuatro números y no cabe en un desplegable de texto.
    { id: "animationsOff", file: "animations.kdl", block: "animations", key: "off", type: "bool", special: "flag", invert: true, label: Lang.tr("nset.animationsOff"), desc: Lang.tr("nset.animationsOff.d"), section: "fx" },
    { id: "winOpenDuration", file: "animations.kdl", block: "animations/window-open", key: "duration-ms", type: "int", min: 50, max: 3000, step: 50, label: Lang.tr("nset.winOpenDuration"), subtitle: "ms", section: "fx" },
    { id: "winOpenCurve", file: "animations.kdl", block: "animations/window-open", key: "curve", type: "enum", options: ["ease-out-cubic", "ease-out-quad", "ease-out-expo", "linear"],
      labels: [Lang.tr("nset.winOpenCurve.o0"), Lang.tr("nset.winOpenCurve.o1"), Lang.tr("nset.winOpenCurve.o2"), Lang.tr("nset.winOpenCurve.o3")], label: Lang.tr("nset.winOpenCurve"), section: "fx" },
    { id: "winCloseDuration", file: "animations.kdl", block: "animations/window-close", key: "duration-ms", type: "int", min: 50, max: 3000, step: 50, label: Lang.tr("nset.winCloseDuration"), subtitle: "ms", section: "fx" },
    { id: "winCloseCurve", file: "animations.kdl", block: "animations/window-close", key: "curve", type: "enum", options: ["ease-out-cubic", "ease-out-quad", "ease-out-expo", "linear"],
      labels: [Lang.tr("nset.winCloseCurve.o0"), Lang.tr("nset.winCloseCurve.o1"), Lang.tr("nset.winCloseCurve.o2"), Lang.tr("nset.winCloseCurve.o3")], label: Lang.tr("nset.winCloseCurve"), section: "fx" },

    // startup → blur
    { id: "blurPasses", file: "startup.kdl", block: "blur", key: "passes", type: "int", min: 0, max: 6, step: 1, label: Lang.tr("nset.blurPasses"), section: "decor" },
    { id: "blurOffset", file: "startup.kdl", block: "blur", key: "offset", type: "float", min: 0, max: 20, step: 0.5, label: Lang.tr("nset.blurOffset"), section: "decor" },
    { id: "blurNoise", file: "startup.kdl", block: "blur", key: "noise", type: "float", min: 0, max: 0.3, step: 0.01, label: Lang.tr("nset.blurNoise"), section: "decor" },
    { id: "blurSaturation", file: "startup.kdl", block: "blur", key: "saturation", type: "float", min: 0, max: 2, step: 0.05, label: Lang.tr("nset.blurSaturation"), section: "decor" },

    // startup → arranque y capturas
    //
    // Los dos ajustes de startup.kdl que no son el desenfoque: si el overlay de
    // atajos de niri sale o no al arrancar, y dónde guarda niri sus capturas
    // NATIVAS. Van juntos porque el archivo los agrupa así —su propia cabecera
    // dice «INICIO Y MISCELÁNEO: programas al iniciar, rutas de capturas y
    // overlay de atajos»— y porque así la ruta de capturas deja de estar sola en
    // una sección de un único ajuste.
    { id: "hotkeyOverlaySkip", file: "startup.kdl", block: "hotkey-overlay", key: "skip-at-startup", type: "bool", special: "flag", label: Lang.tr("nset.hotkeyOverlaySkip"), desc: Lang.tr("nset.hotkeyOverlaySkip.d"), section: "niri-startup" },
    // Monitor principal (output). El nombre del output se detecta al cargar;
    // si no existe el bloque en local.kdl, hay que descomentarlo primero.
    { id: "outputScale", file: "local.kdl", block: "output", key: "scale", type: "float", min: 0.5, max: 4.0, step: 0.25, default: 1.0, label: "Escala del monitor", subtitle: "×", section: "niri-monitors" },
    { id: "outputVrr", file: "local.kdl", block: "output", key: "vrr", type: "bool", special: "flag", label: "VRR (variable refresh rate)", desc: "Activa el refresco variable si el monitor lo soporta.", section: "niri-monitors" },
    { id: "outputMode", file: "local.kdl", block: "output", key: "mode", type: "string", label: "Modo del monitor", desc: "Resolución y refresco, ej. 1920x1080@144.0", subtitle: "WxH@Hz", section: "niri-monitors" },
    { id: "outputPosition", file: "local.kdl", block: "output", key: "position", type: "string", label: "Posición del monitor", desc: "Coordenadas en el espacio global, ej. x=0 y=0", subtitle: "x,y", section: "niri-monitors" },
    { id: "outputTransform", file: "local.kdl", block: "output", key: "transform", type: "enum", options: ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"],
      labels: ["Normal", "90°", "180°", "270°", "Volteado", "Volteado 90°", "Volteado 180°", "Volteado 270°"], label: "Transformación", section: "niri-monitors" },
    { id: "screenshotPath", file: "startup.kdl", block: "_", key: "screenshot-path", type: "string", picker: "dir", label: Lang.tr("nset.screenshotPath"), desc: Lang.tr("nset.screenshotPath.d"), section: "niri-startup" }
  ]

  // ---------------------------------------------------------------------------
  // Modelo de navegación: categorías expandibles con icono y secciones (icono).
  // Los settings de cada sección se resuelven al construir (`buildNav`).
  // ---------------------------------------------------------------------------
  property var nav: []

  // Antes eran cuatro categorías ("Layout y ventanas", "Entrada", "Animaciones",
  // "Arranque") y el panel las aplanaba. El aplanado era lo que fallaba: al
  // del usuario "Gaps y columnas" y "Anillo de foco" salían como dos secciones
  // iguales cuando la segunda es un solo ajuste, "Capturas" colgaba de
  // "Arranque" solo porque comparte archivo con "Desenfoque", y "Desenfoque y
  // carpeta de capturas" es una coincidencia de archivo, no un concepto.
  //
  // Ahora este catálogo son ocho secciones por tarea —Distribución, Bordes de
  // ventana, Animación, Teclado, Touchpad, Ratón y puntero, Foco y navegación y
  // Arranque—, cada una con su icono y su descripción. Las que tenían un solo
  // ajuste se juntaron con quien compartía tema: las esquinas activas con la
  // navegación, el puntero con el ratón y las capturas nativas de niri con el
  // arranque, que es donde vive `screenshot-path`.
  //
  // En qué apartado se pinta cada sección NO se dice aquí: lo decide
  // `ConfigPanel.grupos`, la única lista que reparte las secciones de los dos
  // catálogos por TAREA y por orden. Este catálogo solo aporta la sección —su
  // título, su icono y su descripción— y una sección que `grupos` no liste
  // simplemente no se ve en el panel.
  //
  // Que el apartado no sea el mundo es la clave de todo: un apartado como
  // «Apariencia» junta la paleta de la shell con el marco y la animación de
  // niri, y preguntarle las filas al catálogo equivocado —una sección de
  // input.kdl a la shell, o al revés— daría una página en blanco sin aviso.
  //
  // ── La regla que decide la sección ────────────────────────────────────────
  //
  //   niri      lo que decide el COMPOSITOR: cómo se colocan, se ven y se abren
  //             las ventanas, y qué pasa en los bordes del escritorio. Los
  //             cuatro archivos que niri recarga solo.
  //
  // Esa regla es la que ordena las secciones EN ESTE CATÁLOGO. El apartado donde
  // luego caiga cada una en la barra lateral puede ser otro —«Bordes de ventana»
  // vive en «Apariencia», no en «Escritorio»— y no pasa nada: el panel no pide a
  // la sección que explique de dónde viene, le pregunta al mundo que la guarda.
  // ══════════════════════════════════════════════════════════════════════════
  // POR QUÉ AQUÍ YA NO HAY `sub`
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Antes cada sección llevaba un subtítulo —«Ventanas», «Dispositivos»,
  // «Escritorio»— que pintaba un encabezado en la barra lateral. Y esos mismos
  // títulos eran, palabra por palabra, los de los apartados: la barra decía
  // «niri» con un rótulo «Ventanas» dentro, la de al lado decía «Shell» con un
  // rótulo «Apariencia», y además niri tenía una SECCIÓN llamada «Apariencia».
  // Tres cosas con el mismo nombre y ninguna significando lo mismo.
  //
  // El problema de fondo era otro: los apartados se cortaban por ORIGEN —niri
  // aquí, la shell allá— y el origen no le dice nada a quien está buscando.
  // Alguien que quiere cambiar el aspecto le da igual si el ajuste vive en un
  // `.kdl` o en un JSON. Ahora los apartados son por TAREA, y el subtítulo sobra:
  // son dos niveles diciendo lo mismo.
  //
  // El reparto de secciones en apartados NO se decide aquí: está en
  // `ConfigPanel.grupos`, que es la única lista que dice qué apartados hay, qué
  // secciones lleva cada uno y en qué orden. Aquí solo lo de cada sección: su
  // nombre, su icono y su descripción.
  property var navMeta: [
    { id: "windows", title: "niri", icon: "app-window",
      subtitle: Lang.tr("sec.niriSub"), open: true, sections: [
      { id: "layout",   title: Lang.tr("sec.layout.t"), icon: "columns",  desc: Lang.tr("sec.layout.d") },
      // Se llama «Bordes de ventana» y no «Apariencia» porque ahora hay un
      // apartado con ese nombre, y un apartado y una sección que se llaman igual
      // obligan a tener que decidir cuál de los dos se está leyendo.
      { id: "decor",    title: Lang.tr("sec.decor.t"), icon: "stack",    desc: Lang.tr("sec.decor.d") },
      { id: "fx",       title: Lang.tr("sec.fx.t"), icon: "sparkle",  desc: Lang.tr("sec.fx.d") },
      { id: "kb",       title: Lang.tr("sec.kb.t"), icon: "keyboard", desc: Lang.tr("sec.kb.d") },
      { id: "touchpad", title: Lang.tr("sec.touchpad.t"), icon: "hand",     desc: Lang.tr("sec.touchpad.d") },
      { id: "mouse",    title: Lang.tr("sec.mouse.t"), icon: "mouse",    desc: Lang.tr("sec.mouse.d") },
      { id: "navigation", title: Lang.tr("sec.navigation.t"), icon: "arrows-out", desc: Lang.tr("sec.navigation.d") },
      { id: "niri-monitors", title: Lang.tr("sec.monitors.t"), icon: "monitor", desc: Lang.tr("sec.monitors.d") },
      { id: "niri-startup", title: Lang.tr("sec.startup.t"), icon: "gear", desc: Lang.tr("sec.startup.d") }
    ]}
  ]

  function buildNav(): void {
    var nav = []
    for (var c = 0; c < root.navMeta.length; c++) {
      var meta = root.navMeta[c]
      var sections = []
      for (var s = 0; s < meta.sections.length; s++) {
        var sm = meta.sections[s]
        var set = []
        for (var i = 0; i < root.defs.length; i++)
          if (root.defs[i].section === sm.id) set.push(root.defs[i].id)
        // Antes también se arrastraba aquí un `nav` que decidía en qué apartado caía
        // cada sección. Ya no: el reparto está en `ConfigPanel.grupos`, que es la
        // única lista que lo dice, y dejarlo aquí era tener la misma decisión en
        // dos sitios —con un comentario que además juraba que este era el que
        // mandaba— y que se desincronizasen sin que nadie se enterase.
        sections.push({ id: sm.id, title: sm.title, icon: sm.icon,
                         sub: sm.sub ? sm.sub : "",
                         desc: sm.desc ? sm.desc : meta.subtitle, settings: set })
      }
      nav.push({
        id: meta.id, title: meta.title, icon: meta.icon,
        subtitle: meta.subtitle, open: meta.open, sections: sections
      })
    }
    root.nav = nav
  }

  // Sección por id (para la cabecera de la derecha).
  function sectionById(id: string): var {
    for (var c = 0; c < root.nav.length; c++) {
      var secs = root.nav[c].sections
      for (var s = 0; s < secs.length; s++)
        if (secs[s].id === id) return secs[s]
    }
    return null
  }

  // Ids de los ajustes de una sección. La navegación guarda la lista ya
  // resuelta en `section.settings`, pero el panel la pide por id y a veces sin
  // haber pasado por el nav (la búsqueda, la foto de valores), así que se
  // recalcula aquí desde `defs` en vez de depender de ese orden de arranque.
  function sectionSettings(id: string): var {
    var out = []
    for (var i = 0; i < root.defs.length; i++)
      if (root.defs[i].section === id) out.push(root.defs[i].id)
    return out
  }

  // Id de la primera sección del nav, para tener siempre un destino al que
  // volver: la página de contenido arranca en un id escrito a mano, así que si
  // ese id no existe (o se queda sin ajustes al recargar el .kdl) hace falta
  // algo a lo que saltar sin tener que acertar el dedo en la barra lateral.
  function firstSectionId(): string {
    for (var c = 0; c < root.nav.length; c++) {
      if (root.nav[c].sections.length > 0) return root.nav[c].sections[0].id
    }
    return ""
  }

  // Índice id → definición. La misma razón que en `ShellConfig.defsById`: esta
  // función la llama cada fila y la llaman por dentro los bucles de
  // ConfigPanel, así que un recorrido lineal de las 60 definiciones por llamada
  // se nota. Se rehace solo cuando cambia `defs` (al cambiar el idioma) y se
  // queda con la primera definición de cada id, como el recorrido de antes.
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

  // ── Valor tipado para un id (tomando el default si falta) ────────────────
  function valueOf(id: string): var {
    var d = root.defById(id)
    if (!d) return null
    if (root.values[id] !== undefined) return root.values[id]
    return root._default(d)
  }

  function _default(d: var): var {
    // Los ajustes ausentes no siempre arrancan en el mínimo del control:
    // niri tiene valores predeterminados propios (p. ej. repetición 600 ms / 25
    // teclas por segundo). Si una definición los conoce, la fila debe mostrar
    // ese valor, no inventar el mínimo.
    if (d.default !== undefined) return d.default
    switch (d.type) {
    case "bool": return false
    case "int":
    case "float": return d.min !== undefined ? d.min : 0
    default: return ""
    }
  }

  // ¿Existe la clave realmente en el archivo?
  function isFound(id: string): bool {
    var d = root.defById(id)
    if (!d || root.found[id] === undefined) return false
    return root.found[id] === true
  }

  function rawOf(id: string): var {
    return root.raw[id]
  }

  // ---------------------------------------------------------------------------
  // Cambiar un valor
  // ---------------------------------------------------------------------------
  function setValue(id: string, v: var): void {
    var d = root.defById(id)
    if (!d) return
    // Validación en la frontera de escritura.
    if (d.type === "int" || d.type === "float") {
      var n = Number(v)
      if (!isFinite(n)) return
      if (d.min !== undefined && n < d.min) return
      if (d.max !== undefined && n > d.max) return
    }
    if (d.type === "enum" && d.options !== undefined) {
      if (d.options.indexOf(String(v)) < 0) return
    }

    var token = root._token(d, v)
    if (token === null) return

    // Caso especial offset-y: la clave es `offset x=0 y=6`; reconstruye la
    // línea entera conservando el x actual para que el script genérico la
    // sustituya sin romperla.
    if (d.special === "offset-y") {
      var xm = String(root.raw[id] || "x=0").match(/x=(-?\d+)/)
      token = "x=" + (xm ? xm[1] : "0") + " y=" + String(Math.round(v))
    }

    // Optimista: la UI se repinta al instante, que es lo que hace que el
    // deslizador responda sin esperar al disco.
    var typed = root._typed(d, v)
    root.values[id] = typed
    root.found[id] = true
    root.valuesReloaded()

    // Y a la cola. La clave se guarda con su token YA calculado para que dos
    // cambios seguidos de la MISMA clave no se pisen al recomputar.
    root.lastError = ""
    // Que escribe el panel, para qué es. Mira `externalChange`. Se guarda el
    // valor tipado (no el token crudo) para comparar en el mismo espacio que
    // el dump al detectar cambios externos.
    root._selfWrote[id] = root._typed(d, v)
    root._pending = Object.assign({}, root._pending, { [id]: token })
    root._pump()
  }

  // Saca el siguiente trabajo de la cola. No hace nada si ya hay una escritura
  // en curso: por eso los cambios se APILAN en vez de correr en paralelo.
  function _pump(): void {
    if (root._writing) return
    var ids = Object.keys(root._pending)
    if (ids.length === 0) return

    var id = ids[0]
    var token = root._pending[id]
    var rest = Object.assign({}, root._pending)
    delete rest[id]
    root._pending = rest

    var d = root.defById(id)
    if (!d) { root._pump(); return }

    root._writing = true
    // La lista se arma en una variable y se registra ANTES de asignarla: si
    // `command` se trunca al convertir a QStringList, `lastCmd` dice con qué
    // valores se intentó de verdad.
    var cmd = [
      "python3", root.setScript, root.niriDir, d.file, d.block, d.key, token
    ]
    root.lastCmd = cmd.join(" | ")
    // `command` y NO `arguments`: en Quickshell 0.3.1 Process solo expone
    // `command` (QStringList) y `running`. Poner `arguments` no da error de
    // sintaxis —QML acepta la propiedad a ciegas en un objeto de C++— pero no
    // existe, así que el proceso se lanzaba SIN NADA y no escribía nada: el
    // panel se quedaba con el valor optimista y la config sin tocar.
    writeProc.command = cmd
    writeProc.running = true
  }

  function reload(): void {
    root._seq++
    dumpProc.running = true
  }

  // ¿Es verdad este valor? NECESARIO y no un `!!v`.
  //
  // En JavaScript la cadena "false" es VERDADERA (todo lo que no sea "", 0, NaN
  // o null lo es), así que `!!"false"` da `true`. Como el IPC entrega los
  // valores como TEXTO (`ipc call panel setValue borderOn false`), un simple
  // `v ? "true" : "false"` escribía SIEMPRE `true` en el .kdl: apagar un
  // interruptor lo encendía. De ahí el "funciona al revés" — y era el bug más
  // grave de los que había, porque el archivo acababa en el estado contrario
  // al pedido y no solo se veía mal.
  function _boolOf(v: var): bool {
    if (typeof v === "string") {
      var t = v.trim().toLowerCase()
      return t === "true" || t === "1" || t === "on" || t === "yes"
    }
    return !!v
  }

  // token crudo para niri-set.py
  function _token(d: var, v: var): var {
    switch (d.type) {
    case "bool":
      if (d.special === "offset-y") break
      // Muchos ajustes de niri son flags de KDL sin valor (`natural-scroll`,
      // `numlock`, `focus-follows-mouse`). El token vacío hace que niri-set los
      // escriba como `clave` y no como `clave true`, que es sintaxis inválida.
      if (d.special === "flag") return root._boolOf(v) ? "" : "false"
      return root._boolOf(v) ? "true" : "false"
    case "int": return String(Math.round(Number(v)))
    case "float": return String(Number(v))
    case "string":
    case "enum":
    case "color": return root._quote(String(v))
    default: return String(v)
    }
  }

  function _quote(s: string): string {
    // Escapado KDL seguro: barras invertidas, comillas y controles. Evita que
    // un valor cierre la cadena y altere la línea escrita en el .kdl.
    var t = String(s)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\n/g, "\\n")
      .replace(/\r/g, "\\r")
      .replace(/\t/g, "\\t")
    return '"' + t + '"'
  }

  // Misma razón que en `_boolOf`: un bool llega como texto desde el IPC y
  // `!!v` lo daba siempre por activo, así que la fila se pintaba encendida con
  // el ajuste apagado.
  function _typed(d: var, v: var): var {
    switch (d.type) {
    case "bool": return root._boolOf(v)
    case "int": return Math.round(Number(v))
    case "float": return Number(v)
    default: return String(v)
    }
  }

  readonly property string dumpScript: Quickshell.shellPath("scripts/niri-dump.py")
  readonly property string setScript: Quickshell.shellPath("scripts/niri-set.py")

  // Lectura del dump
  // Escritura SERIALIZADA. Es un `Process` y no `execDetached` a propósito: hace
  // falta su `onExited` para saber cuándo termina y sacar el siguiente trabajo de
  // la cola. Con execDetached no había forma de saberlo, y por eso dos
  // escrituras corrían a la vez.
  Process {
    id: writeProc

    // stderr se recoge porque el script AVISA y sale con código 1 cuando no
    // encuentra la clave o el bloque. Antes eso se perdía (execDetached lo
    // tiraba a /dev/null) y el panel se quedaba enseñando el valor optimista, que
    // es el peor de los casos: el interruptor queda diciendo "encendido"
    // y la config no cambio.
    stderr: StdioCollector {
      id: writeErr
      // `onStreamFinished` NO lleva parámetro en Quickshell 0.3.1: hay que leer
      // `this.text`. El manejador recibía antes `(txt) =>`, que llegaba
      // `undefined`, así que `String(undefined || "")` era "" y el error se
      // perdía siempre. Es decir: `niri-set.py` avisaba por stderr ("bloque no
      // encontrado", "clave no encontrada") y el panel se quedaba mudo, con la
      // fila enseñando el valor optimista y sin el aviso rojo. Lo que hacía
      // falta para creer que el ajuste estaba roto.
      onStreamFinished: {
        var t = String(this.text === undefined || this.text === null ? "" : this.text).trim()
        if (t !== "") {
          root.lastError = t
          root.writeFailed(t)
        }
      }
    }

    onExited: (code, status) => {
      root._writing = false
      // Esta recarga es del panel, no de una edicion a mano. Se marca como
      // interna ANTES del `reload()` de abajo, que es el que confirma los
      // cambios del panel y por tanto no debe mover la foto de valores: si la
      // moviera, la flecha de vuelta dejaria de poder deshacer lo que acabas de
      // cambiar, que es justo lo unico para lo que sirve.
      root._external = false
      // Si el script falló, el valor optimista es mentira: se vuelve a leer el
      // archivo para que la fila enseñe lo que hay de verdad y el usuario vea
      // que el cambio no se aplicó, en vez de creer que sí.
      if (code !== 0) {
        root.reload()
      }
      root._pump()
      // Cola vacía: una sola recarga de niri y una lectura autoritativa. Antes
      // había una `niri msg action load-config-file` POR CAMBIO, con lo que
      // arrastrar un deslizador recargaba la config del compositor quince veces.
      if (Object.keys(root._pending).length === 0) {
        Quickshell.execDetached(["niri", "msg", "action", "load-config-file"])
        root.reload()
      }
    }
  }

  Process {
    id: dumpProc
    command: ["python3", root.dumpScript, root.niriDir]

    stdout: StdioCollector {
      onStreamFinished: root._applyDump(this.text)
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var t = (this.text || "").trim()
        if (t !== "") root.lastError = t
      }
    }
    onExited: function (code) {
      if (code !== 0 && !root.loaded) {
        root.lastError = root.lastError || ("niri-dump.py salió con código " + code)
        root.loaded = true
      }
    }
  }

  function _applyDump(raw: string): void {
    var obj
    try { obj = JSON.parse(raw) } catch (e) { return }
    // La bandera se lee y se levanta ANTES de empezar a colocar valores, que
    // disparan señales: si alguien%~reactiva al vuelo, ya está consumida.
    var eraExternal = root._external
    root._external = false
    var v = {}
    var f = {}
    var r = {}
    for (var i = 0; i < root.defs.length; i++) {
      var d = root.defs[i]
      var node = obj[d.file] && obj[d.file][d.block]
      var val = node && node[d.key]
      if (val !== undefined) {
        f[d.id] = true
        r[d.id] = val
        v[d.id] = root._fromRaw(d, val)
      } else {
        f[d.id] = false
        v[d.id] = root._default(d)
        r[d.id] = null
      }
    }
    root.values = v
    root.found = f
    root.raw = r
    root.loaded = true
    root.valuesReloaded()

    if (!eraExternal) return
    // Las claves que el panel no escribió, o en las que el archivo ya no dice
    // lo que el panel escribió. Solo esas son de alguien.
    var ajenas = []
    for (var i = 0; i < root.defs.length; i++) {
      var id = root.defs[i].id
      if (f[id] !== true) continue
      var mio = root._selfWrote[id]
      var d2 = root.defById(id)
      if (mio === undefined || String(root._fromRaw(d2, r[id])) !== String(mio)) ajenas.push(id)
    }
    if (ajenas.length > 0) root.externalChange(ajenas)
  }

  function _fromRaw(d: var, raw: var): var {
    if (d.special === "offset-y") {
      // `x=0 y=6` → devolver y
      var m = String(raw).match(/y=(-?\d+)/)
      return m ? parseInt(m[1], 10) : 0
    }
    switch (d.type) {
    case "bool": return (raw === true || raw === "true")
    case "int": return Math.floor(Number(raw))
    case "float": return Number(raw)
    default: return String(raw)
    }
  }

  Component.onCompleted: { root.buildNav(); root.reload() }

  // Vigilancia: si editan los archivos a mano, resincroniza.
  //
  // Con una escritura en curso o en cola, la recarga se SALTA. El `FileView`
  // salta en cuanto niri-set.py sustituye el archivo, y el volcado que le sigue
  // puede leer un archivo que aún va por la mitad de la cola: la fila enseñaría
  // un valor de dos cambios atrás, y ese valor viejo gana en pantalla. La
  // lectura que manda es la que se hace cuando la cola se vacía (en `onExited`),
  // así que hay exactamente una y es la buena.
  //
  // Fuera de una escritura sí recarga, y eso es lo que hace que una edición a
  // mano en un editor de texto aparezca en el panel.
  function _reloadUnlessBusy(): void {
    if (root._writing || Object.keys(root._pending).length > 0) return
    root._external = true
    root.reload()
  }

  FileView { path: root.niriDir + "/conf.d/layout.kdl";        watchChanges: true; onFileChanged: root._reloadUnlessBusy() }
  FileView { path: root.niriDir + "/conf.d/input.kdl";         watchChanges: true; onFileChanged: root._reloadUnlessBusy() }
  FileView { path: root.niriDir + "/conf.d/animations.kdl";    watchChanges: true; onFileChanged: root._reloadUnlessBusy() }
  FileView { path: root.niriDir + "/conf.d/startup.kdl";       watchChanges: true; onFileChanged: root._reloadUnlessBusy() }
  // El cursor vive en niri, pero GTK, gsettings y el cursor de X lo fijan por
  // su cuenta: cada vez que cambia cursor.kdl (desde el panel o a mano) se
  // copia a esos sitios (scripts/cursor-sync.py).
  Process {
    id: cursorSync
    command: ["python3", Quickshell.shellPath("scripts/cursor-sync.py")]
  }

  FileView {
    path: root.niriDir + "/conf.d/cursor.kdl"
    watchChanges: true
    onFileChanged: {
      root._reloadUnlessBusy()
      cursorSync.running = true
    }
  }
  FileView { path: root.niriDir + "/conf.d/window-rules.kdl";  watchChanges: true; onFileChanged: root._reloadUnlessBusy() }
}
