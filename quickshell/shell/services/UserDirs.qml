pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// `~/.config/user-dirs.dirs` leído UNA vez para toda la shell: antes Record y
// Screenshot lo leían cada uno con su propio `cat` y su propio parser (dos
// procesos al arrancar para el mismo fichero, y dos copias de la misma
// expansión de `$HOME` que podían divergir).
//
// Resolución en 4 pasos (`resolveDir`): ajuste → `$XDG_*` del entorno →
// user-dirs.dirs → respaldo. El paso 3 no es un adorno: en una instalación en
// español la variable suele vivir solo en user-dirs.dirs (systemd la subiría
// desde un environment.d que aquí no existe), y sin él los vídeos acababan en
// un `~/Videos` recién creado mientras estaban en `~/Vídeos`.
Singleton {
  id: root

  // Clave XDG -> ruta ya expandida (p. ej. "XDG_VIDEOS_DIR" -> "/home/u/Vídeos").
  property var dirs: ({})
  property bool loaded: false

  Process {
    id: reader
    // Con `cat` y no con FileView (ver Settings.loadFromFile): el texto de
    // FileView es la caché de una lectura asíncrona y puede llegar "" o viejo.
    command: ["cat", Quickshell.env("HOME") + "/.config/user-dirs.dirs"]
    stdout: StdioCollector {
      onStreamFinished: root._apply(this.text)
    }
  }

  function _apply(raw: string): void {
    var out = {}
    var lines = String(raw || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var ln = lines[i].trim()
      if (ln.indexOf("XDG_") !== 0 || ln.indexOf("_DIR=") < 0) continue
      var k = ln.substring(0, ln.indexOf("="))
      var v = ln.substring(ln.indexOf("=") + 1).trim()
      // El archivo lo escribe con comillas: XDG_VIDEOS_DIR="$HOME/Vídeos".
      if (v.length >= 2 && v.charAt(0) === '"' && v.charAt(v.length - 1) === '"')
        v = v.substring(1, v.length - 1)
      v = root._expand(v)
      if (v !== "") out[k] = v
    }
    root.dirs = out
    root.loaded = true
  }

  function _expand(v: string): string {
    if (v.indexOf("$HOME") === 0) return Quickshell.env("HOME") + v.substring(5)
    if (v.indexOf("~/") === 0) return Quickshell.env("HOME") + v.substring(1)
    return v
  }

  function value(key: string): string {
    var v = root.dirs[key]
    return v === undefined ? "" : String(v)
  }

  // Carpeta efectiva: lo que haya en el ajuste manda; si está vacío, el
  // entorno; si no, user-dirs.dirs (+ `subdir` colgado, p. ej. "Screenshots");
  // si tampoco, `fallback`.
  function resolveDir(setting: string, envKey: string, subdir: string, fallback: string): string {
    var d = String(setting === undefined ? "" : setting).trim()
    if (d !== "") {
      if (d.charAt(0) === "~") return Quickshell.env("HOME") + d.substring(1)
      return d
    }
    var envDir = String(Quickshell.env(envKey) || "").trim()
    if (envDir !== "") return subdir !== "" ? envDir + "/" + subdir : envDir
    var u = root.value(envKey)
    if (u !== "") return subdir !== "" ? u + "/" + subdir : u
    return fallback
  }

  Component.onCompleted: { reader.running = true }
}
