pragma Singleton

import Quickshell
import QtQuick

import "../util/Dates.js" as Dates
import qs.services

// Vista "hoy" del pill central: al hacer clic en el pill (con nada abierto) el
// island se expande y muestra, de arriba abajo:
//   1) la hora (el reloj del pill, que no se mueve),
//   2) el CARRUSEL de fechas (DateWheel, el diseño de siempre) — el día elegido
//      es el que gobierna todo lo de abajo. Dos gestos sobre su cuadro central:
//        · clic normal → la PREVISUALIZACIÓN: el cuadro se abre "apartando" los
//          vecinos y se convierte en una tarjeta con la agenda de ese día. Es un
//          vistazo: dentro, la rueda scrollea la lista y NUNCA cambia de día (el
//          panel tapa al área de arrastre, que era el fallo de la versión previa).
//        · clic derecho → el GESTOR: la banda de abajo, con crear, editar,
//          borrar y deshacer. Para añadir un evento se usa su botón [+ Nuevo].
//   3) la BANDA de eventos (CalendarCard), solo con el gestor: la agenda
//      completa y, en su mismo hueco, el formulario de crear/editar.
//   4) el historial de notificaciones recibidas durante la sesión.
//  - Fuente de verdad de `active`: Island.qml se enlaza a ella para el morph
//    (estado "today"); el pill central la abre/cierra con un clic.
//  - No se cierra solo: clic fuera (PanelCatcher), Escape o clic en el reloj.
//
// Previsualización y gestor son excluyentes (abrir uno cierra el otro) y cada uno
// crece la cápsula en una medida CONOCIDA, calculada en `openHeight`: la única
// fuente que comparten Island.qml (el alto del morph) y PanelCatcher.qml (la
// silueta que se excluye de su captura de clics), para que silueta y píldora no
// puedan desincronizarse. Ese descuadre era la fuente de dos fallos antiguos: el
// historial —la zona de abajo— dejaba de ser clicable, y la agenda saltaba al
// borrar un evento.
Singleton {
  id: root

  property bool active: false
  readonly property bool isOpen: active

  // Dimensiones del panel expandido (morph del pill central).
  // 500 de ancho y 460 de alto: las medidas del carrusel tal como estaba
  // (reloj 36 + hueco 6 + carrusel 112 + hueco 10 + historial, con 12 de margen
  // abajo). La banda se suma encima cuando está desplegada.
  readonly property int todayWidth: 500
  readonly property int todayHeight: 460
  // Alto de la banda del gestor: agenda o formulario, la misma medida en los dos
  // casos (cambiar de uno a otro no mueve nada).
  readonly property int bandHeight: 288

  // ── La previsualización (el cuadro del día abierto "en su sitio") ──────────
  // Es el cuadro de siempre (68×66) creciendo hasta una tarjeta, por lo que la
  // rueda crece a `wheelExpanded` mientras esté abierta. Ese alto lo manda
  // `previewHeight` (abajo), que a su vez se mide con el número de eventos del
  // día, así que el cesto se lleva la medida justa: un día vacío no deja un
  // hueco enorme y uno lleno no empuja el historial.
  readonly property int wheelCollapsed: 112
  // Geometría del VISTAZO (la tarjeta en la que se transforma el cuadro del
  // día). El listado vuelve al del panel de antes, que sí funcionaba: cada
  // evento es una FICHA con su raya de color a la izquierda, el rango de horas
  // en columna y el título con el detalle debajo. Es de solo lectura, así que la
  // ficha no se enciende al pasar el cursor ni lleva nada pulsable (para tocar
  // un evento está el gestor): lo único además de las fichas es la cabecera, su
  // filete y las dos flechas de scroll (los 23 de su pie).
  //
  // El alto lo miden estas medidas y solo estas, sin huecos ni sobras:
  //   16 + cabecera 22 + 9 + filete 1 + 10 + fichas 34 + huecos 2
  //        + [8 + pie 15] + 16
  readonly property int previewWidth: 380
  readonly property int previewMaxRows: 5
  // 34 = las dos líneas de la ficha (título y detalle) más el aire; 2 es el
  // hueco entre fichas, el mismo `spacing` que lleva la lista.
  readonly property int previewRowH: 34
  readonly property int previewRowGap: 2
  // Columna de la hora: 78, lo que miden "10:00–11:00" y "Todo el día" con aire,
  // para que los títulos de todos los eventos del día arranquen a un tiempo.
  readonly property int previewTimeW: 78
  // Suelo de la tarjeta: con un solo evento sigue siendo una tarjeta y no una
  // franja.
  readonly property int previewMinHeight: 150
  readonly property int previewHeight: {
    var total = Events.countFor(root.selectedDate)
    var r = Math.min(total, root.previewMaxRows)
    // 16 + 22 + 9 + 1 + 10 + 16 = 74, más las fichas, los huecos entre ellas y,
    // si las hay, las 23 del pie.
    var fichas = r * root.previewRowH + (r > 0 ? (r - 1) * root.previewRowGap : 0)
    return Math.max(root.previewMinHeight,
      74 + fichas + (total > root.previewMaxRows ? 23 : 0))
  }
  // Alto de la rueda con la previsualización abierta: la tarjeta más 18 px de
  // aire arriba y abajo (los vecinos se apartan y se leen en esos márgenes).
  readonly property int wheelExpanded: root.previewHeight + 36

  // Altura de la cápsula con la vista abierta: la fuente ÚNICA que comparten
  // Island.qml (el alto del estado "hoy") y PanelCatcher.qml (la silueta que se
  // excluye de su captura de clics), para que silueta y píldora no puedan
  // desincronizarse. El growth lo suavizan los Behaviors de ambos con la misma
  // curva, así que la silueta sigue al alto de la píldora punto a punto.
  readonly property int openHeight: root.todayHeight
    + (root.bandOpen ? root.bandHeight : 0)
    + (root.dayPreview && !root.bandOpen
      ? root.wheelExpanded - root.wheelCollapsed : 0)

  // ── Estado: gestor (banda) y previsualización (cuadro del día) ────────────
  // `dayExpanded`: la banda de gestión está desplegada bajo el carrusel. El
  // formulario (`editorMode`) ocupa la MISMA banda, así que abrirlo no cambia el
  // alto: son dos contenidos de un solo hueco.
  // `dayPreview`: el cuadro del día de la rueda abierto en previsualización. Son
  // EXCLUYENTES (abrir uno cierra el otro): nunca hay dos agendas a la vez y la
  // cápsula solo crece en una medida conocida.
  property bool dayExpanded: false
  property bool dayPreview: false      // previsualización abierta en la rueda
  property string editorMode: ""       // "" (cerrado) | "new" | "edit:<id>"

  readonly property bool editorOpen: root.editorMode !== ""
  readonly property bool bandOpen: root.dayExpanded || root.editorOpen
  // El editor trabaja sobre un evento (el que se edita) o sobre uno en blanco
  // para el día elegido.
  property var editingEvent: null

  // ── Calendario: mes cargado y día elegido ─────────────────────────────────
  // El mes se carga una vez al arrancar y cada vez que el día elegido se sale
  // del rango cargado (6 semanas); el carrusel, la agenda y el formulario leen
  // el día de aquí. `viewMonth` es el mes de la última carga.
  property string viewMonth: ""       // "AAAA-MM" cargado
  property string selectedDate: ""    // "AAAA-MM-DD" elegido (el del carrusel)

  readonly property var monthNames: ["enero", "febrero", "marzo", "abril", "mayo",
    "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
  readonly property var monthNamesShort: ["ene", "feb", "mar", "abr", "may", "jun",
    "jul", "ago", "sep", "oct", "nov", "dic"]
  // La semana empieza en lunes (convención española).
  readonly property var weekdayShort: ["L", "M", "X", "J", "V", "S", "D"]
  readonly property var weekdayLong: ["lunes", "martes", "miércoles", "jueves",
    "viernes", "sábado", "domingo"]

  // ── Fechas ─────────────────────────────────────────────────────────────────
  // Los cálculos están en `util/Dates.js`, no aquí: `Events.qml` necesita los
  // mismos (validar y ordenar) y los dos servicios se necesitan mutuamente, así
  // que el módulo puro es el único sitio donde pueden estar sin ciclarse. Aquí
  // solo se delegan, y se conservan los nombres porque `DateWheel` llama a
  // `Today.dateOf`.
  function pad2(n: int): string { return Dates.pad2(n) }
  function iso(d: date): string { return Dates.iso(d) }
  function dateOf(s: string): date { return Dates.dateOf(s) }
  function today(): string { return Dates.iso(new Date()) }
  function monthOf(s: string): string { return Dates.monthOf(s) }
  function addDays(s: string, n: int): string { return Dates.addDays(s, n) }
  function addMonths(ym: string, n: int): string { return Dates.addMonths(ym, n) }
  function daysInMonth(ym: string): int { return Dates.daysInMonth(ym) }
  function dayOf(s: string): int { return Dates.dayOf(s) }

  // "Hoy" / "mañana" / "el lunes" / "12 mar": la etiqueta de la agenda.
  function fmtRelative(s: string): string {
    var today = root.today()
    if (s === today) return "hoy"
    if (s === root.addDays(today, 1)) return "mañana"
    if (s === root.addDays(today, -1)) return "ayer"
    var d = root.dateOf(s)
    return root.weekdayShort[Dates.weekdayMonday0(d)] + " " + d.getDate() + " "
      + root.monthNamesShort[d.getMonth()]
  }
  // Cabecera del formulario: "Hoy · sábado 26 de septiembre".
  function fmtHeader(s: string): string {
    var d = root.dateOf(s)
    return root.fmtRelative(s) + " · " + root.weekdayLong[Dates.weekdayMonday0(d)] + " "
      + d.getDate() + " de " + root.monthNames[d.getMonth()]
  }
  // Hora por defecto al crear: la próxima media hora en punto, y el fin una
  // hora después (nunca igual al inicio: el script lo rechaza).
  function defaultStart(s: string): string {
    var n = new Date()
    if (s === root.today()) {
      var mins = Math.ceil(n.getMinutes() / 30) * 30
      n.setMinutes(mins, 0, 0)
      return root.pad2(n.getHours()) + ":" + root.pad2(n.getMinutes())
    }
    return "09:00"
  }
  function addHour(hhmm: string, minutes: int): string {
    var h = parseInt(hhmm.slice(0, 2)) * 60 + parseInt(hhmm.slice(3, 5)) + minutes
    h = ((h % 1440) + 1440) % 1440
    return root.pad2(Math.floor(h / 60)) + ":" + root.pad2(h % 60)
  }
  function eventsWord(n: int): string { return n === 1 ? "1 evento" : n + " eventos" }
  // Título del día para las cabeceras (agenda y previsualización): "Hoy · sábado
  // 26" cuando es hoy, mañana o ayer —que es cuando de verdad se mira—, el día
  // de la semana si está en el mes visible y el día largo si es de otro mes.
  function dayTitle(s: string): string {
    if (!s) return ""
    var d = root.dateOf(s)
    var long = root.weekdayLong[Dates.weekdayMonday0(d)] + " " + d.getDate()
    if (root.monthOf(s) !== root.viewMonth)
      return long + " de " + root.monthNames[d.getMonth()]
    var rel = root.fmtRelative(s)
    if (rel === "hoy" || rel === "mañana" || rel === "ayer")
      return rel.charAt(0).toUpperCase() + rel.slice(1) + " · " + long
    return long
  }

  // ── Navegación del calendario ─────────────────────────────────────────────
  // Elegir día: si cae en otro mes del que la rejilla tiene cargado, se carga
  // ese mes (así los eventos de un día del mes vecino también salen).
  function select(s: string): void {
    if (s === "") return
    root.selectedDate = s
    // NO cambia el mes en pantalla: los días vecinos que asoman en el carrusel se
    // pueden elegir sin saltar de mes. Los eventos de CUALQUIER día están ya en
    // Events, así que aquí no hay nada que recargar ni que comprobar; solo se
    // apunta el mes que se está viendo (por rueda, flechas o un `cal select` a
    // otra fecha).
    Events.loadMonth(root.monthOf(s))
  }
  function selectOffset(n: int): void { root.select(root.addDays(root.selectedDate, n)) }
  // Saltos de mes (teclado / IPC): el carrusel sigue al día elegido a través de
  // selectedDate, así que esto solo mueve el día al mismo número del mes destino
  // (recortado si el mes es más corto).
  function nextMonth(): void { root.shiftMonth(1) }
  function prevMonth(): void { root.shiftMonth(-1) }
  function shiftMonth(n: int): void {
    var ym = root.addMonths(root.viewMonth, n)
    root.goMonth(ym)
    if (root.monthOf(root.selectedDate) !== ym)
      root.select(ym + "-" + root.pad2(
        Math.min(root.dayOf(root.selectedDate), root.daysInMonth(ym))))
  }
  function goMonth(ym: string): void {
    root.viewMonth = ym
    Events.loadMonth(ym)
  }
  // "Hoy": el día de hoy y el mes que lo contiene.
  function goToday(): void {
    root.goMonth(root.monthOf(root.today()))
    root.select(root.today())
  }

  // ── La banda (agenda del día / formulario) ────────────────────────────────
  // El GESTOR (banda) lo abre el clic DERECHO en el cuadro del día del carrusel
  // —o el botón [+ Nuevo] de la agenda, que además abre el formulario—. La agenda
  // sigue al día mientras se recorre el carrusel: no se cierra al cambiar de día,
  // se va viendo la agenda de cada uno (que es justo para lo que está el
  // carrusel).
  // La PREVISUALIZACIÓN (abajo) la abre el clic NORMAL en ese mismo cuadro.
  function openDay(): void { root.dayPreview = false; root.dayExpanded = true }
  function closeDay(): void { root.dayExpanded = false }
  // El gestor (banda) y la previsualización son excluyentes: abrir uno recoge el
  // otro —incluido el formulario, que vive en la banda—, así nunca hay dos
  // agendas en pantalla ni dos medidas de crecimiento.
  function openPreview(): void {
    root.closeEditor()
    root.dayExpanded = false
    root.dayPreview = true
  }
  function closePreview(): void { root.dayPreview = false }
  function togglePreview(): void {
    if (root.dayPreview) root.closePreview()
    else root.openPreview()
  }
  function toggleDay(): void {
    // Con el formulario abierto, el clic en el cuadro lo recoge (vuelve a la
    // agenda del día, que sigue debajo).
    if (root.editorOpen) { root.closeEditor(); return }
    if (root.dayExpanded) root.closeDay()
    else root.openDay()
  }

  // ── Editor de evento (ocupa la banda) ──────────────────────────────────────
  // Abrirlo despliega la banda si estaba recogida: es su contenido, no otra
  // capa por encima, así que el alto de la cápsula no cambia.
  function openNew(): void {
    root.editingEvent = null
    root.editorMode = "new"
    root.dayPreview = false
    root.dayExpanded = true
  }
  function openEdit(ev: var): void {
    if (!ev) return
    root.editingEvent = ev
    root.editorMode = "edit:" + ev.id
    root.dayPreview = false
    root.dayExpanded = true
  }
  function closeEditor(): void {
    root.editorMode = ""
    root.editingEvent = null
    Events.clearResult()
  }

  Component.onCompleted: {
    root.selectedDate = root.today()
    root.viewMonth = root.monthOf(root.selectedDate)
    Events.loadMonth(root.viewMonth)
  }

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera): se
    // descarta cualquier OSD, banner o superficie abierta para que el pill (solo
    // visible en estado pill) pueda expandirse en esta vista.
    Surfaces.open("today")
    root.active = true
    Notifications.unreadCount = 0
    // Cada apertura vuelve a hoy y recoge la banda y la previsualización: el
    // calendario se abre "en casa" en vez de recordar el día en el que se quedó
    // hace tres días.
    root.closeEditor()
    root.dayExpanded = false
    root.dayPreview = false
    root.selectedDate = root.today()
    root.viewMonth = root.monthOf(root.selectedDate)
    Events.loadMonth(root.viewMonth)
    // Y la hora mientras el panel esté abierto: es una MIRADA, no una elección, así
    // que va como relevo sin reloj y al cerrarse vuelve a lo que hubiera (ver
    // `Faces.openHour`). Aquí y no en el `onClicked` de Island.qml porque por este
    // `open()` pasan TODAS las aperturas: el clic del pill, que es la normal, y las
    // que llegan con una fecha ya puesta —un aviso, el verbo del calendario—, que
    // si no enseñarían arriba una cuenta o una grabación en vez de la hora.
    Faces.openHour()
  }

  function close(): void {
    root.active = false
    root.closeEditor()
    root.dayExpanded = false
    root.dayPreview = false
    // Y con el panel se va la hora, que solo estaba mientras se miraba (ver
    // `Faces.openHour`). Por este `close()` pasan TODAS las salidas —el clic de
    // fuera, Escape y las demás superficies al abrirse—, y es el único sitio donde
    // se sabe que el panel se ha cerrado de verdad, que es lo único que puede
    // saber cuándo se acaba un relevo sin reloj.
    Faces.closeHour()
  }

  function toggle(): void {
    if (root.active) root.close()
    else root.open()
  }
}
