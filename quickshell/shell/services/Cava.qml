pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// Analizador de audio para el espectro del reproductor (Cava).
//
// Cava se lanza SOLO mientras alguien lo pide (`watchers > 0`) y hay música
// sonando: el panel de medios lo retiene mientras está abierto y lo suelta al
// cerrarse. Así el proceso no gasta CPU con la tarjeta recogida ni con la
// reproducción en pausa.
//
// La salida va en `raw` a stdout (no `noncurses`, que necesita un terminal con
// ancho y falla dentro de Quickshell): una línea por fotograma con los valores
// separados por `;`. El fichero de configuración vive en `config/cava.conf`,
// junto al resto de ajustes de la shell, y pide 12 barras para que el widget
// pueda muestrear 6 con suavidad.
Singleton {
  id: cava

  // Barras que entrega Cava. El widget de la tarjeta usa menos y las interpola.
  readonly property int bars: 12

  // Niveles crudos del último fotograma y versión suavizada que consume la UI.
  property var levels: cava.zeros()
  property var smooth: cava.zeros()

  // Cuánto persigue el valor nuevo al anterior. Es el mismo factor que usa el
  // resto del shell para los medidores: sube rápido, baja con calma.
  readonly property real follow: 0.42

  function zeros(): var {
    var out = []
    for (var i = 0; i < cava.bars; i++) out.push(0)
    return out
  }

  // ── Retención ──────────────────────────────────────────────────────────────
  // Cada widget que enseña el espectro llama a hold() al aparecer y a release()
  // al desaparecer. Con varios (barra extendida, tarjeta…) el proceso sigue
  // vivo mientras quede uno.
  property int watchers: 0
  function hold(): void { cava.watchers++ }
  function release(): void { cava.watchers = Math.max(0, cava.watchers - 1) }

  // En modo juego o ahorro no se lanza `cava`: el espectro se queda a cero.
  readonly property bool active: Media.available && Media.playing && !Settings.gamingMode
    && !PowerProfile.saving && !Fullscreen.anyCovered && cava.watchers > 0

  readonly property string configFile: Quickshell.shellPath("config/cava.conf")

  Process {
    id: proc
    running: cava.active
    command: ["cava", "-p", cava.configFile]

    stdout: SplitParser {
      splitMarker: "\n"
      onRead: data => {
        // Una línea = un fotograma. Si Cava aún no ha llenado todas las barras,
        // las que falten cuentan como 0 en vez de dejar huecos en el array.
        var parts = data.split(";")
        var out = new Array(cava.bars)
        for (var i = 0; i < cava.bars; i++) {
          var v = Number(parts[i]) / 100
          out[i] = isFinite(v) && v > 0 ? Math.min(1, v) : 0
        }

        var prev = cava.smooth
        var eased = new Array(cava.bars)
        for (var j = 0; j < cava.bars; j++) {
          var p = prev[j] === undefined ? 0 : prev[j]
          eased[j] = p + (out[j] - p) * cava.follow
        }

        cava.levels = out
        cava.smooth = eased
      }
    }
  }

  // Al parar (pausa, cierre del panel o reproductor cerrado) el espectro vuelve
  // a cero: no se queda congelado con la última forma de la canción.
  onActiveChanged: {
    if (cava.active) return
    cava.levels = cava.zeros()
    cava.smooth = cava.zeros()
  }
}
