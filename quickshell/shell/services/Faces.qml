pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Qué cara enseña el pill (services: `Faces`).
//
// TRES CARAS Y UNA ELECCIÓN: 0 la hora, 1 la grabación, 2 el temporizador. La
// rueda no las recorre en un círculo cualquiera: las anda por una LÍNEA y en el
// sentido que marca el gesto, y saltando las que no existen en este momento. Con
// una sola cuenta en marcha son dos pasos y con las dos a la vez tres. Lo que se
// ve es `shown`; `face` es la elección.
//
// ENCENDER LA PONE: al arrancar la cuenta o la grabación, esa cara se pone, haya
// antes una elección o no, y se queda mientras esa unidad siga viva. Sin eso,
// poner la hora a mano y encender después no se notaba: el pill se quedaba en el
// reloj con la cuenta corriendo detrás. Y la elección de la rueda NO sobrevive a
// un encendido —se la lleva lo que arranca—, porque lo que se ha pedido mirar es
// lo que acaba de empezar; lo que sí sobrevive es el ✓ del grabador, que al
// expirar vuelve a donde hubiera.
//
// POR QUÉ UN SERVICIO Y NO DOS BANDAS: antes cada servicio tenía la suya —el
// grabador un `face` de 0 a 1 que movía la rueda, y el temporizador la suya
// puesta mientras hubiera cuenta—, y con los dos a la vez no había nada que
// elegir: la del cronómetro estaba forzada y desde ella no se volvía nunca a
// la hora. Dos banderas, una por servicio, no pueden decir «la tercera».
//
// Y POR QUÉ AQUÍ Y NO EN ISLAND.QML: la cara no la empuja solo la vista. También
// la empujan los dos servicios —al encender, cada uno con la suya, y al parar el
// grabador con su ✓ de tres segundos—, y un servicio no puede llamar a un
// componente —Island vive en la capa de cada pantalla y el sentido de la
// dependencia sería el equivocado—, así que el estado vive aquí e Island.qml
// solo lo lee.
//
// LA MUEVEN CINCO, Y SOLO CINCO: tres del usuario —la rueda, el clic que abre el
// pill y el encendido de la cuenta o de la grabación, que por eso mandan sobre
// cualquier cosa automática— y dos de la shell: el ✓ del grabador, que se acorta
// solo, y la caída a la de por defecto cuando la cara elegida deja de existir.
// Nada más, que es lo que hace falta para que el pill no se mueva solo mientras
// uno está mirándolo.
//
// Y ABRIR EL PANEL ES LO ÚNICO QUE NO ELIGE: el clic del pill, que es la vía
// normal de abrirlo, pone la hora como un relevo SIN RELOJ que dura lo que el
// panel esté abierto, y al cerrarse vuelve a lo que hubiera (ver `openHour`). La
// rueda y los dos encendidos sí eligen, y por eso su elección se queda; abrir el
// panel solo enseña la hora mientras se la está mirando. El ✓ del grabador es el
// único relevo que se acaba solo.
Singleton {
  id: root

  // 0 = la hora · 1 = la grabación · 2 = el temporizador · -1 = «lo que esté
  // pasando», o sea, que aún no ha elegido nadie.
  //
  // El -1 NO es un valor de la lista: es el modo en que el pill se apaña y
  // enseña la cara de lo que hay en marcha, que es lo que quiere casi siempre
  // (la grabación manda porque es lo único que se puede perder, luego la cuenta
  // y por último la hora) y lo que deja el pill exactamente como estaba antes de
  // que existieran las caras del grabador y del temporizador.
  property int face: -1

  // A dónde vuelve un relevo cuando expira: la elección que había, o -1 si no
  // había ninguna. Sin esto el pill se movería solo al terminar la grabación (el
  // ✓ pone la cara de la grabación y, al expirar, se caería a la de por
  // defecto), pisando lo que hubiera elegido quien esté mirando.
  property int prev: -1

  // La cara de un relevo en curso, o -1. Va aparte de `face` porque un relevo
  // PUEDE señalar una cara que ya no existe: el ✓ de fin se enseña con la
  // grabación apagada, y por eso vive aquí y no en la elección.
  property int relay: -1

  // Si el relevo de ahora tiene reloj o no. El ✓ del grabador se acorta solo y
  // el de la hora del panel espera a que se cierre (ver `openHour`): se acaban
  // de manera distinta y los termina gente distinta —el `Timer` de aquí y
  // `closeHour()`—, así que hace falta distinguirlos en vez de dar por hecho que
  // cualquier relevo se acaba con `endRelay()`.
  property bool held: false

  readonly property bool rec: Record.active
  readonly property bool chrono: Chrono.active

  // Qué caras existen ahora. La de la grabación solo mientras hay algo que
  // grabar: la cuenta congelada de una grabación ya cerrada no es una cara que
  // valga la pena, y su ✓ son tres segundos por un relevo, no una cara entera.
  function exists(f: int): bool {
    if (f === 0) return true
    if (f === 1) return root.rec
    if (f === 2) return root.chrono
    return false
  }

  // La LÍNEA de caras, en el orden en que las anda la rueda: grabación →
  // temporizador → hora. Es el mismo orden que la prioridad automática, porque es
  // el mismo criterio: primero lo que se puede perder (la grabación, que no
  // avisa de que se ha quedado sin hacer), luego la cuenta y la hora al final, que
  // es el estado de reposo. Hacia delante se baja por la línea —de lo más urgente
  // a lo más quieto— y al llegar a la hora se vuelve a empezar por la grabación.
  // Que el número de cada cara NO siga ese orden es lo único que hace que esta
  // lista haga falta: los números nacieron cuando solo había dos caras y son los
  // que usan `Record.state()` y el IPC.
  readonly property var linea: [1, 2, 0]

  // La cara de por defecto es la primera de la línea que existe, o sea la misma
  // prioridad que el modo automático. Se saca de `linea` y no se escribe aparte
  // para que las dos cosas no puedan separarse: si la línea cambiasse y el modo
  // automático se quedara, el pill enseñaría una cosa y caería a otra.
  readonly property int fallback: root.linea.find(root.exists)

  // Lo que se ve de verdad, que no siempre es `face`: mientras hay relevo se ve
  // la cara del aviso, y una elección cuyo sujeto ha desaparecido deja de
  // mandar (se ve la de por defecto) sin que eso sea una decisión: la decisión
  // sigue siendo de quien la tomó, y por eso esto es una lectura y no una
  // asignación.
  readonly property int shown: root.relay >= 0 ? root.relay
    : (root.exists(root.face) ? root.face : root.fallback)

  // La rueda: un paso por la línea hacia delante (`dir` >= 0) o hacia atrás, a
  // la cara siguiente que EXISTA. Saltar las que no hay es la mitad del
  // trabajo: con una sola cuenta en marcha la línea son dos pasos, así que dos
  // gestos seguidos en el mismo sentido se quedan en la misma cara en vez de
  // rodearla, que es lo único razonable cuando no hay una tercera que enseñar.
  //
  // Se sale de `shown` y no de `face` para que el paso siga siendo el que toca
  // desde lo que se ve, aunque la elección de fondo sea el -1. El gesto lo traga
  // igual el MouseArea del pill, que es su dueño.
  function move(dir: int): void {
    const l = root.linea
    const total = l.length
    const paso = dir >= 0 ? 1 : -1
    // La hora está en la línea siempre y el resto solo si están, así que con nada
    // en marcha el único destino es la cara que ya se ve: de ahí no se hace nada,
    // que es lo que no hay a dónde ir. Y sin tocar `face` a propósito, porque
    // apuntarse la hora sin haberla pedido dejaría el pill clavado en el reloj
    // para lo que venga después, y una grabación que empiece luego enseñaría su
    // cara solo el rato del ✓.
    const desde = root.shown
    let i = l.indexOf(desde)
    if (i < 0) i = 0
    for (let n = 1; n <= total; n++) {
      // El segundo `%` es por el signo: en JS `(-1) % 3` sale -1, no 2.
      const f = l[((i + paso * n) % total + total) % total]
      if (root.exists(f)) {
        if (f !== desde)
          root.pick(f)
        return
      }
    }
  }

  // Apuntarse una cara, y el único sitio por donde se hace: la rueda acaba aquí,
  // el clic del pill entra por `hour()`, los dos servicios al encender (`Chrono`
  // con la cuenta, `Record` con la grabación) y el verbo `face hora|rec|timer`
  // también. Se lleva por delante el relevo porque quien elige o enciende está
  // mirando, y lo que quiere es lo que está pidiendo, no el aviso que se le
  // interpuso.
  function pick(f: int): void {
    if (root.relay >= 0)
      root.endRelay()
    root.face = f
  }

  // Poner la hora como ELECCIÓN, que es lo que pide el verbo `face hora`: el pill
  // se queda en el reloj hasta que alguien mueva la rueda o encienda algo. El
  // clic del pill NO pasa por aquí (ver `openHour`): enseñar la hora no es
  // apuntarse la hora.
  function hour(): void {
    root.pick(0)
  }

  // Abrir el pill es mirar la hora, y mirarla es solo mientras se mira: la hora la
  // pone el PANEL al abrirse (`Today.open()`) como un relevo SIN RELOJ, que no se
  // acaba solo sino al cerrarse el panel. Así el pill en reposo vuelve a lo que
  // hubiera —la grabación si hay una grabación, la cuenta si hay cuenta— y se
  // sigue con lo que estaba, en vez de quedarse clavado en el reloj con algo
  // corriendo detrás.
  //
  // Por eso no es un `pick()` ni un `reconcile()`: no elige, y tampoco pregunta
  // si la cara elegida existe; dice «esta, mientras esté abierto». Y si con el
  // panel abierto alguien elige o enciende algo, ese `pick()` se lleva el relevo
  // por delante como a cualquier otro, que es justo lo que tiene que pasar: lo
  // que se enciende es lo que se ha pedido mirar.
  function openHour(): void {
    root.relayTo(0, 0)
  }

  // El panel se ha cerrado, así que la hora se va con él. El guardia de `held`
  // no es de adorno: si al cerrar un panel se acabara cualquier relevo, abrir y
  // cerrar la vista «hoy» con el IPC podría borrar el ✓ de una grabación recién
  // terminada, y eso sí sería quitarle la cara a alguien sin que lo hubiera
  // pedido. Lo llama `Today.close()`, que es por donde pasan TODAS las salidas de
  // ese panel: el clic de fuera, Escape y las demás superficies al abrirse.
  function closeHour(): void {
    if (!root.held)
      return
    root.endRelay()
  }

  // Un relevo: la cara se pone un rato y vuelve sola a donde estaba. Lo usan el
  // grabador, para el ✓ de fin —3 s, con la grabación ya apagada—, y la vista «hoy»,
  // para la hora de su panel. El arranque no lo necesita: encender ya pone la cara.
  //
  // `ms` a 0 (o menos) es un relevo SIN RELOJ: no se acaba solo y lo termina quien
  // lo abrió, que es lo único que puede saber cuándo se cierra un panel.
  function relayTo(f: int, ms: int): void {
    root.prev = root.face
    root.relay = f
    root.held = ms <= 0
    if (root.held) {
      relayTimer.stop()
      return
    }
    relayTimer.interval = ms
    relayTimer.restart()
  }

  // Terminar un relevo antes de tiempo —la rueda, un clic, el descarte del ✓ o
  // porque lo que anunciaba dejó de existir—: el aviso fuera y se vuelve a la
  // elección de fondo, que es lo que había antes de que el relevo la tapara.
  //
  // Es pública y no `clear()` porque NO tira la elección: quien descarta el ✓ es
  // el grabador, y `Record.start()` descarta el ✓ anterior cada vez que se
  // empieza a grabar otra vez, así que con `clear()` una cara elegida con la
  // rueda se perdía sin que nadie hubiera vuelto a tocar la rueda.
  //
  // Sin relevo en curso no hace nada, y el guardia no es de adorno: `prev` es
  // de memoria, del último relevo que hubo, así que restaurarlo sin que haya
  // relevo devolvería el pill a una elección vieja. Justo lo que pasaba al
  // descartar el ✓, que llegaba aquí con el relevo ya acabado.
  function endRelay(): void {
    if (root.relay < 0)
      return
    relayTimer.stop()
    root.held = false
    root.relay = -1
    root.face = root.prev
    // Y al volver se reacomoda, porque lo restaurado puede no existir ya: el ✓
    // se sostiene con la grabación ya apagada, así que la cara que el encendido
    // dejó puesta se ha ido con ella, y quedarse apuntando a ella sería una
    // elección que ya no señala nada. Sin esto lo arreglaría el próximo
    // `reconcile()`, pero no tiene por qué venir ninguno.
    root.reconcile()
  }

  // Olvidar la elección y el aviso: el pill vuelve a enseñar lo que esté
  // pasando. No lo llama nadie de la shell más que el IPC (`face auto`): es la
  // manera de volver al estado de partida sin haber movido la rueda, y por eso no
  // es lo que hace el descarte del ✓, que solo se lleva el aviso.
  function clear(): void {
    root.endRelay()
    root.face = -1
  }

  Timer {
    id: relayTimer
    onTriggered: root.endRelay()
  }

  // Diagnóstico por IPC (`face state`): qué se ve, qué se eligió y qué caras
  // existen. Es lo primero que hay que mirar si la rueda «no hace nada», porque
  // puede que no haya a dónde moverse: con nada en marcha la línea se queda en
  // la hora y eso es lo correcto, no un fallo.
  function state(): string {
    return "cara=" + (root.shown === 1 ? "rec" : (root.shown === 2 ? "timer" : "hora"))
      + " elegida=" + (root.face < 0 ? "auto" : root.face)
      + " linea=rec>timer>hora"
      + " relevo=" + (root.relay < 0 ? "-" : (root.held ? root.relay + "!" : root.relay))
      + " rec=" + (root.rec ? 1 : 0)
      + " timer=" + (root.chrono ? 1 : 0)
  }

  // Al desaparecer una cara, al modo automático: una elección que se queda sin
  // objeto no sigue mandando, y es el caso raro (grabación parada, cuenta
  // cancelada) en el que el pill tiene que volver a lo que pase por su cuenta.
  function reconcile(): void {
    if (root.relay >= 0) {
      // Un aviso solo aguanta si lo que anuncia sigue en pie. La excepción es el
      // ✓ de fin: la grabación ya está apagada y su cara se sostiene sola tres
      // segundos, que es justo para lo que existe el aviso.
      if (root.relay === 1 && Record.finished)
        return
      if (root.exists(root.relay))
        return
      root.endRelay()
    }
    if (root.face >= 0 && !root.exists(root.face))
      root.face = -1
  }

  // Cada cara se cae con su propio `active`, así que las dos orejas llaman al
  // mismo `reconcile()`: cada una comprueba la suya y, si falta, se aparta.
  Connections {
    target: Record
    function onActiveChanged() { root.reconcile() }
  }

  Connections {
    target: Chrono
    function onActiveChanged() { root.reconcile() }
  }
}
