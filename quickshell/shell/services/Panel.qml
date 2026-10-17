pragma Singleton

import Quickshell
import QtQuick

import qs.services

// Panel de ajustes rápidos de la burbuja de estado (la burbuja expandida).
//  - Fuente de verdad de `expanded` y `view`: la burbuja (StatusBubble) se
//    enlaza a estas propiedades y el clic dentro de ella las cambia.
//  - NO se cierra solo: permanece abierto hasta que el usuario hace clic
//    fuera (PanelCatcher), pulsa Escape, toca el ✕, o llega otra cosa
//    (OSD/notificación, "lo último gana" al abrir power/fondos/launcher).
//  - El keybind Mod+P de niri llama por IPC a Panel.toggle().
Singleton {
  id: root

  property bool expanded: false
  property string view: "toggles"     // "toggles" | "wifi" | "bluetooth" | "power" | "brillo" | "sonido" | "night" | "vpn"

  // Dimensiones del panel expandido (las vistas de ajustes son más altas).
  // Fuente única de verdad: las usa StatusBubble para el morph y PanelCatcher
  // para calcular el área "fantasma" que queda clickeable (clic fuera).
  // 440 px: la burbuja creció respecto a los 400 originales para que el
  // contenido respire (márgenes simétricos 16/16 y nada roza el borde).
  readonly property int panelWidth: 440
  // La altura de la vista "toggles" NO es fija: QuickSettingsPanel la calcula
  // de su contenido real y la empuja aquí con setTogglesHeight() (en el
  // arranque y cuando cambie el tamaño de sus piezas), así la burbuja crece/
  // encoge para que nada sobresalga de su redondeo. El valor inicial solo
  // cubre el primer instante antes de ese primer empuje.
  // 338 = 14 (margen sup.) + 158 (cuadrícula 2×2 de 74 + hueco 10) + 12
  //       (hueco cuadrícula→sliders) + 134 (dos filas de 62 + hueco 10)
  //       + 20 (aire bajo la última píldora, frente al radio 28).
  property int togglesHeight: 338
  readonly property int settingsHeight: 500
  readonly property int expandedHeight: root.view === "toggles"
    ? root.togglesHeight : root.settingsHeight

  function setTogglesHeight(h: int): void {
    if (root.togglesHeight !== h) root.togglesHeight = h
  }

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(initialView: string): void {
    // "Lo último gana": `Surfaces.open()` descarta cualquier OSD, banner o
    // superficie abierta para que la burbuja (solo visible en estado pill) pueda
    // mostrarse expandida. Ver services/Surfaces.qml, que tiene la tabla entera.
    Surfaces.open("panel")
    root.view = initialView === undefined || initialView === ""
      ? "toggles" : initialView
    root.expanded = true
  }

  function close(): void {
    root.expanded = false
    root.view = "toggles"
  }

  function toggle(): void {
    if (root.expanded) root.close()
    else root.open("toggles")
  }

  // Navegar a una vista sin cerrar (Wi‑Fi, Bluetooth, volver a ajustes).
  function setView(newView: string): void {
    root.view = newView
  }
}