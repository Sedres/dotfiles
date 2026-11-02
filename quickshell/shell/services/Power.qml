pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Menú de energía del island (Apagar / Reiniciar / Suspender / Bloquear).
//  - El keybind Mod+Shift+Q de niri llama por IPC a Power.toggle() y el pill
//    se transforma en el menú con sus botones.
//  - No se cierra solo: permanece abierto hasta que el usuario hace clic fuera
//    de la shell (PowerCatcher), pulsa Mod+Shift+Q otra vez (toggle), ejecuta
//    una acción o llega otra cosa (OSD/notificación, "lo último gana").
Singleton {
  id: root

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera): se
    // descarta cualquier OSD, banner o superficie abierta, y se abre el menú
    // después, nunca antes.
    Surfaces.open("power")
    root.menuActive = true
  }

  function close(): void {
    root.menuActive = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  // ── Ejecutar una acción y cerrar el menú ──────────────────────────────────
  function perform(action: string): void {
    var cmd = ""
    if (action === "poweroff") cmd = Settings.powerOffCmd
    else if (action === "reboot") cmd = Settings.rebootCmd
    else if (action === "suspend") cmd = Settings.suspendCmd
    else if (action === "lock") {
      // Pantalla de bloqueo de la shell. `lockCmd` (vací por defecto) deja un
      // escape a un bloqueador externo si alguien lo pide a propósito.
      root.menuActive = false
      if (Settings.lockCmd === "") Lock.lock()
      else Quickshell.execDetached(["sh", "-c", Settings.lockCmd])
      return
    }
    else return
    root.menuActive = false
    Quickshell.execDetached(["sh", "-c", cmd])
  }
}