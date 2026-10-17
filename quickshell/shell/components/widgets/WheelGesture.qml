import QtQuick

// La rueda no es un evento: es un GESTO. El ratón da un solo evento por muesca
// (`angleDelta` de 120), pero un touchpad manda una ráfaga de microcortes
// mientras el dedo se mueve —un swipe de tres centímetros llega como treinta
// eventos de tres—, así que el código que actúa en cada evento hace treinta cosas
// de golpe: conmutar una cara treinta veces termina donde le da, y avanzar un día
// treinta días. Aquí lo que se cuenta es el gesto entero, no sus trozos.
//
// Dos formas, porque son dos cosas distintas:
//   · `pulso` → un paso por gesto, CON SU SIGNO. Para lo que anda por una línea
//     de tres y no se puede saltar (la cara del pill): dos pasos en el mismo
//     gesto se anulan, así que el usuario no ve un cambio sino un parpadeo que
//     acaba como le ha salido; y bajar tiene que acabar en un sitio distinto de
//     subir, así que el signo no se puede perder por el camino.
//   · `pasos` → un salto por diente. Para lo que AVANZA y de varios en varios
//     (el día del carrusel): un dedo que va largo de verdad pasa dos o tres, que
//     es lo que espera cualquiera que scrollea, y con el ratón una muesca sigue
//     siendo un día.
//
// El umbral es 120 porque es LA muesca del ratón: con rueda el comportamiento no
// cambia, y con touchpad hace falta un movimiento de verdad (unos milímetros de
// dedo) en vez de un roce que se cuela al pasar el cursor por encima.
QtObject {
  id: root

  // Cuánto tiene que moverse el eje para que el gesto cuente.
  property real umbral: 120
  // El gesto se da por acabado cuando el eje lleva este silencio, y entonces se
  // rearma solo. Sin temporizador, como casi todo en la shell: se comprueba en el
  // evento siguiente contra la marca del anterior, así que un dedo que para a
  // mitad de un swipe largo no lo parte en dos gestos a medias.
  //
  // Es lo que hace que dos muescadas seguidas en menos de este tiempo cuenten
  // como una sola. Con el dedo es justo lo que se busca, y con el ratón es un
  // intercambio razonable: dos muescadas tan seguidas no se distinguen de un
  // gesto largo, y para probar un conmutar tampoco hace falta ir más rápido.
  property int silencioMs: 350

  property real _acc: 0      // delta con signo del gesto: se gasta de golpe en
                             //   `pulso` y por muescas en `pasos`
  property string _eje: "y"  // eje del gesto en curso
  property bool _usado: false// el pulso de este gesto ya está gastado
  property bool _hecho: false// este gesto ya dio un paso: el eje queda fijo
  property real _ax: 0       // magnitud acumulada en horizontal, mientras se elige
  property real _ay: 0
  property real _t: 0        // marca del último evento

  function _marca(): void {
    var t = Date.now()
    if (root._t > 0 && t - root._t > root.silencioMs) {
      root._acc = 0
      root._eje = "y"
      root._usado = false
      root._hecho = false
      root._ax = 0
      root._ay = 0
    }
    root._t = t
  }

  // Los dos ejes del evento, con la jerarquía de `angleDelta` primero: es lo que
  // manda el ratón y lo que niri envía por `axis_value120`. Se cae a `pixelDelta`
  // para lo que solo manda píxeles, que con el umbral en 120 cuenta igual (un
  // píxel sigue siendo un píxel y el gesto sigue midiéndose en unidades sueltas).
  function _ejes(w) {
    var ax = Number(w.angleDelta.x) || 0
    var ay = Number(w.angleDelta.y) || 0
    if (ax === 0 && ay === 0) {
      ax = Number(w.pixelDelta.x) || 0
      ay = Number(w.pixelDelta.y) || 0
    }
    return { x: ax, y: ay }
  }

  // El delta con signo de este gesto, con el EJE YA ELEGIDO, que es la parte que
  // las dos formas comparten.
  //
  // `invertirX` es para las ruedas que llegan al revés en horizontal: el
  // contenido sigue a los dedos, así que llevar el dedo a la izquierda enseña lo
  // de la derecha —que es el día siguiente—, y el `angleDelta` horizontal llega
  // con el signo cambiado.
  // `real`, no `number`: `number` no es un tipo de QML, así que la anotación se
  // ignoraba y la función se quedaba sin tipo de retorno declarado.
  function _delta(w, invertirX: bool): real {
    var e = root._ejes(w)
    // El eje se elige ACUMULADO, no evento a evento, y se fija en cuanto el gesto
    // da su primer paso. Mirado por evento, un dedo en diagonal reparte el
    // movimiento entre los dos ejes y la elección cambiaría a cada coup: un paso
    // hacia delante y otro hacia atrás se anulan y el gesto se ve como que no hace
    // nada, que es justo lo que hay que evitar. Acumulado, el gesto entero va a
    // donde va. Y no se fija hasta que ha dado un paso, para que un roce al
    // empezar el swipe no decida el eje del resto.
    if (!root._hecho) {
      root._ax += Math.abs(e.x)
      root._ay += Math.abs(e.y)
      root._eje = root._ax >= root._ay ? "x" : "y"
    }
    var d = root._eje === "x" ? e.x : e.y
    if (invertirX && root._eje === "x")
      d = -d
    return d
  }

  // UN paso por gesto, CON SU SIGNO: 0 = el gesto no cuenta, +1 = hacia delante
  // (rueda abajo, dedo a la derecha) y -1 = hacia atrás. El signo es el de lo
  // ACUMULADO y no el del evento suelto, para que un dedo que empieza al revés no
  // se dé la vuelta a medio swipe.
  function pulso(w, invertirX: bool): int {
    root._marca()
    root._acc += root._delta(w, invertirX)
    if (root._usado || Math.abs(root._acc) < root.umbral)
      return 0
    root._usado = true
    root._hecho = true
    var s = root._acc < 0 ? -1 : 1
    root._acc = 0
    return s
  }

  // Cuántos dientes ha hecho este gesto, con su signo.
  function pasos(w, invertirX: bool): int {
    root._marca()
    var d = root._delta(w, invertirX)
    root._acc += d
    var n = 0
    while (Math.abs(root._acc) >= root.umbral) {
      var s = root._acc < 0 ? -1 : 1
      root._acc -= s * root.umbral
      n += s
    }
    if (n !== 0)
      root._hecho = true
    return n
  }
}
