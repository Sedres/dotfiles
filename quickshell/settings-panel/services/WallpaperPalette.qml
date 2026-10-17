pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// El botón «Coger los colores del fondo», desde el lado del panel.
//
// ══════════════════════════════════════════════════════════════════════════
// AQUÍ NO SE CALCULA NINGÚN COLOR
// ══════════════════════════════════════════════════════════════════════════
//
// Los pone la shell (WallpaperColors, con matugen), que es quien tiene el fondo y
// los colores. Esto solo le pide la orden por IPC y traduce su respuesta en algo
// que una fila pueda enseñar: «acento=#ccbdff texto=#e6e1e9 atenuado=#938f99» o el
// motivo por el que no se pudo.
//
// El trabajo está allí a propósito. Si el cálculo viviera en el panel habría que
// mantenerlo en los dos sitios, y en cuanto los dos no coincidieran se vería al
// cambiar de una a otra, que es la forma más tonta de tener un escritorio con dos
// paletas.
//
// ══════════════════════════════════════════════════════════════════════════
// POR QUÉ HAY QUE PREGUNTAR Y NO ESPERAR UN TIEMPO
// ══════════════════════════════════════════════════════════════════════════
//
// Matugen tarda medio segundo con una foto de móvil y casi tres con una de
// 7680x4320. Un retardo fijo sería o bien demasiado corto —y el botón se
// quedaría en «Hecho» antes de que cambien nada— o bien una espera a ciegas en la
// que el panel parece colgado.
//
// Así que se le pregunta cada 120 ms con el verbo `state` hasta que conteste
// otra cosa, con un tope de 12 s para que un matugen colgado no deje el botón en
// «Calculando…» para siempre. Los 12 s son un tope, no una espera: en el fondo
// normal se contesta en el primer preguntón.
//
// El IPC devuelve VACÍO cuando la shell no contesta, y también cuando un
// manejador peta. Por eso un vacío no se toma por un fallo: se reintenta, y solo
// al agotar el tope se enseña el aviso.
Singleton {
  id: root

  property bool corriendo: false
  property string aviso: ""
  property bool fallo: false

  // A qué fila de qué ajuste pertenece este estado, para que la del botón sea la
  // que lo enseña y ninguna otra se lo quede puesto.
  property string fila: ""

  function pedir(paraFila: string): void {
    if (root.corriendo) return
    root.fila = paraFila
    root.corriendo = true
    root.fallo = false
    root.aviso = Lang.tr("wp.looking")
    root.cuenta = 0
    root._llamar("start")
  }

  function _llamar(verbo: string): void {
    cmd.command = ["qs", "-c", "shell", "ipc", "call", "wallpaperColors", verbo]
    cmd.salida = ""
    cmd.running = true
  }

  function _respondido(): void {
    var r = String(cmd.salida || "").trim()

    if (r === "en marcha" || r === "") {
      if (root.cuenta++ < root.tope) { espera.restart(); return }
      root._terminar(r === "" ? Lang.tr("dev.noReply") : Lang.tr("wp.stuck"))
      return
    }
    if (r.indexOf("error ") === 0) {
      root._terminar(r.slice(6))
      return
    }

    // Bien. Los colores ya están escritos en el archivo de la shell —se
    // escriben dentro de su proceso, antes de que conteste—, así que el aviso
    // es el resumen y las fichas de color se repintan solas al releer.
    ShellConfig.loadFromFile()
    root.corriendo = false
    root.fallo = false
    root.aviso = r
  }

  function _terminar(que: string): void {
    espera.stop()
    root.corriendo = false
    root.fallo = true
    root.aviso = que
  }

  property int cuenta: 0
  readonly property int tope: 100

  // Un solo proceso para los dos verbos: `start` primero y `state` después, en el
  // mismo bucle. Con dos procesos habría que acordarse de no relanzar el segundo
  // mientras el primero sigue vivo.
  Process {
    id: cmd
    property string salida: ""
    stdout: StdioCollector {
      onStreamFinished: cmd.salida = this.text
    }
    onExited: (code, status) => root._respondido()
  }

  Timer {
    id: espera
    interval: 120
    repeat: false
    onTriggered: root._llamar("state")
  }
}