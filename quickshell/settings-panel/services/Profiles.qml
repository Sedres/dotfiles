pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Perfiles de configuración: guardar la configuración actual con un nombre y
// volver a ella más tarde. Se persisten como JSON en
// ~/.config/quickshell/settings-panel/profiles/<nombre>.json
Singleton {
  id: root

  readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/settings-panel/profiles"
  property var list: []
  property bool busy: false
  property string lastError: ""

  // --- Listar perfiles ---
  function refresh(): void {
    root.busy = true
    mkdirLister.command = ["mkdir", "-p", root.dir]
    mkdirLister.running = true
  }

  Process {
    id: mkdirLister
    onExited: function (code) {
      lister.running = true
    }
  }

  Process {
    id: lister
    command: ["ls", "-1", root.dir]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = (this.text || "").split("\n").map(function (s) { return s.trim() }).filter(function (s) { return s.length > 0 && s.endsWith(".json") }).map(function (s) { return s.replace(/\.json$/, "") })
        root.list = lines
        root.busy = false
      }
    }
    onExited: function (code) { if (code !== 0) root.busy = false }
  }

  // --- Guardar el estado actual como perfil ---
  function save(name: string): void {
    if (name.trim() === "") return
    root.busy = true
    root._pendingSaveName = name
    mkdirSaver.command = ["mkdir", "-p", root.dir]
    mkdirSaver.running = true
  }

  property string _pendingSaveName: ""

  Process {
    id: mkdirSaver
    onExited: function (code) {
      if (code !== 0) { root.busy = false; root.lastError = "No se pudo crear el directorio"; return }
      saver.command = ["cp", Quickshell.env("HOME") + "/.config/quickshell/shell/config/settings.json",
                       root.dir + "/" + root._safe(root._pendingSaveName) + ".json"]
      saver.running = true
    }
  }

  Process {
    id: saver
    onExited: function (code) {
      root.busy = false
      if (code === 0) root.refresh()
      else root.lastError = "No se pudo guardar el perfil"
    }
  }

  // --- Aplicar un perfil ---
  function apply(name: string): void {
    if (name.trim() === "") return
    root.busy = true
    applier.command = ["cat", root.dir + "/" + _safe(name) + ".json"]
    applier.running = true
  }

  Process {
    id: applier
    stdout: StdioCollector {
      onStreamFinished: {
        var txt = (this.text || "").trim()
        if (txt === "") { root.busy = false; return }
        var obj
        try { obj = JSON.parse(txt) } catch (e) { root.lastError = "Perfil inválido"; root.busy = false; return }
        // Aplicar cada clave a través de ConfigPanel para que se escriba en la
        // shell y se refleje en el panel.
        for (var k in obj) {
          try { ConfigPanel.setValue(k, obj[k]) } catch (e) { /* clave desconocida */ }
        }
        root.busy = false
      }
    }
    onExited: function (code) { if (code !== 0) { root.lastError = "No se pudo leer el perfil"; root.busy = false } }
  }

  // --- Eliminar un perfil ---
  function remove(name: string): void {
    if (name.trim() === "") return
    root.busy = true
    remover.command = ["rm", "-f", root.dir + "/" + _safe(name) + ".json"]
    remover.running = true
  }

  Process {
    id: remover
    onExited: function (code) {
      root.busy = false
      if (code === 0) root.refresh()
    }
  }

  function _safe(name: string): string {
    return name.replace(/[^a-zA-Z0-9._-]/g, "_")
  }

  Component.onCompleted: root.refresh()
}
