pragma Singleton

import Quickshell

// Filtro de pulsaciones repetidas para los pasos de volumen y brillo.
//
// Por qué existe: algunos teclados y el compositor pueden entregar la misma
// tecla dos veces por pulsación (dos IPC seguidos, o un autorepeat que se cuela
// entre el keydown y el keyup). Sin este filtro, un solo dedo baja dos pasos.
//
// Por qué es un singleton y no una función suelta: el filtro NECESITA estado
// (cuándo fue el último paso y hacia dónde iba), y ese estado tiene que ser
// independiente por tecla. Un módulo `.js` con variables de nivel de módulo
// compartiría un único estado entre todos los que lo importan, y entonces "subir
// el volumen" seguido de "subir el brillo" dentro de 160 ms se comería el
// segundo paso: un bug invisible y difícil de reproducir. Por eso el estado vive
// aquí, en un mapa indexado por clave.
Singleton {
  id: guard

  // 160 ms. Es más o menos lo que tarda un dedo en repetir de verdad. Por debajo
  // se filtran los dobles; por encima se filtran pulsaciones legítimas de dos
  // dedos. Medido, no elegido.
  readonly property real window: 0.16

  // clave -> { t: <segundos>, up: <bool> }. Se reasigna el objeto entero en vez
  // de mutarlo, para que el cambio sea un cambio de propiedad de verdad y no
  // dependa de que QML detecte mutaciones internas de un `var`.
  property var _last: ({})

  // Devuelve true si el paso CUENTA (y queda anotado como el último), false si
  // es el eco de otro y hay que ignorarlo. `key` separa los relojes: "volume" y
  // "brightness" no se estorban entre sí.
  function allow(key: string, up: bool): bool {
    var now = Date.now() / 1000
    var prev = guard._last[key]
    if (prev !== undefined && prev.up === up && now - prev.t < guard.window) return false
    // OJO: la copia tiene que LLEVARSE las otras claves. Este mapa no es un
    // registro del último paso, es un registro del último paso DE CADA TECLA:
    // aquí se rompe si se sustituye por un objeto de una sola entrada, porque un
    // paso de volumen borraría el reloj del brillo y el siguiente ajuste de
    // brillo se colaría sin filtrar. (La copia es superficial porque las
    // entradas nunca se mutan, solo se reemplazan.)
    var next = {}
    for (var k in guard._last) {
      next[k] = guard._last[k]
    }
    next[key] = { "t": now, "up": up }
    guard._last = next
    return true
  }
}
