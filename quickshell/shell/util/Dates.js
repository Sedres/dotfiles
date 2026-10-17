.pragma library

// Fechas locales de la shell, en JS puro, sin singletons.
//
// Existe como módulo aparte (y no como más métodos de un servicio) porque
// `services/Today.qml` y `services/Events.qml` se necesitan mutuamente: hoy
// pregunta a Events cuántos eventos hay, y Events tiene que validar y ordenar
// fechas. Si uno llamara al otro por su nombre de Singleton, la instanciación
// cruzaría; un `.js` no tiene estado ni ciclo de vida, así que ambos lo
// importan sin problema. Lo puro vive aquí; lo que depende de ajustes (los
// nombres de mes, la paleta) se queda en el servicio que lo usa.
//
// REGLA DE ORO, la misma de antes: las fechas se construyen SIEMPRE con
// `new Date(año, mes-1, día)`, nunca con `new Date("2026-09-26")`. La cadena
// ISO se interpreta en UTC, así que en un huso al oeste se desplaza un día y
// todo el calendario se descuadra. Los accessores (`getFullYear`, `getMonth`,
// `getDate`) son locales, que es lo que se quiere.
//
// Convenciones del repo: semanas que empiezan en lunes, fechas como
// "AAAA-MM-DD", meses como "AAAA-MM", horas como "HH:MM" 24 h.

// "07" a partir de 7. Para números de 1 o 2 cifras.
function pad2(n) {
  return n < 10 ? "0" + n : "" + n
}

// Date -> "AAAA-MM-DD" (local).
function iso(d) {
  return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
}

// "AAAA-MM-DD" -> Date local. Cadena corta o vacía: hoy (como antes, para que
// un dato corrupto no rompa la vista).
function dateOf(s) {
  if (!s || s.length < 10) return new Date()
  return new Date(parseInt(s.slice(0, 4)), parseInt(s.slice(5, 7)) - 1, parseInt(s.slice(8, 10)))
}

// Date -> "AAAA-MM-DD HH:MM" (local). Es el sello de `created`/`updated` de la
// agenda: NO usar toISOString(), que es UTC y dejaría la hora desplazada.
function stamp(d) {
  return iso(d) + " " + pad2(d.getHours()) + ":" + pad2(d.getMinutes())
}

// Sello de ahora mismo, para `created`/`updated`.
function nowStamp() {
  return stamp(new Date())
}

// Día del mes (1..31) de un "AAAA-MM-DD".
function dayOf(s) {
  return parseInt(s.slice(8, 10))
}

// "AAAA-MM-DD" -> "AAAA-MM".
function monthOf(s) {
  return s ? s.slice(0, 7) : ""
}

// "AAAA-MM" -> "AAAA-MM", avanzando (o retrocediendo) n meses. Se ancla en el
// día 1 a propósito: sumar meses sobre un día 29-31 daría fechas imposibles
// ("2026-02-31" -> 3 de marzo).
function addMonths(ym, n) {
  var d = dateOf(ym + "-01")
  d.setDate(1)
  d.setMonth(d.getMonth() + n)
  return d.getFullYear() + "-" + pad2(d.getMonth() + 1)
}

// Días que tiene el mes ("AAAA-MM").
function daysInMonth(ym) {
  var d = dateOf(ym + "-01")
  d.setMonth(d.getMonth() + 1)
  d.setDate(0)
  return d.getDate()
}

// "AAAA-MM-DD" +/- n días -> "AAAA-MM-DD".
function addDays(s, n) {
  var d = dateOf(s)
  d.setDate(d.getDate() + n)
  return iso(d)
}

// Día de la semana con LUNES = 0. `getDay()` de JS cuenta desde domingo, así
// que se rota: (domingo=0 -> 6, lunes=1 -> 0).
function weekdayMonday0(d) {
  return (d.getDay() + 6) % 7
}

// Rango [desde, hasta] de la rejilla de 6x7 (6 semanas de lunes a domingo,
// 42 celdas) que contiene el mes "AAAA-MM". Incluye los días del mes vecino
// que asoman en la rejilla, que es justo lo que hay que pintar.
function monthSpan(ym) {
  var d = dateOf(ym + "-01")
  d.setDate(d.getDate() - weekdayMonday0(d))     // lunes de esa semana
  var from = iso(d)
  d.setDate(d.getDate() + 6 * 7 - 1)
  return { from: from, to: iso(d) }
}

// ¿Es un "AAAA-MM-DD" REAL? No basta el formato: "2026-02-30" lo pasa un regex
// y no existe. Se comprueba con Date, que normaliza al 2 de marzo.
function validDate(s) {
  if (!s || s.length !== 10) return false
  if (s.charAt(4) !== "-" || s.charAt(7) !== "-") return false
  for (var i = 0; i < 10; i++) {
    if (i === 4 || i === 7) continue
    var c = s.charCodeAt(i)
    if (c < 48 || c > 57) return false
  }
  var d = dateOf(s)
  return iso(d) === s
}

// ¿Es un "HH:MM" 24 h de verdad (00:00..23:59)? Los cuatro tienen que ser
// dígitos: `parseInt("5a")` devuelve 5 sin quejarse, así que sin esta comprobación
// "09:5a" pasaba por una hora válida.
function validTime(s) {
  if (!s || s.length !== 5 || s.charAt(2) !== ":") return false
  for (var i = 0; i < 5; i++) {
    if (i === 2) continue
    var c = s.charCodeAt(i)
    if (c < 48 || c > 57) return false
  }
  var h = parseInt(s.slice(0, 2), 10)
  var m = parseInt(s.slice(3, 5), 10)
  return h >= 0 && h <= 23 && m >= 0 && m <= 59
}

// ¿Es un "AAAA-MM" con mes 1..12?
function validMonth(ym) {
  if (!ym || ym.length !== 7 || ym.charAt(4) !== "-") return false
  var y = parseInt(ym.slice(0, 4), 10)
  var m = parseInt(ym.slice(5, 7), 10)
  if (isNaN(y) || isNaN(m)) return false
  return m >= 1 && m <= 12
}

// Duración en ms -> "mm:ss", y "h:mm:ss" a partir de una hora. Lo usan Chrono
// (temporizador) y Record (grabador) para que la cuenta se lea igual en los
// dos. Vive aquí y no copiado en cada servicio: un `.js` no tiene estado ni
// ciclo de vida, así que no crea el acoplamiento entre singletons que sí
// crearía llamar de un servicio al otro.
function fmtDur(ms) {
  var total = Math.max(0, Math.floor(ms / 1000))
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  return h > 0 ? h + ":" + pad2(m) + ":" + pad2(s) : pad2(m) + ":" + pad2(s)
}

// Duración en ms -> "mm:ss", y "h:mm" a partir de una hora (sin segundos).
// Para extremos de barra donde el total y lo que queda se leen como
// duraciones, no como una cuenta que salta: se recorta a minutos.
function fmtShort(ms) {
  var total = Math.max(0, Math.floor(ms / 1000))
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  return h > 0 ? h + ":" + pad2(m) : pad2(m) + ":" + pad2(s)
}
