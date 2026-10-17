pragma Singleton

import Quickshell
import Quickshell.Bluetooth
import QtQuick

import qs.services

// Cuidador del Poly Voyager Legend 50. Sustituye a scripts/bt-poly-watcher.sh,
// que era un bucle bash con un `bluetoothctl` por vuelta, un pidfile para no
// duplicarse y un log aparte en /tmp. Aquí el ciclo es el propio servicio: un
// Singleton no se puede instanciar dos veces, así que el pidfile sobra.
//
//  - Escanea en ventanas cortas (`BluetoothAdapter.discovering`) y, si el Poly
//    no aparece, respira largo para no martillear la radio.
//  - Lo ve SIN vincular: `pair()`. Al confirmarse, la vuelta siguiente le hace
//    trust + connect (el script lo hacía en la misma iteración, con un
//    `bluetoothctl info` de comprobación).
//  - Lo ve YA vinculado: solo reconecta si aparece desconectado.
//  - Si dos emparejamientos seguidos no cuajan, borra el objeto (`forget()`) y
//    vuelve a empezar limpio: un bonding a medias deja el dispositivo en un
//    estado del que `pair()` ya no sale. Es el "remove; sleep 1; pair" del
//    script.
//  - Respeta el apagado deliberado: con `Settings.btPower === false` no escanea
//    ni fuerza power on, igual que el script. El estado del adaptador (power,
//    pairable, discoverable) lo aplica services/BtState, no este servicio.
//
// El rastro va al log de la shell, nada de ficheros sueltos en /tmp:
//   /run/user/$(id -u)/quickshell/by-id/*/log.qslog
Singleton {
  id: watch

  // Texto que se busca en el nombre anunciado (TARGET del script). Con "poly"
  // salen tanto el Voyager Legend 50 como el Voyager Focus.
  property string target: "poly"

  // ── Ritmo del ciclo (segundos) ─────────────────────────────────────────────
  property int sweepSeconds: 20      // respiro entre ventanas de escaneo
  property int scanSeconds: 8        // duración de cada ventana
  property int offSeconds: 60        // BT apagado a propósito: se comprueba poco
  property int noAdapterSeconds: 30  // BlueZ aún no ha publicado el adaptador

  // Emparejamientos intentados sin éxito seguidos. Al llegar al tope se borra
  // el objeto en vez de reintentar (ver cabecera).
  property int pendingPairs: 0
  property int maxPendingPairs: 2

  // Último aviso emitido, para no repetir la misma línea cada vuelta.
  property string _lastNote: ""

  function _note(msg: string): void {
    if (watch._lastNote === msg) return
    watch._lastNote = msg
    console.log("BtWatch: " + msg)
  }

  // BlueZ puede aún no haber publicado el adaptador (llega por D-Bus y a
  // veces tarda) o habérselo llevado el autosuspend. En ambos casos se espera
  // a la siguiente vuelta en vez de insistir.
  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property bool ready: watch.adapter !== null && watch.adapter.enabled

  // ── Bucle ──────────────────────────────────────────────────────────────────
  // El script pedía `power on` + `pairable on` en cada vuelta; eso lo hace
  // BtState a partir de Settings.btPower, así que aquí no se toca. El
  // discoverable se asegura aquí porque BlueZ sí lo baja entre discoveries.
  function _begin(): void {
    // Antes de leer settings.json, `btPower` es el valor por defecto (true):
    // escanear entonces sería contrario a un apagado deliberado. Se espera a
    // que Settings termine de cargar (BtState hace lo mismo para no pisar).
    if (!Settings.loaded) {
      watch.wait(5)
      return
    }
    if (!Settings.btPower) {
      watch._stopScanning()
      // Vaciar el aviso anterior: al volver a encender queremos que el primer
      // problema real se cuente otra vez.
      watch._lastNote = ""
      watch.wait(watch.offSeconds)
      return
    }
    if (!watch.ready) {
      watch._note("sin adaptador utilizable; esperando a BlueZ")
      watch.wait(watch.noAdapterSeconds)
      return
    }
    if (!watch.adapter.discoverable) watch.adapter.discoverable = true
    watch.adapter.discovering = true
    window.restart()
  }

  // Ventana de escaneo agotada: se cierra y se decide.
  function _end(): void {
    watch._stopScanning()
    watch._act()
    watch.wait(watch.sweepSeconds)
  }

  function _stopScanning(): void {
    window.stop()
    const ad = watch.adapter
    if (ad !== null && ad.discovering) ad.discovering = false
  }

  // (Los identificadores de objeto no pueden empezar en mayúscula: los relojes
  // se llaman `rest` y `window`, no `Rest`/`Window`, que además chocarían con
  // los tipos de QtQuick.)

  // Programa la siguiente vuelta (intervalo en segundos). Se asigna SIEMPRE
  // antes de arrancar, así que la primera vez (3 s, para recoger el Poly si ya
  // estaba en el aire) no se repite.
  function wait(seconds: int): void {
    rest.interval = 1000 * seconds
    rest.restart()
  }

  function _act(): void {
    const d = watch._find()
    if (d === null) {
      watch._note('"' + watch.target + '" no visto en la ventana de escaneo')
      return
    }
    const addr = String(d.address)
    if (d.paired) {
      watch.pendingPairs = 0
      if (!d.trusted) {
        d.trusted = true
        watch._note(addr + ": confiado")
      }
      if (!d.connected) {
        d.connect()
        watch._note(addr + ": reconectando")
      } else {
        watch._note(addr + ": vinculado y conectado")
      }
      return
    }
    if (watch.pendingPairs >= watch.maxPendingPairs) {
      watch._note(addr + ": bonding a medias, se borra y se reintenta limpio")
      d.forget()
      watch.pendingPairs = 0
      return
    }
    watch.pendingPairs++
    watch._note(addr + ": emparejando (intento " + watch.pendingPairs + ")")
    // El script necesitaba `--agent NoInputNoOutput` porque cada `bluetoothctl`
    // era un proceso nuevo, con su agente efímero. Aquí el agente vive en la
    // shell y el emparejamiento es una llamada asíncrona sobre un dispositivo
    // que ya existe, así que no hace falta aparte.
    d.pair()
  }

  // Busca el dispositivo por nombre o alias, sin distinguir mayúsculas.
  // OJO: `Bluetooth.devices` no expone `count` (sale `undefined`); la lista es
  // `.values`.
  function _find(): var {
    const t = watch.target.toLowerCase()
    const lista = Bluetooth.devices.values
    for (let i = 0; i < lista.length; ++i) {
      const d = lista[i]
      const nombre = ((d.name !== undefined ? d.name : "") + " " +
                      (d.deviceName !== undefined ? d.deviceName : "")).toLowerCase()
      if (nombre.indexOf(t) >= 0) return d
    }
    return null
  }

  // ── Relojes ────────────────────────────────────────────────────────────────
  // Dos en vez de uno con intervalo variable: el de espera marca el ritmo del
  // bucle y el de ventana cierra el escaneo. Ninguno arranca solo (running
  // false): los pone el servicio, que es quien conoce el estado.
  Timer {
    id: rest
    interval: 3000
    repeat: false
    running: false
    onTriggered: watch._begin()
  }

  Timer {
    id: window
    interval: 1000 * watch.scanSeconds
    repeat: false
    running: false
    onTriggered: watch._end()
  }

  // Apagar el BT a mitad de escaneo cierra la ventana ya: no interesa esperar a
  // que se agote para apagar la radio.
  Connections {
    target: Settings
    function onBtPowerChanged() {
      if (!Settings.btPower) {
        watch._stopScanning()
        watch._lastNote = ""
        watch.wait(watch.offSeconds)
      }
    }
  }

  // BlueZ publica el adaptador por D-Bus y a veces tarda; con el bucle dormido
  // en `noAdapterSeconds` eso son 30 s de hueco al iniciar sesión. Cuando
  // aparece, se re-arma el ciclo en vez de esperar al reloj.
  Connections {
    target: Bluetooth
    function onDefaultAdapterChanged() {
      if (Bluetooth.defaultAdapter !== null && Settings.loaded && Settings.btPower) {
        watch.wait(2)
      }
    }
  }

  Component.onCompleted: watch.wait(3)
}
