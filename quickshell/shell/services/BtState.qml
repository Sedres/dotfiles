pragma Singleton

import Quickshell
import Quickshell.Bluetooth
import QtQuick

import qs.services

// Encendido del adaptador Bluetooth con estado PERSISTIDO (Settings.btPower).
//  - `setEnabled(v)`: ruta DETERMINISTA para encender/apagar. Persiste el
//    valor en settings.json Y lo aplica al adaptador al momento (no depende
//    de señales). Es la que usan el toggle del panel y el IPC `btpower`.
//  - `considerApply()`: reaplica lo guardado al arrancar (cuando ya hay
//    adaptador y settings cargados) y cada vez que el adaptador (re)aparece
//    (autosuspend, reinicio USB), para que el estado no se pase de largo por
//    su cuenta.
//  - La shell NUNCA decide el estado por sí misma: solo refleja
//    Settings.btPower, que cambian el toggle del panel, el IPC o editar
//    config/settings.json a mano.
//  - Además fija la visibilidad del adaptador: con BT encendido queda pairable
//    y discoverable PERMANENTE (timeout 0) para que el móvil encuentre siempre
//    el PC como "WolfArch"; con BT apagado a propósito, todo fuera. Antes lo
//    hacía scripts/bt-bluez-init.sh desde el login de niri.
Singleton {
  id: btState

  // ── La acción principal de un dispositivo ────────────────────────────────
  //
  // ESTA FUNCIÓN ES LA REGLA, y la usan la hoja de la píldora y el verbo IPC del
  // panel de ajustes. Estaba dentro de QuickSettingsPanel, que es un componente
  // de ventana: desde el IPC no se llega, y por eso el panel habría tenido que
  // llevar su propia copia de estas cuatro líneas. Dos copias de «si está
  // conectado, desconecta; si está emparejando, cancela; si está emparejado,
  // conecta; si no, empareja» es una regla que se desincroniza sola: alguien
  // añade un estado al panel y el botón de la píldora se queda haciendo otra
  // cosa, sin que nada falle.
  //
  // Los `d` son dispositivos de `Bluetooth.devices`; aquí solo se les llama a sus
  // métodos, que es todo lo que hace falta.
  function primaryAction(d: var): void {
    if (!d) return
    if (d.connected) d.disconnect()
    else if (d.pairing) d.cancelPair()
    else if (d.paired) d.connect()
    else d.pair()
  }

  // Encuentra un dispositivo por su dirección MAC. Lo necesita el IPC, que solo
  // puede pasar texto: `Bluetooth.devices` es un modelo, y para tocar uno hay que
  // tener el objeto.
  function byAddress(addr: string): var {
    var lista = Bluetooth.devices ? Bluetooth.devices.values : null
    if (!lista || addr === "") return null
    for (var i = 0; i < lista.length; i++)
      if (String(lista[i].address) === addr) return lista[i]
    return null
  }

  // Enciende/apaga a propósito (toggle del panel, IPC `btpower`): persiste y
  // aplica en la misma llamada, sin depender de avisos de cambio de propiedad.
  function setEnabled(v: bool): void {
    var ad = Bluetooth.defaultAdapter
    if (ad === null) return
    Settings.set("btPower", v)
    if (ad.enabled !== v) ad.enabled = v
  }

  // Reaplica el estado guardado si hay adaptador y los settings ya se leyeron.
  // Tras la primera aplicación, reaplica si el adaptador cambia de objeto.
  function considerApply(): void {
    var ad = Bluetooth.defaultAdapter
    if (ad === null || !Settings.loaded) return
    var on = Settings.btPower
    if (ad.enabled !== on) ad.enabled = on
    // Parcheo y visibilidad solo importan con el radio encendido. Con timeout 0
    // BlueZ no los baja solo (sin esto los apagaría a los 180 s / 30 s).
    if (on) {
      if (!ad.pairable) ad.pairable = true
      if (!ad.discoverable) ad.discoverable = true
      if (ad.pairableTimeout !== 0) ad.pairableTimeout = 0
      if (ad.discoverableTimeout !== 0) ad.discoverableTimeout = 0
    } else {
      if (ad.pairable) ad.pairable = false
      if (ad.discoverable) ad.discoverable = false
    }
  }

  // BlueZ reinicia pairable/discoverable cuando el adaptador se re-alimenta
  // (suspend, reset USB, power off de la batería), y el cambio no siempre
  // llega como propiedad del adaptador. Esta pasada barata lo deja de verdad
  // "permanente": son escrituras a D-Bus solo cuando algo no cuadra, porque
  // cada una compara antes con el valor actual.
  Timer {
    interval: 60000
    repeat: true
    running: Settings.loaded
    onTriggered: btState.considerApply()
  }

  // El adaptador puede llegar tarde (BlueZ por D-Bus) o volver a crearse
  // (autosuspend): cada aparición reaplica el estado guardado.
  Connections {
    target: Bluetooth
    function onDefaultAdapterChanged() { btState.considerApply() }
  }

  // Espera a que settings.json se haya cargado (valores reales).
  Connections {
    target: Settings
    function onLoadedChanged() { btState.considerApply() }
  }

  // Un cambio del valor guardado (toggle del panel, IPC, edición manual del
  // JSON) también se aplica al momento. El toggle del panel ya deja el
  // adaptador en su sitio; aquí no-op al coincidir.
  Connections {
    target: Settings
    function onBtPowerChanged() { btState.considerApply() }
  }

  Component.onCompleted: btState.considerApply()
}