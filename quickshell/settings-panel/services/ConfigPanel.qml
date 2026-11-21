pragma Singleton

// `import Quickshell` NO es decorativo y no esta por los servicios: sin el,
// `Singleton` (el tipo raiz de este archivo) no se registra en esta build y el
// panel entero deja de cargar con "Type ConfigPanel unavailable -> Singleton is
// not a type". Es el mismo import que llevan Theme.qml y NiriConfig.qml, y por
// eso sus singletons si funcionan.
import Quickshell
import QtQuick

// SIN `import qs.services`: NiriConfig y ShellConfig están en este mismo
// directorio, y QML los ve implícitamente (por eso Theme.qml y NiriConfig.qml
// tampoco importan el módulo del que forman parte). Importarlo aquí además
// rompe: el módulo se importa a sí mismo y el panel deja de cargar con
// "Type NiriConfig unavailable → Type Panel unavailable → Singleton is not a
// type".

// Fachada del panel: junta los dos mundos en una sola lista navegable y pone en
// medio lo que ambos necesitan.
//
// POR QUÉ EXISTE, en vez de que el shell.qml pregunte a NiriConfig y a
// ShellConfig por separado: la barra lateral junta secciones de los dos
// catálogos en apartados cortados por TAREA, pero para la FILA da igual de
// dónde sale el ajuste. Si el dispatch se hiciera en el shell.qml, cada vista
// repetiría el "si la sección es de niri, NiriConfig.siNo, ShellConfig.siNo"
// y cualquier ajuste nuevo obligaría a tocar la navegación Y la fila.
//
// La FOTO DE LOS VALORES (baseline) es lo que hace posible el botón de
// restaurar. Se toma al cargar el panel y es la referencia contra la que se
// mide `isModified`, así que el botón deshace lo que se haya tocado en esta
// sesión. Para la shell podría usarse el `default*` de Settings.qml, pero se
// usa la foto igual para que el botón signifique lo mismo en los dos apartados
// —"vuelve a como estaba al abrir"— en vez de "vuelve al valor de fábrica",
// que en niri no existe: el valor de fábrica de una clave de niri es el que
// haya escrito en el .kdl, y ese es el estado actual, no un default.
Singleton {
  id: root

  // El apartado que se abre al abrir el panel. No un id forzado desde la
  // ventana: el sitio de entrada se decide en `grupos`, que es donde está la
  // lista, y este valor es simplemente el id del primero que se quiere abrir. Es
  // «Conectividad» porque es lo que se consulta ante todo cuando algo no
  // funciona.
  property string openGroup: "conectividad"

  // Búsqueda. Vacía = sin filtro. Con texto, el nav se reconstruye para dejar
  // solo las secciones que tienen alguna fila que case, y se dicen cuántas.
  property string query: ""
  // Modo avanzado: por defecto oculto, para no abrumar. Cuando está apagado
  // solo se muestran los ajustes "simples" (los que un usuario normal toca).
  property bool advancedMode: false
  // Secciones consideradas avanzadas (sus ajustes se ocultan en modo simple).
  //
  // OJO con las secciones de niri: NO van aquí. «Ventanas» y «Teclado» se
  // componen SOLO de secciones de niri (layout/decor/navigation y
  // kb/mouse/touchpad), así que ocultarlas dejaba esos dos apartados visibles en
  // la barra pero sin una sola sección dentro: se abría el galón y no aparecía
  // nada, y la página se quedaba en la sección anterior. El modo simple esconde
  // páginas secundarias de la shell, no los ajustes de escritorio de todos los
  // días; una fila suelta que sí sea avanzada puede marcarse con `advanced:
  // true` y `visibleDefs` la filtra.
  readonly property var advancedSections: ["shell-binds", "shell-power",
    "niri-startup", "fx", "shell-record", "shell-shots", "shell-panels"]
  property var collapsedGroups: ({})
  property var _undoStack: []
  property bool _undoing: false
  property var _redoStack: []
  property bool _redoing: false

  // Filtro "solo los que he cambiado". Nace de que ya existe el ↺ por fila: sin
  // este filtro, una sesión con doce ajustes tocados y cuarenta sin tocar obliga
  // a recorrer la sección entera para dar con los doce, que es justo cuando más
  // falta verlos juntos. Se combina con la búsqueda (ambos filtros se aplican).
  property bool onlyModified: false

  readonly property bool searching: root.query.trim().length > 0

  // Foto de los valores al abrir el panel (id → valor), para el botón ↺.
  property var baseline: ({})

  // ── Los apartados ───────────────────────────────────────────────────────
  //
  // Los apartados que hay —siete, en la lista de abajo—, cada uno con sus
  // secciones. El primero abierto por defecto, «Conectividad», porque es donde
  // se mira cuando algo no funciona.
  //
  // ── Por qué el apartado y el mundo son dos campos distintos ───────────────
  //
  // Son dos preguntas distintas y antes solo había una:
  //
  //   ¿en qué apartado se pinta?   → `nav`, lo dice la sección
  //   ¿de qué mundo sale el valor?  → `world`, lo dice la lista de la que salió
  //
  // Con dos apartados coincidían: todo lo de niri en «niri» y todo lo de la
  // shell en «Shell», así que bastaba con mirar el apartado. Al cortar por TAREA
  // dejan de coincidir —«Apariencia» junta los colores de la shell con el marco
  // y la animación de niri— y es el `world` de la sección el que dice a quién
  // se le pregunta en cada caso.
  //
  // Si se confundieran los dos campos, una sección de input.kdl preguntaría a la
  // shell por sus filas —y no saldría ninguna, en blanco y sin aviso—, o el pie
  // abriría el archivo equivocado. Por eso el campo del mundo se llama `world`
  // y no `group`: `group` era el nombre del apartado y ya no puede cumplir las
  // dos cosas.
  // ══════════════════════════════════════════════════════════════════════════
  // LOS APARTADOS
  // ══════════════════════════════════════════════════════════════════════════
  //
  // Aquí está toda la información de la barra lateral, y en un solo sitio: qué
  // apartados hay, con qué nombre y con qué icono, y qué secciones lleva cada
  // uno EN QUÉ ORDEN. Antes esto se repartía entre dos catálogos (el de niri y
  // el de la shell) y una lógica de tres cubos que decidía en cuál caía cada
  // sección. Con lo de dos mundos, añadir un apartado era tocar tres sitios y
  // acordarse de los tres.
  //
  // ══════════════════════════════════════════════════════════════════════════
  // POR TAREA, Y NO POR ORIGEN
  // ══════════════════════════════════════════════════════════════════════════
  //
  // El corte anterior era por archivo: todo lo de niri aquí, todo lo de la shell
  // allá. Eso describe el programa, no lo que uno quiere hacer, y quien no sabe
  // qué programa toca cada ajuste no tiene por dónde empezar. Alguien que
  // quiere cambiar el aspecto no puede saber que el borde de la ventana está en
  // un apartado y el color de la barra en otro, y es la misma pregunta.
  //
  // El orden de los apartados es el de la frecuencia con la que se buscan, y en
  // esa línea está el criterio de cada uno:
  //
   //   1. Conectividad — el apartado que se mira cuando algo NO FUNCIONA: cada
   //      tecnología tiene su sección y sus perfiles/configuración al lado.
  //   2. Apariencia — «quiero que esto se vea así». Lo que es aspecto en los dos
  //      mundos: los colores, la barra de arriba, los fondos, el marco de las
  //      ventanas y la animación.
  //   3. Escritorio — cómo se colocan las ventanas, por dónde se navega y con
  //      qué teclas. Antes «Ventanas» y «Atajos» eran dos apartados, pero los
  //      atajos son justo cómo se maneja lo de arriba: van juntos. Ya no está el
  //      aspecto, que está arriba.
  //   4. Dispositivos — lo que se conecta por cable o por Bluetooth: el teclado,
  //      el ratón y su puntero, y el touchpad.
  //   5. Herramientas — los paneles que se abren desde la píldora y lo que
  //      producen: lanzador, portapapeles, emojis, temporizador, grabación y
  //      capturas. Antes colgaban de «Sesión», que mezclaba herramientas con
  //      energía y las enterraba detrás del reloj.
  //   6. Avisos — lo que aparece solo: el aviso de volumen y luz, y las
  //      notificaciones.
  //   7. Sistema — energía, apagado, bloqueo, idioma y luz nocturna. Lo último
  //      porque es lo que menos se cambia y porque sus ajustes son comandos
  //      («qué hago al apagar»), no interruptores. Absorbe a «General», que con
  //      el idioma y la luz nocturna era un apartado de dos cosas.
  //
   // Una categoría con una sola sección abre directamente esa página, sin un
   // segundo nivel de navegación redundante. Las que sí tienen varias conservan
   // su lista de secciones bajo la cabecera.
  //
  // Cada sección solo se nombra UNA vez, en el catálogo del mundo suyo. Aquí van
  // por id, y si un id no aparece en la lista, su sección NO SE VE. Es
  // deliberado: prefiero un apartado que se quede sin una sección —que se nota
  // al mirarlo— a una sección que se esconda porque nadie listó. Como una
  // sección pertenece a un solo mundo, tampoco se puede fusionar una de la shell
  // con una de niri sin tocar ese reparto; no se hace.
  readonly property var grupos: [
    {
      id: "conectividad",
      title: Lang.tr("nav.conectividad"),
      icon: "broadcast",
      secciones: ["shell-wifi", "shell-bluetooth", "shell-wired"]
    },
    {
      id: "apariencia",
      title: Lang.tr("nav.apariencia"),
      icon: "palette",
      secciones: ["shell-themes", "shell-appearance", "shell-wallpapers"]
    },
    {
      id: "barra",
      title: Lang.tr("nav.barra"),
      icon: "pill",
      secciones: ["shell-island", "shell-panels"]
    },
    {
      id: "ventanas",
      title: Lang.tr("nav.ventanas"),
      icon: "app-window",
      secciones: ["layout", "decor", "fx", "navigation", "niri-monitors"]
    },
    {
      id: "teclado",
      title: Lang.tr("nav.teclado"),
      icon: "keyboard",
      secciones: ["kb", "mouse", "touchpad", "shell-binds"]
    },
    {
      id: "avisos",
      title: Lang.tr("nav.avisos"),
      icon: "bell",
      secciones: ["shell-sound", "shell-osd", "shell-alerts"]
    },
    {
      id: "herramientas",
      title: Lang.tr("nav.herramientas"),
      icon: "toolbox",
      secciones: ["shell-launcher", "shell-time", "shell-record", "shell-shots"]
    },
    {
      id: "sistema",
      title: Lang.tr("nav.sistema"),
      icon: "user-circle",
      secciones: ["general", "shell-power", "niri-startup"]
    }
  ]

  // Las secciones, resueltas: cada id de la lista de arriba se busca en los dos
  // catálogos y se copia tal cual, con su mundo y su archivo. El que manda es
  // el de arriba, así que el ORDEN es el de `grupos` y no el del catálogo.
  readonly property var groups: {
    var salida = []
    for (var g = 0; g < root.grupos.length; g++) {
      var grupo = root.grupos[g]
      var secciones = []
      for (var s = 0; s < grupo.secciones.length; s++) {
        var sec = root._seccionDe(grupo.secciones[s])
        if (sec !== null) secciones.push(sec)
      }
      salida.push({ id: grupo.id, title: grupo.title, icon: grupo.icon,
                    sections: secciones })
    }
    return salida
  }

  // Buscar una sección por id en los dos catálogos. Se sobrescriben los campos
  // que el apartado necesita y se dejan los de la sección, que son los que
  // sabe el catálogo: su título, su icono y su descripción.
  function _seccionDe(id: string): var {
    for (var c = 0; c < NiriConfig.nav.length; c++) {
      var cat = NiriConfig.nav[c]
      for (var s = 0; s < cat.sections.length; s++) {
        var sec = cat.sections[s]
        if (sec.id !== id) continue
        return {
          id: sec.id, title: sec.title, icon: sec.icon, sub: "",
          world: "niri", file: sec.file, desc: sec.desc ? sec.desc : cat.subtitle
        }
      }
    }
    for (var k = 0; k < ShellConfig.nav.length; k++) {
      var ss = ShellConfig.nav[k]
      if (ss.id !== id) continue
      // Sin `file`: las secciones de la shell no tienen un archivo detrás. Lo
      // dice `fileOf`, que devuelve "" para ellas, y la cabecera lo cuenta como
      // shell en vez de abrir un fichero que no existe.
      //
      // `world` sí lo puede traer la sección (hoy solo `shell-binds`, que es
      // "binds"): el resto de esta rama no lo pone y cae en "shell". Se respeta
      // aquí, en el único punto donde se lee el catálogo, para que el resto del
      // panel no tenga que saber que existe un tercer mundo.
      return {
        id: ss.id, title: ss.title, icon: ss.icon, sub: "",
        world: ss.world !== undefined ? ss.world : "shell", file: "", desc: ss.desc
      }
    }
    return null
  }

  // ── Búsqueda ────────────────────────────────────────────────────────────
  // Un ajuste casa si su etiqueta, su descripción, su UNIDAD o el nombre de su
  // sección contienen el texto. Se busca en las dos fuentes porque el usuario
  // no sabe (ni debería tener que saber) de qué mundo viene lo que busca. La
  // unidad está porque "px" es una búsqueda de lo más natural que hay en un
  // panel de medidas, y sin ella no encuentra los ajustes numéricos.
  function _matches(def: var, sectionTitle: string): bool {
    var q = root.query.trim().toLowerCase()
    if (q === "") return true
    if ((def.label || "").toLowerCase().indexOf(q) >= 0) return true
    if ((def.desc || "").toLowerCase().indexOf(q) >= 0) return true
    if ((def.subtitle || "").toLowerCase().indexOf(q) >= 0) return true
    if (def.id.toLowerCase().indexOf(q) >= 0) return true
    if (def.options && def.options.join(" ").toLowerCase().indexOf(q) >= 0) return true
    return sectionTitle.toLowerCase().indexOf(q) >= 0
  }

  // Secciones visibles: con búsqueda, solo las que tienen filas que casan; con
  // el filtro de cambiados, solo las que tienen alguno tocado. Los dos filtros
  // se aplican a la vez porque se combinan (buscar "color" entre lo que has
  // cambiado tiene todo el sentido del mundo).
  function visibleSections(groupId: string): var {
    var out = []
    for (var g = 0; g < root.groups.length; g++) {
      var grp = root.groups[g]
      if (grp.id !== groupId) continue
      for (var s = 0; s < grp.sections.length; s++) {
        var sec = grp.sections[s]
        if (!root.searching && !root.onlyModified) {
          // En modo simple se ocultan las secciones avanzadas para que no
          // aparezcan vacías (el botón "Mostrar avanzados" las reactiva).
          if (root.advancedMode || root.advancedSections.indexOf(sec.id) < 0)
            out.push(sec)
          continue
        }
        var ids = root.defsOf(sec.id)
        for (var i = 0; i < ids.length; i++) {
          var d = root.defById(ids[i])
          if (root.onlyModified && !root.isModified(ids[i])) continue
          if (root.searching && !root._matches(d, sec.title)) continue
          out.push(sec)
          break
        }
      }
    }
    return root._markBlocks(out)
  }

  // Marca qué sección es la PRIMERA de su bloque, para que la barra lateral
  // ponga el encabezado justo encima y no antes de cada una.
  //
  // Devuelve COPIAS, no los objetos de `groups`. Marcar el `sub` en el sitio
  // sería más corto, pero `groups` es un `readonly property var` que se
  // reconstruye en cada cambio de paleta, y un `first: true` pegado al objeto
  // se quedaría ahí para siempre: con una búsqueda activa se verían tres
  // encabezados seguidos donde solo tocaba uno. La copia cuesta un objeto por
  // sección y por eso no se nota.
  function _markBlocks(list: var): var {
    var out = []
    for (var i = 0; i < list.length; i++) {
      var sec = list[i]
      out.push({
        id: sec.id, title: sec.title, icon: sec.icon,
        sub: sec.sub ? sec.sub : "", first: (i === 0) || (sec.sub !== list[i - 1].sub),
        world: sec.world, file: sec.file, desc: sec.desc
      })
    }
    return out
  }

  // Filas visibles de una sección, con los dos filtros ya aplicados.
  function visibleDefs(sectionId: string): var {
    var sec = root.sectionById(sectionId)
    if (!sec) return []
    var ids = root.defsOf(sectionId)
    var out = []
    if (!root.searching && !root.onlyModified) {
      out = ids
    } else {
      for (var i = 0; i < ids.length; i++) {
        if (root.onlyModified && !root.isModified(ids[i])) continue
        if (root.searching && !root._matches(root.defById(ids[i]), sec.title)) continue
        out.push(ids[i])
      }
    }
    // Modo simple: ocultar ajustes avanzados (a menos que se busque, para
    // que sigan encontrándose por nombre).
    if (!root.advancedMode && !root.searching) {
      var filtered = []
      var advSec = root.advancedSections.indexOf(sectionId) >= 0
      for (var k = 0; k < out.length; k++) {
        var d = root.defById(out[k])
        if (advSec) continue
        if (d && d.advanced === true) continue
        filtered.push(out[k])
      }
      out = filtered
    }
    return out
  }

  function searchCount(sectionId: string): int { return root.visibleDefs(sectionId).length }

  // ══════════════════════════════════════════════════════════════════════════
  // LOS GRUPOS DE AJUSTES
  //
  // Un grupo es un conjunto de ajustes que de verdad van juntos, y se pinta
  // como UNA tarjeta con un título. Hay tres cosas distintas en la tabla y
  // conviene no confundirlas, porque antes estaban fundidas en una sola regla y
  // por eso la regla era falsa:
  //
  //   `members`  los ajustes que van juntos. Da la tarjeta.
  //   `slider`   si los miembros NUMÉRICOS llevan deslizador. Da el control.
  //   `link`     si además mover uno arrastra al otro con la misma proporción.
  //
  // ── Por qué `slider` es un distintivo del grupo y no de cada ajuste ──────
  //
  // «El borde de la ventana» es un grupo (encendido, grosor y tres colores) y
  // aun así su grosor NO lleva deslizador: es un entero de 0 a 8 y arrastrarlo
  // por cuatro píxeles no dice nada que no diga escribir el 2. Lo que decide no
  // es si los ajustes van juntos, sino si arrastrar ese número concreto es
  // útil. Con un distintivo único, meter el borde en un grupo le habría
  // regalado un deslizador que la regla de siempre dice que no debe tener.
  //
  // Lo que SÍ llevan deslizador son los grupos cuyos números son de continuo:
  // proporciones, tamaños que se comparan con la silueta de al lado, y
  // potencias de dos que no tienen un valor «natural» al que apuntar. Y son
  // exactamente los que están emparejados, que es lo que hace que arrastrar
  // signifique algo: mover el ancho viendo cómo se estira la altura al lado.
  //
  // ── Por qué antes de esta tabla todo numérico llevaba deslizador ─────────
  //
  // Con treinta ajustes numéricos, la página era treinta veces la misma
  // pregunta: una etiqueta, una pista fina y un número. Ninguna de esas treinta
  // decidía nada. En un grupo, el deslizador sí dice algo que el campo no dice:
  // que los valores se mueven juntos y que la forma que sale es la que pediste.
  // Ancho y alto de la misma pieza no son dos números, son una decisión con dos
  // frentes. Esa es la fila que merece el control grande.
  readonly property var clusters: ({
    "language": {
      title: Lang.tr("card.language"), icon: "globe", slider: false, link: false,
      desc: Lang.tr("card.language.d"),
      members: ["language", "nightIntensity"]
    },

    "bar-style": {
      title: Lang.tr("card.bar-style"), icon: "pill", slider: false, link: false,
      desc: Lang.tr("card.bar-style.d"),
      members: ["shellStyle", "extendedBarHeight"]
    },
    "island-behave": {
      title: Lang.tr("card.island-behave"), icon: "pill", slider: false, link: false,
      desc: Lang.tr("card.island-behave.d"),
      members: ["islandAutoHide", "islandOverCover", "islandStatusBubbles", "islandMediaBubbles", "islandWorkspaces", "islandWorkspacesDuration"]
    },
    "palette": {
      title: Lang.tr("card.palette"), icon: "palette", slider: false, link: false,
      desc: Lang.tr("card.palette.d"),
      members: ["background", "foreground", "accent", "muted"]
    },
    // ── La forma, la posición y los tamaños: forma ARRIBA, tamaños abajo ──
    // La forma (y el radio, su hermano: lo que decide la silueta) va ARRIBA,
    // arriba de los tamaños: el ajuste nuevo para cambiar la forma se pinta
    // antes que los que miden. Y los tamaños, abajo.
    "island-look": {
      title: Lang.tr("card.island-look"), icon: "pill", slider: false, link: false,
      desc: Lang.tr("card.island-look.d"),
      // Radio + formato de la hora: TODO es "cómo se ve".
      members: ["islandRadius", "clockFormat"]
    },
    // Posición y márgenes: dónde se pinta la isla y el hueco que deja abajo.
    "island-place": {
      title: Lang.tr("card.island-place"), icon: "pill", slider: false, link: false,
      desc: Lang.tr("card.island-place.d"),
      members: ["islandPositionX", "islandTopMargin", "islandBottomMargin"]
    },
    // Tamaños: pill reposo y OSD expandido, con sus deslizadores acoplados.
    "island-rest": {
      title: Lang.tr("card.island-rest"), icon: "pill", slider: true, link: true,
      desc: Lang.tr("card.island-rest.d"),
      members: ["islandCollapsedWidth", "islandCollapsedHeight"]
    },
    "island-open": {
      title: Lang.tr("card.island-open"), icon: "arrows-out", slider: true, link: true,
      desc: Lang.tr("card.island-open.d"),
      members: ["islandExpandedWidth", "islandExpandedHeight"]
    },
    "launcher": {
      title: Lang.tr("card.launcher"), icon: "squares-four", slider: true, link: true,
      desc: Lang.tr("card.launcher.d"),
      members: ["islandLauncherWidth", "islandLauncherHeight"]
    },
    "clipboard-panel": {
      title: Lang.tr("card.clipboard-panel"), icon: "copy", slider: true, link: true,
      desc: Lang.tr("card.clipboard-panel.d"),
      members: ["islandClipboardWidth", "islandClipboardHeight"]
    },
    "emoji-panel": {
      title: Lang.tr("card.emoji-panel"), icon: "smiley", slider: true, link: true,
      desc: Lang.tr("card.emoji-panel.d"),
      members: ["islandEmojiWidth", "islandEmojiHeight"]
    },
    "calc-panel": {
      title: Lang.tr("card.calc-panel"), icon: "calculator", slider: true, link: true,
      desc: Lang.tr("card.calc-panel.d"),
      members: ["islandCalcWidth", "islandCalcHeight"]
    },
    "notification-panel": {
      title: Lang.tr("card.notification-panel"), icon: "bell", slider: true, link: true,
      desc: Lang.tr("card.notification-panel.d"),
      members: ["islandNotificationWidth", "islandNotificationHeight"]
    },
    "power-panel": {
      title: Lang.tr("card.power-panel"), icon: "power", slider: true, link: true,
      desc: Lang.tr("card.power-panel.d"),
      members: ["islandPowerWidth", "islandPowerHeight"]
    },
    "battery-alert": {
      title: "Aviso de batería baja", icon: "bell", slider: true, link: false,
      desc: "Notifica una vez al bajar del umbral sin cargador.",
      members: ["lowBatteryAlert", "lowBatteryLevel"]
    },
    "wallpaper-panel": {
      title: Lang.tr("card.wallpaper-panel"), icon: "image", slider: true, link: true,
      desc: Lang.tr("card.wallpaper-panel.d"),
      members: ["islandWallpaperWidth", "islandWallpaperHeight"]
    },
    "timer-panel": {
      title: Lang.tr("card.timer-panel"), icon: "timer", slider: true, link: true,
      desc: Lang.tr("card.timer-panel.d"),
      members: ["islandTimerWidth", "islandTimerHeight"]
    },
    // Las dos opciones de comportamiento del temporizador (no son pareja de
    // deslizador): si suena y cuánto cuenta.
    "timer-behavior": {
      title: Lang.tr("card.timer-behavior"), icon: "timer", slider: false, link: false,
      desc: Lang.tr("card.timer-behavior.d"),
      members: ["timerSound", "timerTargetSec"]
    },
    "recorder-panel": {
      title: Lang.tr("card.recorder-panel"), icon: "record", slider: true, link: true,
      desc: Lang.tr("card.recorder-panel.d"),
      members: ["islandRecordWidth", "islandRecordHeight"]
    },
    "motion": {
      title: Lang.tr("card.motion"), icon: "arrows-vertical", slider: true, link: true,
      desc: Lang.tr("card.motion.d"),
      members: ["winOpenDuration", "winCloseDuration"]
    },
    "shadow": {
      title: Lang.tr("card.shadow"), icon: "drop", slider: true, link: false,
      desc: Lang.tr("card.shadow.d"),
      members: ["shadowOn", "shadowSoftness", "shadowSpread", "shadowOffsetY", "shadowColor"]
    },
    "blur": {
      title: Lang.tr("card.blur"), icon: "cloud", slider: true, link: false,
      desc: Lang.tr("card.blur.d"),
      members: ["blurPasses", "blurOffset", "blurNoise", "blurSaturation"]
    },
    "osd": {
      title: Lang.tr("card.osd"), icon: "gauge", slider: true, link: false,
      desc: Lang.tr("card.osd.d"),
      members: ["osdDuration", "osdMorphDuration"]
    },
    // La hoja de Sonido: su alto y las tarjetas que se abren al entrar. Sin
    // deslizador: es un alto suelto, sin pareja con la que compararlo, y se
    // teclea igual de rápido que se arrastra.
    "sound-sheet": {
      title: Lang.tr("card.sound-sheet"), icon: "speaker-high", slider: false, link: false,
      desc: Lang.tr("card.sound-sheet.d"),
      members: ["soundHeight", "soundAppsExpanded", "soundOutputExpanded", "soundInputExpanded"]
    },
    // ── Los que solo se agrupan: van juntos pero no hay nada que arrastrar ──
    //
    // Todos son conjuntos donde una pieza no tiene sentido sin otra —el grosor
    // del borde sin el interruptor que lo enciende, la opción de mapa sin el
    // toque que la usa— y por eso merecen una tarjeta aunque ningún número
    // suyo gane nada con una pista.
    "border": {
      title: Lang.tr("card.border"), icon: "stack", slider: false, link: false,
      desc: Lang.tr("card.border.d"),
      members: ["borderOn", "borderWidth", "borderActive", "borderInactive", "borderUrgent"]
    },
    // La repetición del teclado: retardo y velocidad son las dos mitades de lo
    // mismo (cuánto espera y a qué ritmo repite), y sin tarjeta se leían como
    // dos números sueltos entre el XKB y el resto.
    "keyboard-repeat": {
      title: Lang.tr("card.keyboard-repeat"), icon: "keyboard", slider: false, link: false,
      desc: Lang.tr("card.keyboard-repeat.d"),
      members: ["keyboardRepeatDelay", "keyboardRepeatRate"]
    },
    // El cursor: tema y tamaño son el mismo ajuste visto dos veces (cómo se ve
    // el puntero), y sueltos se perdían entre el resto de «Dispositivos».
    "cursor": {
      title: Lang.tr("card.cursor"), icon: "cursor", slider: false, link: false,
      desc: Lang.tr("card.cursor.d"),
      members: ["cursorTheme", "cursorSize"]
    },
    "focus-ring": {
      title: Lang.tr("card.focus-ring"), icon: "target", slider: false, link: false,
      desc: Lang.tr("card.focus-ring.d"),
      members: ["focusRingWidth", "focusRingActive", "focusRingInactive"]
    },
    "notif": {
      title: Lang.tr("card.notif"), icon: "bell", slider: false, link: false,
      desc: Lang.tr("card.notif.d"),
      members: ["notifMuted", "notifyDuration", "islandNotifRadius"]
    },
    "power": {
      title: Lang.tr("card.power"), icon: "power", slider: false, link: false,
      desc: Lang.tr("card.power.d"),
      members: ["powerOffCmd", "rebootCmd", "suspendCmd", "lockCmd"]
    },
    "recorder": {
      title: Lang.tr("card.recorder"), icon: "record", slider: false, link: false,
      desc: Lang.tr("card.recorder.d"),
      members: ["recordFps", "recordAudio", "recordMic", "recordAudioBackend"]
    }
  })

  // El grupo al que pertenece un ajuste, o null si va suelto. La respuesta va
  // por el id del ajuste y NO mirando la sección: un grupo puede caer en dos
  // secciones distintas y, en ese caso, lo que manda es que sigan juntos.
  //
  // Lo resuelve un índice y no un recorrido: `clusterOf` la llama `hasSlider`
  // desde CADA fila numérica (para decidir si la fila va apilada), y recorrer
  // los 30-odd grupos y sus miembros por fila se notaba. El índice se rehace
  // solo cuando cambia `clusters` —al cambiar el idioma, que rehace títulos y
  // descripciones—, igual que el de `defById`.
  readonly property var _clustersById: {
    var m = {}
    for (var g in root.clusters) {
      var ms = root.clusters[g].members
      for (var i = 0; i < ms.length; i++)
        if (m[ms[i]] === undefined)
          m[ms[i]] = { id: g, meta: root.clusters[g], index: i }
    }
    return m
  }

  function clusterOf(id: string): var {
    var c = root._clustersById[id]
    return c === undefined ? null : c
  }

  // ¿Este ajuste lleva deslizador? Solo los miembros de un grupo QUE TIENE
  // DESLIZADOR. Es la única fuente de verdad: `SettingRow` no decide nada por su
  // cuenta, así que cambiar la regla es cambiar estas dos líneas.
  //
  // Ojo al nombre del token de ancho, `Theme.controlWidth` y no `controlW`:
  // con el nombre equivocado la cuenta de abajo sale NaN y TODOS los enum se
  // pintan como segmentados. Ya pasó.
  function hasSlider(id: string): bool {
    var c = root.clusterOf(id)
    return c !== null && c.meta.slider === true
  }

  // ¿Este `enum` se pinta como botones segmentados o como desplegable?
  //
  // La cuenta está MEDIDA, no estimada. Un tramo del segmentado mide lo que
  // mide el control partido por el número de opciones, menos 12 px de aire, y
  // un texto de `tLabelL` (14 px) ocupa del orden de 7,2 px por carácter. Si
  // la opción más larga no cabe en su tramo, no es un segmentado: es una fila
  // de trozos con el texto cortado, que es PEOR que un desplegable porque
  // aparenta que se puede leer entero y no se puede.
  //
  // El ancho real de la columna llega desde la fila. A 360 px, la pista deja
  // unos 164 px de texto por segmento con dos opciones y 105 con tres. Para no
  // cortar etiquetas largas se presupuesta 8,4 px por carácter (el máximo
  // aproximado de una letra a 14 px), no el promedio optimista. En una ventana
  // más estrecha se vuelve a calcular y el enum pasa a desplegable si no cabe.
  //
  // Con cuatro opciones o más siempre se usa desplegable; en las cortas —por
  // ejemplo adaptive/flat, el mapa de botones o los métodos de scroll— las
  // opciones caben y el segmentado evita abrir una lista para elegir entre dos.
  //
  // Un ajuste puede saltarse la regla y pedir desplegable SIEMPRE con
  // `control: "dropdown"`. Es para los que son una LISTA QUE CRECE, no un par de
  // opciones cerradas: el idioma hoy tiene dos y el segmentado le vale, pero el
  // día que entren cinco no caben en una columna y el panel no puede depender de
  // acordarse de cambiar el control esa mañana. Lo pide el propio ajuste, en la
  // fila que ya dice sus opciones.
  function usesSegment(d: var, availableWidth: real): bool {
    if (!d || d.type !== "enum" || !d.options || d.options.length < 2) return false
    if (d.control === "dropdown") return false
    if (d.options.length > 3) return false
    // El segmentado tiene 4 px de margen exterior por lado y 6 px de aire a
    // cada lado del texto. Se calcula sobre el ancho real disponible, no sobre
    // el ancho ideal: si la ventana se estrecha, el control cambia a desplegable
    // antes de que se corte una etiqueta.
    var width = availableWidth > 0 ? availableWidth : Theme.controlWidth
    var seg = Math.floor((width - 8) / d.options.length)
    var budget = Math.floor((seg - 12) / 8.4)
    for (var i = 0; i < d.options.length; i++) {
      var lab = (d.labels && d.labels[i] !== undefined) ? d.labels[i] : d.options[i]
      // Medir la etiqueta real, no el valor crudo (que puede ser más corto).
      if (String(lab).length > budget) return false
    }
    return true
  }

  // Los grupos que le tocan a una sección, en el orden de la tabla, ya filtrados
  // por los filtros de búsqueda y de "solo los cambiados": con un filtro
  // puesto, un grupo puede quedarse con un solo miembro, y un grupo de uno solo
  // no es un grupo — es una fila suelta, y se pinta como tal.
  //
  // El filtro por SECCIÓN va el primero y es el que no se puede saltar: sin él,
  // «Decoración» sacaba las siete tarjetas, las de la píldora y las del lanzador
  // incluidas, y con ellas ajustes que no son de esta sección. Se compara con el
  // `section` de la DEFINICIÓN de cada miembro, que es el mismo id que usa la
  // navegación en los dos mundos (`layout`, `shell-island`…), así que no hace
  // falta una tabla de equivalencias.
  function clustersOf(sectionId: string): var {
    var out = []
    for (var g in root.clusters) {
      var meta = root.clusters[g]
      var live = []
      for (var i = 0; i < meta.members.length; i++) {
        var id = meta.members[i]
        var d = root.defById(id)
        if (d === null) continue
        if (d.section !== sectionId) continue
        if (root.onlyModified && !root.isModified(id)) continue
        if (root.searching && !root._matches(d, sectionId)) continue
        // Modo simple: saltar avanzados.
        if (!root.advancedMode && !root.searching) {
          var advSec = root.advancedSections.indexOf(sectionId) >= 0
          if (advSec) continue
          if (d.advanced === true) continue
        }
        live.push(id)
      }
      // Un grupo al que le queda un solo miembro se disuelve: el sentido de la
      // tarjeta era juntar los que van juntos, y con uno solo ya no hay nada
      // que juntar. Ese setting lo recoge `looseOf` como fila suelta.
      if (live.length < 2) continue
      out.push({
        id: g, title: meta.title, icon: meta.icon, link: meta.link,
        // `slider` también se reenvía, y no por gusto: el verbo `layout` del IPC
        // lo imprime, y sin pasarlo de aquí salía sin «,slider» en grupos que sí
        // lo tienen, que es un diagnóstico que miente. `SettingRow` no depende
        // de este campo (pregunta a `hasSlider`), así que los deslizadores se
        // pintaban bien igual.
        slider: meta.slider === true,
        desc: meta.desc, members: live
      })
    }

    // Las secciones de conexiones también tienen grupos, pero sus miembros
    // dependen de lo que NetworkManager tenga guardado. Se construyen junto con
    // las filas vivas y se filtran con las mismas reglas que los grupos fijos.
    for (var dg = 0; dg < root._deviceGroups.length; dg++) {
      var dynamicGroup = root._deviceGroups[dg]
      var dynamicMembers = []
      for (var dm = 0; dm < dynamicGroup.members.length; dm++) {
        var dynamicId = dynamicGroup.members[dm]
        var dynamicDef = root.defById(dynamicId)
        if (dynamicDef === null || dynamicDef.section !== sectionId) continue
        if (root.onlyModified && !root.isModified(dynamicId)) continue
        if (root.searching && !root._matches(dynamicDef, sectionId)) continue
        dynamicMembers.push(dynamicId)
      }
      // Un grupo de conexiones con un perfil único también necesita su título:
      // no se disuelve como los grupos de ajustes acoplados.
      if (dynamicMembers.length === 0) continue
      out.push({
        id: dynamicGroup.id, title: dynamicGroup.title, icon: dynamicGroup.icon,
        link: false, slider: false, compact: true, desc: dynamicGroup.desc,
        members: dynamicMembers
      })
    }
    return out
  }

  // Los ids de los ajustes de una sección que NO van en una tarjeta de grupo.
  // Son los que se pintan como filas sueltas, debajo de las tarjetas.
  //
  // Y aquí está el otro medio del "> = 2 miembros" de arriba: un ajuste que se
  // queda solo en su pareja NO tiene que quedarse sin fila. Se cuenta cuántas
  // veces sale en una tarjeta y, si sale una, se suelta.
  function looseOf(sectionId: string): var {
    var inCard = {}
    var groups = root.clustersOf(sectionId)
    for (var g = 0; g < groups.length; g++)
      for (var m = 0; m < groups[g].members.length; m++)
        inCard[groups[g].members[m]] = (inCard[groups[g].members[m]] || 0) + 1

    var out = []
    var ids = root.visibleDefs(sectionId)
    for (var i = 0; i < ids.length; i++)
      if (!inCard[ids[i]]) out.push(ids[i])

    // Y detrás, las filas VIVAS de este apartado: las redes y los dispositivos.
    //
    // Aquí y no en `visibleDefs` a propósito. `visibleDefs` es la lista de
    // AJUSTES del apartado, y de ella saca la cabecera su «3 ajustes» o su «2 de
    // 3»: si las filas de red contaran ahí, un apartado con un ajuste y dos redes
    // se anunciaba como «3 de 1». Son dos preguntas distintas —cuántas cosas se
    // pueden cambiar y cuántas hay— y cada una tiene su lista.
    //
    // Se filtran aquí lo mismo que las otras, y el de «solo modificados» las
    // descarta entero: no son ajustes y no tienen con qué estar modificados.
    var vivas = root._deviceIdsOf(sectionId)
    var sec = root.sectionById(sectionId)
    for (var k = 0; k < vivas.length; k++) {
      if (root.onlyModified) continue
      if (inCard[vivas[k]]) continue
      if (root.searching && !root._matches(root.defById(vivas[k]), sec ? sec.title : "")) continue
      out.push(vivas[k])
    }
    return out
  }

  // ── El enlace de proporción ──────────────────────────────────────────────
  // Un objeto por grupo, no un bool suelto: los grupos son independientes y con
  // un solo `linked` bastaría con que uno lo encendiera para que todos se
  // movieran juntos.
  property var _linked: ({})

  function isLinked(groupId: string): bool {
    return root._linked[groupId] === true
  }

  function toggleLink(groupId: string): void {
    var next = {}
    // Se copia el objeto entero en vez de mutarlo: en QML, mutar un `property
    // var` que es un objeto no dispara el aviso de cambio, y el botón se
    // quedaba pintado como encendido sin haber enlazado nada.
    for (var g in root._linked) next[g] = root._linked[g]
    next[groupId] = !root.isLinked(groupId)
    root._linked = next
  }

  // Normaliza un número con los límites y el step de su definición. El
  // deslizador y el campo lo hacen por separado en sus controles, pero al mover
  // una pareja se calcula el segundo valor por proporción: también tiene que
  // caer en un valor que su propio control pueda representar.
  function normalizeNumber(id: string, raw: var): real {
    var d = root.defById(id)
    if (!d || (d.type !== "int" && d.type !== "float")) return Number(raw)
    var lo = d.min !== undefined ? Number(d.min) : 0
    var hi = d.max !== undefined ? Number(d.max) : Number(raw)
    var n = Math.max(lo, Math.min(hi, Number(raw)))
    var step = d.step !== undefined ? Number(d.step) : 1
    if (step > 0) n = lo + Math.round((n - lo) / step) * step
    var stepText = String(step)
    var loText = String(lo)
    var decimals = Math.max(
      stepText.indexOf(".") >= 0 ? stepText.split(".")[1].length : 0,
      loText.indexOf(".") >= 0 ? loText.split(".")[1].length : 0)
    n = Math.round(n * Math.pow(10, decimals)) / Math.pow(10, decimals)
    n = Math.max(lo, Math.min(hi, n))
    return d.type === "int" ? Math.round(n) : n
  }

  // Escribe el valor de un ajuste acoplado, y si el grupo está enlazado, arrastra
  // al compañero.
  //
  // La proporción se saca de los valores ANTES de cambiar, no de la definición:
  // si se sacara de `max/min` de los dos miembros no significaría nada, porque
  // los rangos son distintos por que los ajustes son distintos (150 px de ancho
  // contra 36 de alto, 2000 ms contra 3000 ms).
  function setCoupled(id: string, value: var): void {
    var c = root.clusterOf(id)
    var normalized = root.normalizeNumber(id, value)
    if (!c || !c.meta.link || !root.isLinked(c.id) || c.meta.members.length !== 2) {
      root.setValue(id, normalized)
      return
    }
    var other = c.meta.members[c.index === 0 ? 1 : 0]
    var a0 = Number(root.storedValueOf(id))
    var b0 = Number(root.storedValueOf(other))
    root.setValue(id, normalized)

    var a1 = normalized
    // Con el miembro en 0 no hay proporción que conservar: se deja al otro
    // como estaba, que es mejor que un salto a infinito.
    if (a0 === 0 || isNaN(a0) || isNaN(b0)) return
    root.setValue(other, root.normalizeNumber(other, b0 * (a1 / a0)))
  }

  // ── Apartados y secciones ───────────────────────────────────────────────
  function groupById(id: string): var {
    for (var i = 0; i < root.groups.length; i++)
      if (root.groups[i].id === id) return root.groups[i]
    return null
  }

  function sectionById(id: string): var {
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++)
        if (root.groups[g].sections[s].id === id) return root.groups[g].sections[s]
    return null
  }

  // En qué APARTADO está una sección. Hace falta porque ya no se deduce del
  // mundo: la sección solo lleva `world`, y «Apariencia» junta secciones de la
  // shell y de niri en la misma página. Sin esta función, saltar a una sección
  // desde un atajo abría el apartado equivocado —o ninguno, si se leía `group`
  // de la sección, campo que ya no existe.
  function groupOfSection(sectionId: string): string {
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++)
        if (root.groups[g].sections[s].id === sectionId) return root.groups[g].id
    return ""
  }

  // Dispatch por MUNDO, no por apartado. Son cosas distintas desde que los
  // apartados se cortan por tarea: «Apariencia» junta secciones de la shell y
  // de niri en la misma página, y es el mundo el que decide a quién se le
  // preguntan las filas. Preguntar por el apartado haría que las de niri de ese
  // apartado no tuvieran nada que mostrar.
  function defsOf(sectionId: string): var {
    var sec = root.sectionById(sectionId)
    if (!sec) return []
    return sec.world === "shell" ? ShellConfig.defsOf(sectionId)
                                 : NiriConfig.sectionSettings(sectionId)
  }

  // De qué mundo sale un ajuste. Se decide preguntando al dueño del apartado,
  // NO por el prefijo del id ni buscando la sección: los ids de los AJUSTES no
  // llevan el prefijo del apartado (el prefijo "shell-" es de las SECCIONES,
  // p.ej. "shell-appearance"), así que buscar "background" como sección no
  // encontraba nada y la fila caía en niri, que no lo conoce y devolvía "".
  //
  // No hay solape de ids entre los dos mundos (ahora son 49 de la shell y 60
  // de niri), y `defById` consulta la shell primero por si acaso.
  function _isShell(id: string): bool {
    return ShellConfig.defById(id) !== null
  }

  function defById(id: string): var {
    var sd = ShellConfig.defById(id)
    if (sd) return sd
    var nd = NiriConfig.defById(id)
    if (nd) return nd
    // Las filas de red y de bluetooth no están en ninguna de las dos tablas.
    return root._devices[id] !== undefined ? root._devices[id] : null
  }

  // Las DEFINICIONES completas de una sección, no sus ids. `defsOf` devuelve
  // ids porque es lo que necesita el Repeater; el raíl y la cabecera necesitan
  // el objeto entero (el `type`, el `key`, el `file`), y tratar de leerlos de
  // un id sale como "undefined" por todas partes.
  function defObjectsOf(sectionId: string): var {
    var ids = root.defsOf(sectionId)
    var out = []
    for (var i = 0; i < ids.length; i++) out.push(root.defById(ids[i]))
    return out
  }

  // De qué archivo sale la sección. Vive en la DEFINICIÓN, no en la sección
  // (buildNav de NiriConfig solo guarda id/título/icono/settings), y por eso
  // buscarlo en la sección daba "undefined". Se deduce de los propios ajustes:
  // si todos son del mismo archivo se dice cuál, y si la sección mezclara
  // archivos se dice "varios" en vez de mentir con el primero.
  function fileOf(sectionId: string): string {
    var objs = root.defObjectsOf(sectionId)
    if (objs.length === 0) return ""
    var f = objs[0].file
    if (f === undefined) return ""          // es de la shell: no tiene archivo .kdl
    for (var i = 1; i < objs.length; i++)
      if (objs[i].file !== f) return "varios"
    return f
  }

  // Lo que ve el usuario, y lo que se escribe, pasando por la inversión.
  //
  // Un interruptor debe nombrar la FUNCIÓN y encender cuando está activada
  // ("Animaciones" encendida = hay animaciones). Pero niri llama a algunas
  // claves al revés: `animations { off }`, `dwt`, `disabled-on-external-mouse`.
  // Con la etiqueta tal cual, "Desactivar animaciones" encendido dejaba la
  //escritorio sin animaciones y a la vez parecía que acababas de activarlas: el
  // interruptor y lo que hace iban en direcciones opuestas.
  //
  // La inversión va AQUÍ, en la frontera, y no en cada fila: SettingRow, el raíl
  // y la vista previa trabajan sin enterarse. La clave del archivo no se toca.
  function _flipped(d: var, v: var): var {
    if (!d || d.invert !== true) return v
    return !(v === true || v === "true")
  }

  // El valor TAL COMO ESTÁ en el archivo, sin invertir. Lo usa el raíl, que
  // documenta el archivo: si enseñara el valor invertido, diría `off false`
  // cuando lo que hay escrito es `off` a secas, que no es lo mismo.
  function storedValueOf(id: string): var {
    if (root._isShell(id)) return ShellConfig.valueOf(id)
    return NiriConfig.valueOf(id)
  }

  // Un color de la config a un color de Qt, CON el canal alfa en su sitio.
  //
  // niri escribe los colores como `#RRGGBBAA` (niri/Color32 es RGBA y su
  // serializador va en ese orden). `Qt.color()` NO entiende ese orden: una
  // cadena de 9 caracteres la lee como `#AARRGGBB`, así que en `#ff8fa3b3` —un
  // rojo al 70%— se.take el byte `ff` como alfa, `8f a3 b3` como color, y sale
  // un gris azulado opaco. Lo que se ve en pantalla no es el color del archivo.
  //
  // Con esto, `#ff8fa3b3` se ve rojo translúcido y `#00000099` negro al 60%, que
  // es lo que hay escrito. Affectaba a los seis colores de 8 dígitos de la
  // config: los cuatro del borde, los dos del anillo de foco y el de la sombra.
  function qtColor(str: var, fallback: string): color {
    var t = String(str === undefined || str === null ? "" : str).trim()
    if (t.charAt(0) !== "#") return Qt.color(fallback)
    t = t.substring(1)
    if (t.length !== 6 && t.length !== 8) return Qt.color(fallback)
    var r = parseInt(t.substring(0, 2), 16)
    var g = parseInt(t.substring(2, 4), 16)
    var b = parseInt(t.substring(4, 6), 16)
    var a = t.length === 8 ? parseInt(t.substring(6, 8), 16) / 255 : 1
    if (isNaN(r) || isNaN(g) || isNaN(b) || isNaN(a)) return Qt.color(fallback)
    return Qt.rgba(r / 255, g / 255, b / 255, a)
  }

  // ── Opciones vivas ─────────────────────────────────────────────────────────
  //
  // Un ajuste no siempre tiene su lista en la definición: las fuentes y los temas
  // de cursor son de cada máquina y cambian mientras el escritorio está
  // encendido. Cuando el ajuste dice DE DÓNDE (`optionsFrom`), la lista se pide
  // al catálogo y se le añade el valor que hay puesto si no sale en él —un tema
  // que se ha borrado debe seguir leyéndose, aunque no se pueda elegir otra vez.
  function optionsOf(d: var): var {
    if (d === null || d === undefined) return []
    // El catálogo de temas viene de la shell y conserva SU orden. Si la clave
    // guardada no está en la lista (catálogo cambiado a mano), se añade al
    // final para que el desplegable pueda enseñar el valor actual en vez de
    // quedarse en blanco; el rótulo cae al propio id porque no hay uno para
    // esa posición.
    if (d.optionsFrom === "temas") {
      var ids = Catalogos.temas
      var actual = String(root.storedValueOf(d.id) || "")
      if (actual !== "" && ids.indexOf(actual) < 0) return ids.concat([actual])
      return ids
    }
    if (d.options !== undefined) return d.options
    if (d.optionsFrom === undefined) return []
    var lista = Catalogos[d.optionsFrom] || []
    var v = String(root.storedValueOf(d.id) || "")
    if (v !== "" && lista.indexOf(v) < 0) return lista.concat([v])
    return lista
  }

  // Los rótulos de un desplegable, en el MISMO orden que sus opciones. Van aparte
  // a propósito, y no como pares dentro de `options`: `options` es lo que se
  // guarda en el fichero de configuración, y un ajuste cuyo valor guardado sea
  // «Lo más claro de la foto» en vez de `lightness` no se puede ni grep-ear ni
  // comparar con lo que dice la documentación de matugen. El rótulo es de la
  // pantalla y no sale de ella.
  function labelsOf(d: var): var {
    if (d === null || d === undefined) return []
    if (d.labels !== undefined) return d.labels
    // Los temas traen su rótulo de la shell en paralelo a los ids; las demás
    // listas vivas (fuentes, cursores, terminales) se leen bien solas.
    if (d.optionsFrom === "temas") return Catalogos.temasRotulos
    // Las listas vivas no traen rótulo: son nombres de fuente, de tema o de
    // terminal, que se leen bien solos.
    return []
  }

  // La lista de un desplegable se pide cuando se va a abrir: hasta entonces no
  // hace falta saber qué fuentes hay, y `fc-list` no es gratis.
  function askCatalog(d: var): void {
    if (d === null || d === undefined || d.optionsFrom === undefined) return
    Catalogos.pedirSiHaceFalta(d.optionsFrom)
  }

  function valueOf(id: string): var {
    return root._flipped(root.defById(id), root.storedValueOf(id))
  }

  // Escribe un valor ya en forma ALMACENADA (sin invertir). Lo usan deshacer,
  // rehacer y restaurar, que trabajan con valores del archivo, no de la UI.
  function _setStored(id: string, storedValue: var): void {
    if (root._isShell(id)) ShellConfig.setValue(id, storedValue)
    else NiriConfig.setValue(id, storedValue)
  }

  function setValue(id: string, value: var): void {
    var d = root.defById(id)
    if (!d) return
    // Validación en la frontera: rechazar claves desconocidas, valores no
    // finitos, enums fuera de opciones y rangos fuera de min/max.
    if (d.type === "int" || d.type === "float") {
      var n = Number(value)
      if (!isFinite(n)) return
      if (d.min !== undefined && n < d.min) return
      if (d.max !== undefined && n > d.max) return
    }
    if (d.type === "enum" && d.options !== undefined) {
      if (d.options.indexOf(String(value)) < 0) return
    }
    var v = root._flipped(d, value)
    if (!root._undoing && !root._redoing) {
      var prev = root.storedValueOf(id)
      if (String(prev) !== String(v)) {
        var stack = root._undoStack.slice()
        stack.push({ id: id, prev: prev })
        if (stack.length > 50) stack.shift()
        root._undoStack = stack
        // Un cambio nuevo invalida el rehacer.
        root._redoStack = []
      }
    }
    root._setStored(id, v)

    // `after`: la acción que este ajuste dispara al escribirse, y solo con el
    // valor que diga `afterOn` (por defecto, encenderlo). Es lo que hace que el
    // interruptor «Seguir al fondo» se note —al encenderlo se repinta el
    // escritorio con la imagen que ya había— sin pedir un segundo clic. Y
    // apagarlo no dispara nada, que es lo correcto: dejar de seguir el fondo no
    // es una razón para repintar nada.
    // La comparación va por TEXTO, no con `===`. El interruptor pasa un booleano
    // y el IPC una cadena ("true"), y con `===` la acción se disparaba con el
    // dedo y no desde un script, que es justo al revés de lo que se quiere
    // cuando se documenta como «la misma acción, sin tocar la ventana».
    if (d !== null && d.after !== undefined && d.after !== ""
        && String(value) === String(d.afterOn !== undefined ? d.afterOn : true)) {
      root.runAction(d.after)
    }
  }

  function undo(): bool {
    if (root._undoStack.length === 0) return false
    var stack = root._undoStack.slice()
    var last = stack.pop()
    root._undoStack = stack
    // Guardar el valor actual para poder rehacer.
    var redoStack = root._redoStack.slice()
    redoStack.push({ id: last.id, value: root.storedValueOf(last.id) })
    if (redoStack.length > 50) redoStack.shift()
    root._redoStack = redoStack
    root._undoing = true
    root._setStored(last.id, last.prev)
    root._undoing = false
    return true
  }

  function redo(): bool {
    if (root._redoStack.length === 0) return false
    var stack = root._redoStack.slice()
    var last = stack.pop()
    root._redoStack = stack
    root._redoing = true
    root._setStored(last.id, last.value)
    root._redoing = false
    return true
  }

  readonly property int undoCount: root._undoStack.length
  readonly property int redoCount: root._redoStack.length

  function isCollapsed(id: string): bool {
    return !!root.collapsedGroups[id]
  }
  function setCollapsed(id: string, val: bool): void {
    var cg = Object.assign({}, root.collapsedGroups)
    cg[id] = !!val
    root.collapsedGroups = cg
  }

  // ══════════════════════════════════════════════════════════════════════
  // Acciones: ajustes que en vez de guardar un valor HACEN algo
  // ══════════════════════════════════════════════════════════════════════
  //
  // Una fila con `type: "action"` pinta un botón, y el botón llama aquí. Cada
  // acción vive en su tabla y no en un `if` suelto de la fila, para que añadir
  // otra sea una línea aquí y un `def` en ShellConfig, y para que ninguna fila
  // tenga que saber cómo se hace.
  // ══════════════════════════════════════════════════════════════════════
  // FILAS VIVAS: redes y dispositivos
  // ══════════════════════════════════════════════════════════════════════
  //
  // Las redes y los dispositivos NO están en la tabla de definiciones, porque no
  // hay un número fijo de ellos: hay tantas filas como haya Redes a la vista. Se
  // construyen aquí y se añaden al final de las del apartado.
  //
  // Son filas de acción de las de siempre —una etiqueta, un estado y un botón— y
  // por eso no hay un tipo nuevo ni un componente nuevo: la de abajo del todo es
  // la misma que la del botón «Coger los colores del fondo».
  //
  // La tabla se ASIGNA ENTERA cada vez que cambia algo. Vaciarla y volver a
  // llenarla no vale: el aviso de cambio saldría en el vaciado y las filas se
  // quedarían con la lista de siempre.
  property var _devices: ({})
  property var _deviceGroups: []
  property int _devicesRev: 0

  function _rebuildDevices(): void {
    var t = {}
    var i

    // Los campos del formulario IPv4 de un perfil, en el orden en que se leen.
    // Una sola lista: la usan los dos perfiles (Wi‑Fi y cable) para decir qué
    // filas se despliegan y la usan los grupos para colocarlas detrás de su
    // perfil. Si estuviera escrita tres veces, añadir un campo obligaría a
    // acertar en las tres.
    var formIds = ["nf:metodo", "nf:direccion", "nf:puerta", "nf:dns",
                   "nf:estado", "nf:aplicar"]

    // Las filas que avisan de que no hay nada que enseñar van PRIMERO, debajo de
    // la del botón. Sin ellas, la fila de «Dispositivos» dice «debajo, una por
    // una» y no hay ninguna debajo: la sección parece no saber qué hacer.
    //
    // Son filas de acción sin rótulo de botón, que es lo mismo que una fila que
    // solo informa: el botón se oculta cuando no hay texto.
    function _aviso(t: var, id: string, seccion: string, titulo: string, texto: string): void {
      t[id] = { id: id, type: "action", action: id, section: seccion,
                label: titulo, desc: texto, button: "" }
    }

    if (root.currentSection === "shell-bluetooth" || Devices.cargado) {
      if (Devices.cargado && Devices.btSinAdaptador)
        _aviso(t, "bt:sin-adaptador", "shell-bluetooth", Lang.tr("dev.noAdapter.t"),
               Lang.tr("dev.noAdapter.d"))
      else if (Devices.cargado && Devices.btApagado)
        _aviso(t, "bt:apagado", "shell-bluetooth", Lang.tr("dev.btOff.t"),
               Lang.tr("dev.btOff.d"))
      else if (Devices.cargado && Devices.dispositivos.length === 0)
        _aviso(t, "bt:ninguno", "shell-bluetooth", Lang.tr("dev.noDevices.t"),
               Lang.tr("dev.noDevices.d"))
    }
    if (root.currentSection === "shell-wifi" || Devices.cargado) {
      if (Devices.cargado && !Devices.radioEncendido)
        _aviso(t, "wifi:radio-apagada", "shell-wifi", Lang.tr("dev.radioOff.t"),
               Lang.tr("dev.radioOff.d"))
      else if (Devices.cargado && Devices.redes.length === 0)
        _aviso(t, "wifi:ninguna", "shell-wifi", Lang.tr("dev.noNets.t"),
               Lang.tr("dev.noNets.d"))
    }

    if (root.currentSection === "shell-wifi" || Devices.cargado) {
      for (i = 0; i < Devices.redes.length; i++) {
        var r = Devices.redes[i]
        var id = "wifi:" + r.ssid
        t[id] = {
          id: id,
          type: "action",
          action: id,
          section: "shell-wifi",
          label: r.ssid,
          desc: r.enUso ? Lang.trf("dev.connected", { n: r.senal })
                        : (r.segura ? Lang.tr("dev.savedSecured") : Lang.tr("dev.savedOpen")),
          button: r.enUso ? Lang.tr("dev.disconnect") : Lang.tr("dev.connect")
        }
      }
    }

    if (root.currentSection === "shell-bluetooth" || Devices.cargado) {
      for (i = 0; i < Devices.dispositivos.length; i++) {
        var d = Devices.dispositivos[i]
        var idb = "bt:" + d.direccion
        t[idb] = {
          id: idb,
          type: "action",
          action: idb,
          section: "shell-bluetooth",
          label: d.nombre,
          desc: d.conectado ? Lang.tr("dev.btConnected")
               : d.emparejando ? Lang.tr("dev.btPairing")
               : Lang.tr("dev.btPaired"),
          button: d.conectado ? Lang.tr("dev.disconnect")
                 : d.emparejando ? Lang.tr("dev.cancel")
                 : Lang.tr("dev.connect")
        }
      }
    }
    // ── Red cableada ────────────────────────────────────────────────────────
    //
    // El cable no tiene «lista de redes»: tiene conexiones guardadas y, como
    // mucho, una activa. El estado físico va dentro de la tarjeta, seguido por
    // los perfiles con su botón para subirlos o bajarlos. Mismo patrón de carga
    // que wifi/bt: las filas se construyen al entrar o al recibir la lectura que
    // comparten las tres secciones nuevas.
    if (root.currentSection === "shell-wired" || Devices.conListo) {
      var hayCable = false
      for (i = 0; i < Devices.conexiones.length; i++) {
        var ce = Devices.conexiones[i]
        if (ce.tipo !== "ethernet") continue
        hayCable = true
        var idCe = "cable:" + ce.nombre
        var abiertoCable = Devices.formPerfil === ce.nombre
        t[idCe] = {
          id: idCe, type: "action", action: idCe, section: "shell-wired",
          label: ce.nombre,
          desc: ce.activo
            ? Lang.tr("dev.conActive")
              + (ce.dispositivo !== "" ? " · " + ce.dispositivo : "")
            : Lang.tr("dev.conSaved"),
          button: ce.activo ? Lang.tr("dev.disconnect") : Lang.tr("dev.connect"),
          // Editar IPv4 del MISMO perfil, en la MISMA fila: la acción de la
          // derecha sigue siendo subir/bajar, y esta va a su izquierda.
          button2: abiertoCable ? Lang.tr("net.cerrar") : Lang.tr("dev.editarIp"),
          action2: "net:" + ce.nombre,
          // Mismo desplegable que en Wi‑Fi: los campos IPv4 van justo detrás
          // de esta fila, como hermanos suyos (ver `sub` y `_deviceIdsOf`).
          expandable: true, expanded: abiertoCable,
          expandAction: "net:" + ce.nombre,
          expandMembers: formIds
        }
      }
      if (Devices.conListo && !hayCable)
        _aviso(t, "wired:ninguna", "shell-wired", Lang.tr("dev.noWiredCon.t"),
               Lang.tr("dev.noWiredCon.d"))
    }


    // Los perfiles guardados aparecen en su tecnología, no en una lista
    // avanzada aparte, y cada uno es UNA fila —antes wifi salía dos veces, una
    // para conectar y otra para editar la IP, y cable también—.
    //
    // En Wi‑Fi no hay botón de conectar: esa acción vive en la lista del
    // escaneo («wifi:<ssid>»), y aquí solo se pide la IP o borrar el perfil.
    // Borrar borra TAMBIÉN la contraseña guardada —es irreversible—, así que
    // el botón va en dos pasos como en la hoja de la píldora.
    if (root.currentSection === "shell-wifi" || root.currentSection === "shell-wired"
        || Devices.conListo) {
      for (i = 0; i < Devices.conexiones.length; i++) {
        var cc = Devices.conexiones[i]
        if (cc.tipo !== "wifi" && cc.tipo !== "ethernet") continue
        var seccionPerfil = cc.tipo === "wifi" ? "shell-wifi" : "shell-wired"
        var abierto = Devices.formPerfil === cc.nombre
        if (cc.tipo === "wifi") {
          var idPerfil = "profile:" + cc.nombre
          t[idPerfil] = {
            id: idPerfil, type: "action", action: "net:" + cc.nombre,
            section: seccionPerfil, label: cc.nombre,
            desc: cc.activo ? Lang.tr("dev.conActive") : Lang.tr("dev.conSaved"),
            button: abierto ? Lang.tr("net.cerrar") : Lang.tr("dev.editarIp"),
            button2: Lang.tr("dev.forget"), action2: "forget:" + cc.nombre,
            confirm2: true,
            // Desplegable: con el formulario abierto, los campos IPv4 se
            // pintan justo DEBAJO de esta fila y el botón principal (y un clic
            // en la fila) la cierran. Los campos son filas hermanas, no hijas:
            // QML no deja que `SettingRow` se instancie a sí misma, y un
            // positioner no coloca hijos añadidos después. Los mete en la lista
            // del grupo `_rebuildDevices` (más abajo), detrás de este perfil.
            expandable: true, expanded: abierto,
            expandAction: "net:" + cc.nombre,
            expandMembers: formIds
          }
        }
        // En cable, `cable:` ya es la fila de conectar/desconectar: ahí
        // «Editar IP» se coloca como segundo botón (ver el bloque de arriba),
        // y aquí solo se monta el formulario si ese perfil está abierto.
        if (!abierto) continue
        // `sub`: no es un ajuste suelto, es un campo del perfil que tiene
        // encima. Va marcado para que la fila sepa que no es un ajuste suyo
        // (sin tarjeta propia ya lo hace `grouped`); y el primero lleva
        // `subTop` para que pinte el filete que lo separa de la cabecera.
        t["nf:metodo"] = {
          id: "nf:metodo", type: "netmethod", section: seccionPerfil,
          label: Lang.tr("net.metodo"), desc: Lang.tr("net.metodo.d"),
          sub: true, subTop: true
        }
        t["nf:direccion"] = {
          id: "nf:direccion", type: "nettext", campo: "dir", section: seccionPerfil,
          label: Lang.tr("net.dir"), desc: Lang.tr("net.dir.d"), sub: true
        }
        t["nf:puerta"] = {
          id: "nf:puerta", type: "nettext", campo: "puerta", section: seccionPerfil,
          label: Lang.tr("net.gw"), desc: Lang.tr("net.gw.d"), sub: true
        }
        t["nf:dns"] = {
          id: "nf:dns", type: "nettext", campo: "dns", section: seccionPerfil,
          label: Lang.tr("net.dns"), desc: Lang.tr("net.dns.d"), sub: true
        }
        // Sin botón: solo enseña la dirección en vivo y el error de la última
        // aplicación. El rótulo va en la etiqueta y el dato en `_estadoVivo`.
        t["nf:estado"] = {
          id: "nf:estado", type: "action", action: "nf:estado", button: "",
          section: seccionPerfil, label: Lang.tr("net.estado.t"), desc: "",
          sub: true
        }
        t["nf:aplicar"] = {
          id: "nf:aplicar", type: "netapply", action: "nf:aplicar",
          button: Lang.tr("net.aplicar"), section: seccionPerfil,
          label: Lang.tr("net.aplicar.t"), desc: Lang.tr("net.aplicar.d"),
          sub: true
        }
      }
    }
    var groups = []

    var wifiMembers = ["hojaWifi"]
    var wifiSavedMembers = []
    var bluetoothMembers = ["btPower", "hojaBt"]
    var wiredMembers = ["wiredStatus"]
    for (i = 0; i < Devices.redes.length; i++) wifiMembers.push("wifi:" + Devices.redes[i].ssid)
    for (i = 0; i < Devices.dispositivos.length; i++)
      bluetoothMembers.push("bt:" + Devices.dispositivos[i].direccion)
    if (t["wifi:radio-apagada"] !== undefined) wifiMembers.push("wifi:radio-apagada")
    if (t["wifi:ninguna"] !== undefined) wifiMembers.push("wifi:ninguna")
    if (t["bt:sin-adaptador"] !== undefined) bluetoothMembers.push("bt:sin-adaptador")
    if (t["bt:apagado"] !== undefined) bluetoothMembers.push("bt:apagado")
    if (t["bt:ninguno"] !== undefined) bluetoothMembers.push("bt:ninguno")
    for (i = 0; i < Devices.conexiones.length; i++) {
      var conexion = Devices.conexiones[i]
      // El formulario IPv4 de un perfil abierto se cuela en la lista del grupo
      // JUSTO detrás de la fila de ese perfil: es donde se lee —pegado a la red
      // que lo abre— y es la única forma de pintarlo, porque QML no deja anidar
      // una `SettingRow` dentro de otra. Los ids se marcan `sub` al crearlos
      // (ver arriba), así que las filas saben que no son ajustes sueltos.
      var miembros = Devices.formPerfil === conexion.nombre ? formIds : []
      if (conexion.tipo === "wifi") {
        wifiSavedMembers.push("profile:" + conexion.nombre)
        wifiSavedMembers = wifiSavedMembers.concat(miembros)
      } else if (conexion.tipo === "ethernet") {
        wiredMembers.push("cable:" + conexion.nombre)
        wiredMembers = wiredMembers.concat(miembros)
      }
    }
    if (Devices.conListo && wifiSavedMembers.length === 0) {
      _aviso(t, "wifi:sin-perfiles", "shell-wifi", Lang.tr("dev.noSavedWifi.t"),
             Lang.tr("dev.noSavedWifi.d"))
    }
    if (t["wifi:sin-perfiles"] !== undefined) wifiSavedMembers.push("wifi:sin-perfiles")
    if (t["wired:ninguna"] !== undefined) wiredMembers.push("wired:ninguna")

    groups.push({
      id: "connections-wifi", title: Lang.tr("dev.group.wifiAvailable"),
      icon: "wifi", desc: "", compact: true, members: wifiMembers
    })
    if (wifiSavedMembers.length > 0) groups.push({
      id: "connections-wifi-saved", title: Lang.tr("dev.group.wifiSaved"),
      icon: "wifi", desc: "", compact: true, members: wifiSavedMembers
    })
    groups.push({
      id: "connections-bluetooth", title: Lang.tr("dev.group.bluetooth"),
      icon: "bluetooth", desc: "", compact: true, members: bluetoothMembers
    })
    groups.push({
      id: "connections-wired", title: Lang.tr("dev.group.wired"),
      icon: "plugs-connected", desc: "", compact: true, members: wiredMembers
    })
    // Sin tarjeta de editor: el formulario IPv4 se despliega dentro de la
    // fila de su perfil (`formIds`), así que aquí no hay grupo que montar
    // ni título que traducir —la fila ya dice el nombre de la red—.

    root._devices = t
    root._deviceGroups = groups
    root._devicesRev++
  }

  // Los ids de las filas vivas de un apartado, en el orden en que se pintan.
  function _deviceIdsOf(sectionId: string): var {
    var out = []
    for (var id in root._devices) {
      // Los «nf:» no salen por aquí: el formulario IPv4 de un perfil abierto se
      // mete en la lista de SU grupo, detrás de la fila del perfil (ver
      // `_rebuildDevices`), porque va pegado a ella y no al final de la
      // sección. Si además se devolvieran como sueltas, saldrían dos veces.
      if (id.indexOf("nf:") === 0) continue
      if (root._devices[id].section === sectionId) out.push(id)
    }
    return out
  }

  Connections {
    target: Devices
    function onRedesChanged() { root._rebuildDevices() }
    function onDispositivosChanged() { root._rebuildDevices() }
    function onCargadoChanged() { root._rebuildDevices() }
    function onConexionesChanged() { root._rebuildDevices() }
    function onConListoChanged() { root._rebuildDevices() }
    function onCableConectadoChanged() { root._rebuildDevices() }
    function onFormPerfilChanged() { root._rebuildDevices() }
  }

  // El idioma también rehace las filas: sus rótulos y sus botones se traducen al
  // CONSTRUIRLAS, no en una binding, así que sin esto se quedarían en el idioma
  // anterior hasta que cambiara la lista de redes o de dispositivos.
  Connections {
    target: Lang
    function onLangChanged() { root._rebuildDevices() }
  }

  // Las acciones de esas filas. La de una red y la de un dispositivo son las
  // mismas que las de la hoja de la píldora: quien decide es la shell, y aquí solo
  // se le pasa el nombre o la dirección.
  property var actions: ({
    "colores-del-fondo": function() { WallpaperPalette.pedir("colores-del-fondo") },
    "buscar-redes": function() { Devices.red("scan", "") },
    "buscar-dispositivos": function() { Devices.dispositivo("scan", "") },
    "recargar-dispositivos": function() {
      Devices.refrescar()
    }
  })

  function runAction(id: string): void {
    if (id in root.actions) {
      root.actions[id]()
      return
    }
    // ── Las filas VIVAS: el id LLEVA el nombre ─────────────────────────────
    //
    // «wifi:<ssid>», «bt:<dir>», «cable:<conexión>», «net:<conexión>»,
    // «forget:<conexión>» y «nf:<campo>». No caben en la tabla
    // de arriba, que es un objeto fijo, porque la lista de redes cambia en cada
    // escaneo y la de conexiones cada vez que se toca un perfil.
    //
    // Y la acción NO la dice el id: la dice el ESTADO. El botón de una red pone
    // «Conectar» o «Desconectar» según esté en uso, y aquí se mira ese mismo
    // estado para elegir el verbo. Si la decidiera el id habría que meter el
    // verbo dentro (y el id cambiaría con cada estado, que rehace la fila).
    var sep = id.indexOf(":")
    if (sep < 0) return
    var pref = id.slice(0, sep)
    var arg = id.slice(sep + 1)

    if (pref === "wifi") {
      for (var i = 0; i < Devices.redes.length; i++) {
        if (Devices.redes[i].ssid !== arg) continue
        Devices.red(Devices.redes[i].enUso ? "disconnect" : "connect", arg)
        return
      }
      return
    }

    if (pref === "bt") {
      // «primary» es el botón de siempre (conectar, desconectar o cancelar el
      // emparejamiento): la shell decide cuál toca según el estado del aparato.
      Devices.dispositivo("primary", arg)
      return
    }

    // Sin rama «profile»: la fila de un Wi‑Fi guardado YA es su editor (su
    // botón principal apunta a «net:<nombre>»), y cable sigue mandando
    // subir/bajar.
    if (pref === "cable") {
      for (var j = 0; j < Devices.conexiones.length; j++) {
        if (Devices.conexiones[j].nombre !== arg) continue
        // Subir/bajar.
        Devices.actConexion(arg, !Devices.conexiones[j].activo)
        return
      }
      return
    }

    if (pref === "net") {
      // Editar y cerrar comparten botón: el que ya está abierto, se cierra.
      // Se comprueba que exista para que un id de aviso no abra un formulario
      // fantasma (la shell respondería que esa conexión no está).
      for (var k = 0; k < Devices.conexiones.length; k++) {
        if (Devices.conexiones[k].nombre !== arg) continue
        Devices.abrirForm(Devices.formPerfil === arg ? "" : arg)
        return
      }
      return
    }

    if (pref === "forget") {
      // El segundo botón de una fila guardada: borra el perfil y su contraseña.
      // La comprobación de existencia es la misma que en «net» —un id viejo no
      // debe lanzar un borrado contra una conexión fantasma—, y mientras
      // `Devices.conOlvidando` esté activa no se manda nada más.
      for (var m = 0; m < Devices.conexiones.length; m++) {
        if (Devices.conexiones[m].nombre !== arg) continue
        Devices.olvidarCon(arg)
        return
      }
      return
    }

    if (pref === "nf" && arg === "aplicar") Devices.aplicarForm()
  }

  // ── Los colores del fondo ─────────────────────────────────────────────────
  //
  // El botón de la sección de colores pide a WallpaperPalette, que a su vez se lo
  // pide a la shell por IPC. Aquí no hay ningún proceso: ConfigPanel no importa
  // Quickshell.Io a propósito, y meterle uno sería meterle la entrada/salida en
  // el modelo.
  //
  // Las cuatro de abajo son el espejo que lee la fila. Se copian en vez de
  // leerse de `WallpaperPalette` desde la fila porque la fila ya le habla a
  // ConfigPanel para todo lo demás —el ajuste, el valor, lo de «modificado»— y
  // tener dos caminos para lo mismo acaba siendo dos reglas.
  readonly property string actionFila: WallpaperPalette.fila
  readonly property string actionAviso: WallpaperPalette.aviso
  readonly property bool actionCorriendo: WallpaperPalette.corriendo
  readonly property bool actionFallo: WallpaperPalette.fallo

  // ── Restaurar ───────────────────────────────────────────────────────────
  function isModified(id: string): bool {
    if (!(id in root.baseline)) return false
    return String(root.storedValueOf(id)) !== String(root.baseline[id])
  }

  function restore(id: string): void {
    if (!(id in root.baseline)) return
    root._setStored(id, root.baseline[id])
  }

  // Botón ↺ a nivel de sección: devuelve toda la sección a la foto. Devuelve
  // cuántos quedan por tocar para que el botón se pueda atenuar cuando no hay
  // nada que deshacer.
  function modifiedIn(sectionId: string): int {
    var n = 0
    var ids = root.defsOf(sectionId)
    for (var i = 0; i < ids.length; i++)
      if (root.isModified(ids[i])) n++
    return n
  }

  function restoreSection(sectionId: string): void {
    var ids = root.defsOf(sectionId)
    for (var i = 0; i < ids.length; i++)
      if (root.isModified(ids[i])) root.restore(ids[i])
  }

  // Lista de lo tocado, con su valor de inicio y el actual, para el listado de
  // cambios. Recorre las secciones en el mismo orden que el panel.
  function modifiedList(): var {
    var out = []
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++) {
        var sec = root.groups[g].sections[s]
        if (sec.id === "shell-home") continue
        var ids = root.defsOf(sec.id)
        for (var i = 0; i < ids.length; i++) {
          if (!root.isModified(ids[i])) continue
          var d = root.defById(ids[i])
          out.push({ id: ids[i], label: d ? (d.label || ids[i]) : ids[i],
                     section: sec.title,
                     from: String(root._flipped(d, root.baseline[ids[i]])),
                     to: String(root.valueOf(ids[i])) })
        }
      }
    return out
  }

  function restoreAll(): void {
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++)
        if (root.groups[g].sections[s].id !== "shell-home")
          root.restoreSection(root.groups[g].sections[s].id)
  }

  function modifiedTotal(): int {
    var n = 0
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++)
        if (root.groups[g].sections[s].id !== "shell-home")
          n += root.modifiedIn(root.groups[g].sections[s].id)
    return n
  }

  // ── Carga ───────────────────────────────────────────────────────────────
  // La foto se toma solo de lo que esté YA LEÍDO. Si se captura al arrancar y
  // el .kdl o el JSON aún no han llegado, la foto se queda con los valores por
  // defecto y el botón ↺ "restauraría" inventándose valores que el usuario nunca
  // tuvo. Por eso espera a que los dos motores estén cargados.
  function reloadAll(): void {
    NiriConfig.reload()
    ShellConfig.loadFromFile()
  }

  // `soloIds` opcional: si viene, la foto se rehace únicamente con esas claves y
  // las demás se quedan como estaban. Es lo que hace falta cuando el cambio vino
  // de fuera pero el panel tenía cambios propios pendientes de deshacer.
  function refreshBaseline(soloIds: var): void {
    var parcial = soloIds !== undefined
    var solo = null
    if (parcial) {
      solo = {}
      for (var k = 0; k < soloIds.length; k++) solo[soloIds[k]] = true
    }
    // Con lista, la foto arranca como está y solo se tocan esas claves; sin
    // lista, se rehace entera. La diferencia es la que hace que un cambio hecho
    // por el panel siga siendo deshacible cuando además entra una edición a
    // mano: antes, re-snapshotar todo movía la foto al valor recién escrito y el
    // deshacer volvía al mismo sitio.
    var snap = parcial ? Object.assign({}, root.baseline) : ({})
    for (var g = 0; g < root.groups.length; g++)
      for (var s = 0; s < root.groups[g].sections.length; s++) {
        var ids = root.defsOf(root.groups[g].sections[s].id)
        // storedValueOf y no valueOf: la foto es el estado del ARCHIVO.
        // Si guardara el valor invertido, `isModified` compararía la foto
        // contra si misma y ningún ajuste parecería tocado nunca.
        for (var i = 0; i < ids.length; i++) {
          if (parcial && !solo[ids[i]]) continue
          snap[ids[i]] = root.storedValueOf(ids[i])
        }
      }
    root.baseline = snap
  }

  // Aviso de que algo cambió de verdad (niri recarga solo, sin que se le pida).
  Connections {
    target: NiriConfig
    function onValuesReloaded(): void { if (root.ready) root.snapshotIfEmpty() }

    // Alguien editó el .kdl a mano con el panel abierto. Se vuelve a tomar la
    // foto, y con ella se cae la marca de «cambiado» de ESAS claves: lo que
    // acabas de escribir en el archivo es el estado de partida, no algo que este
    // panel haya tocado por ti. Sin esto, esa edición salía como cambio tuyo y la
    // flecha de vuelta de la fila la deshacía —que es como se perdía el trabajo
    // de editar a mano.
    //
    // Solo las claves de la lista, y no todas: la foto entera se movía también
    // para los cambios que había hecho el propio panel, y quedaban indeshecibles.
    function onExternalChange(ids): void {
      if (!root.ready) return
      root.refreshBaseline(ids)
      root._snapped = true
    }
  }
  Connections {
    target: ShellConfig
    function onValuesReloaded(): void { if (root.ready) root.snapshotIfEmpty() }

    // Cambio en settings.json venido de fuera (IPC, terminal, mano): re-toma
    // la foto de esas claves, igual que con niri. Sin esto salían como cambio
    // propio y el ↺ las deshacía.
    function onExternalChange(ids): void {
      if (!root.ready) return
      root.refreshBaseline(ids)
    }
  }

  readonly property bool ready: NiriConfig.loaded && ShellConfig.loaded

  // La foto se hace UNA vez, la primera vez que todo está cargado. Se vuelve a
  // hacer si el panel se recarga entera desde el botón "Recargar", que es un
  // "acepto el estado de ahora como nuevo punto de partida".
  property bool _snapped: false
  function snapshotIfEmpty(): void {
    if (!root.ready || root._snapped) return
    root.refreshBaseline()
    root._snapped = true
  }

  Component.onCompleted: root.reloadAll()
}
