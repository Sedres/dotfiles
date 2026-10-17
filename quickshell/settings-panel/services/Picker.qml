pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Abre el selector de archivos del sistema y devuelve lo elegido.
//
// ── Por qué zenity y no thunar ──────────────────────────────────────────────
// Thunar es un GESTOR de archivos, no un selector: no tiene modo para devolver
// una ruta y cerrar. Lo que se usa para eso en un escritorio es el diálogo de
// GTK, que es `zenity`, y ya está instalado. La diferencia se nota: con thunar
// habría que navegar a la carpeta, copiar la ruta y pegarla aquí a mano; con
// zenity se elige con clic y sale la ruta puesta.
//
// ── Por qué un Singleton ───────────────────────────────────────────────────
// Es un `Process` con su `StdioCollector` y solo puede haber uno: si dos campos
// abrieran selectores a la vez habría dos procesos peleándose por el mismo
// `picked`. Con uno, el segundo clic mientras hay un diálogo abierto se ignora.
Singleton {
  id: root

  // Hay un diálogo abierto. Las filas lo consultan para atenuar su botón.
  property bool busy: false

  property string _id: ""

  // El id de la fila a la que hay que escribir lo elegido.
  signal picked(string id, string path)

  property Process proc: Process {
    id: run
    stdout: StdioCollector {
      onStreamFinished: root._done(this.text)
    }
    onExited: (code, status) => {
      // Cancelar sale con código 1 y SIN imprimir nada. Con `stdout` ya
      //-handled- el `busy` está limpio; esto es solo la red de seguridad para
      // un cierre raro, porque si no el botón se queda atenuado para siempre.
      if (code !== 0 && root.busy) root.busy = false
    }
  }

  // ── Carpetas ─────────────────────────────────────────────────────────────
  function pickDir(id: string, title: string, start: string): void {
    root._launch(id, title, start, true)
  }

  // ── Archivos ─────────────────────────────────────────────────────────────
  function pickFile(id: string, title: string, start: string): void {
    root._launch(id, title, start, false)
  }

  function _launch(id: string, title: string, start: string, dir: bool): void {
    if (root.busy) return
    root._id = id
    root.busy = true

    // `--filename` es de dónde abre el diálogo, y con una ruta que ya no existe
    // zenity avisa y cae en otro sitio, que es peor que abrir en $HOME. Como
    // estos ajustes suelen venir vacíos, se comprueba antes de usarlo.
    var home = Quickshell.env("HOME")
    var from = home
    if (start !== "" && String(start).indexOf("/") === 0) from = String(start)

    run.command = ["zenity",
                   "--file-selection",
                   dir ? "--directory" : "--confirm-overwrite",
                   "--title=" + title,
                   "--filename=" + (dir && from.slice(-1) !== "/" ? from + "/" : from)]
    run.running = true
  }

  // Lo elegido viene por stdout. Vacío = el usuario pulsó Cancelar, y entonces
  // no se escribe nada: tocar el valor por haber cancelado sería peor que no
  // haber tocado nada.
  function _done(text: string): void {
    var t = String(text === undefined || text === null ? "" : text).trim()
    root.busy = false
    if (t === "") { root._id = ""; return }
    root.picked(root._id, t)
    root._id = ""
  }
}
