pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Perfil de energía de la batería (modo ahorro / normal / turbo) gestionado
// por power-profiles-daemon (D-Bus net.hadess.PowerProfiles).
//  - `active`: perfil activo ("power-saver" | "balanced" | "performance").
//  - `setProfile(id)`: activa un perfil.
//  - `cycle(dir)`: recorre los perfiles — dir +1 avanza (Ahorro→Normal→Turbo),
//    dir -1 retrocede (usado por la fila "Batería" del panel de ajustes).
// Backend por D-Bus porque el cliente powerprofilesctl está roto en este
// sistema (le falta gi.repository). No se escribe sysfs a mano: el daemon
// configura governors/energía como corresponde.
// Cada proceso imprime el perfil resultante (leer y/o tras set), así el estado
// se actualiza en cuanto el proceso termina, sin lecturas encadenadas ni
// carreras entre procesos.
Singleton {
  id: pprof

  property string active: ""              // "" = daemon no responde aún
  property bool autoPowerProfile: true    // cambia perfil al enchufar/desenchufar

  readonly property string script: Quickshell.shellPath("scripts/powerprofile.sh")

  readonly property var profiles: [
    { id: "power-saver", name: "Ahorro", desc: "Más batería · CPU tranquila" },
    { id: "balanced",    name: "Normal", desc: "Equilibrado para el día a día" },
    { id: "performance", name: "Turbo",  desc: "Máximo rendimiento · más ruido y calor" }
  ]

  // Modelo del perfil activo (con fallback a "balanced" si no se sabe aún,
  // ver UI: la fila muestra "—" cuando active === "").
  readonly property var activeModel: pprof.modelById(pprof.active)

  function modelById(id: string): var {
    for (var i = 0; i < pprof.profiles.length; i++)
      if (pprof.profiles[i].id === id) return pprof.profiles[i]
    return pprof.profiles[1]
  }

  // Lee el perfil resultante de un proceso y lo valida contra los conocidos.
  function applyOutput(output: string): void {
    var out = output.trim()
    for (var i = 0; i < pprof.profiles.length; i++) {
      if (pprof.profiles[i].id === out) {
        pprof.active = out
        return
      }
    }
    pprof.active = ""
  }

  // Lectura inicial (y refresco manual si hiciera falta).
  Process {
    id: getProc
    command: ["sh", pprof.script]
    stdout: StdioCollector {
      id: getCol
      waitForEnd: true
    }
    onExited: (code, status) => pprof.applyOutput(getCol.text)
  }

  // Cambio de perfil: el propio script devuelve el perfil resultante,
  // así que al terminar ya tenemos el estado actual sin lecturas extra.
  Process {
    id: setProc
    stdout: StdioCollector {
      id: setCol
      waitForEnd: true
    }
    onExited: (code, status) => pprof.applyOutput(setCol.text)
  }

  function setProfile(id: string): void {
    var ok = false
    for (var i = 0; i < pprof.profiles.length; i++)
      if (pprof.profiles[i].id === id) ok = true
    // Evita relanzar el daemon si el perfil pedido ya está activo.
    if (!ok || setProc.running || pprof.active === id) return
    setProc.command = ["sh", pprof.script, id]
    setProc.running = true
  }

  // dir: +1 avanza (Ahorro→Normal→Turbo→…), -1 retrocede.
  function cycle(dir: int): void {
    var cur = 0
    for (var i = 0; i < pprof.profiles.length; i++)
      if (pprof.profiles[i].id === pprof.active) cur = i
    var next = (cur + dir + pprof.profiles.length) % pprof.profiles.length
    pprof.setProfile(pprof.profiles[next].id)
  }

  Connections {
    target: Battery
    function onAcOnlineChanged(): void {
      if (!pprof.autoPowerProfile) return
      // Al enchufar NO se fuerza el modo turbo: se deja el perfil que el
      // usuario haya elegido. Al desenchufar se pasa a ahorro para cuidar
      // la batería.
      if (!Battery.acOnline) pprof.setProfile("power-saver")
    }
  }

  Component.onCompleted: getProc.running = true
}