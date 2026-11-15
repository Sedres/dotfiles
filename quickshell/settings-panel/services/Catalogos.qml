pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Las listas de cosas QUE ESTÁN INSTALADAS: fuentes, temas de cursor y
// terminales.
//
// ══════════════════════════════════════════════════════════════════════════
// POR QUÉ NO ES UN DATO FIJO DEL PANEL
// ══════════════════════════════════════════════════════════════════════════
//
// Porque «las fuentes que hay» es una cosa de cada máquina. Poner los nombres en
// la definición del ajuste sería meter en el panel la lista de la máquina en la
// que se escribió: al día siguiente faltarían las instaladas después y sobrarían
// las que se borraron.
//
// Se pregunta a fontconfig, al sitio donde viven los temas y al propio sistema, y
// se lee de lo que contestan. Un ajuste que tiene una lista cerrada pasa a ser
// un desplegable, y el panel deja de pedirle a alguien que escriba
// «JetBrainsMono Nerd Font Mono» de memoria —que es justo lo que se hace mal—.
//
// ══════════════════════════════════════════════════════════════════════════
// CUÁNDO SE PREGUNTA
// ══════════════════════════════════════════════════════════════════════════
//
// La primera vez que alguien mira una de estas filas, y otra vez pasadas seis
// horas. Las fuentes y los temas se instalan con el escritorio encendido, y una
// lista congelada al arrancar acaba invitando a escribir a mano lo que
// precisamente queríamos quitar.
Singleton {
  id: root

  // Writable, y se ASIGNAN enteras: una lista a la que se le empuja con `push`
  // no avisa del cambio, y las filas se quedan con la lista de antes. Es el mismo
  // error que costó una tarde en las redes.
  property var fuentes: []
  property var cursores: []
  property var terminales: []
  // Catálogo de temas de la shell. Va aparte de las tres listas de arriba
  // porque NO se descubre en la máquina: lo publica la propia shell por IPC, y
  // hay que conservar su orden y sus rótulos (`Clásico`, `Rosa · liquid glass`…)
  // en vez de ordenarlos alfabéticamente como fuentes o terminales.
  property var temas: []
  property var temasRotulos: []

  property bool pedido: false

  // ── Lo que va llegando, y cuándo se publica ──────────────────────────────
  //
  // Cada proceso apunta sus líneas en un cajón aparte, y la lista buena se
  // rehace UNA vez, al terminar. Antes cada línea ordenaba y reasignaba su lista
  // entera: con `fc-list` son 853 líneas, o sea 853 ordenaciones de una lista
  // que crecía hasta 247 familias y 853 avisos de cambio de `fuentes`. Y cada
  // aviso reevalúa las bindings del desplegable que enseña la lista —opciones,
  // etiquetas, el ancho del valor más largo, si cabe segmentado—, así que la
  // primera vez que se abría «Avisos» —que enseña «Fuente de iconos» y por tanto
  // pide las fuentes— el panel se quedaba cuatro segundos y medio sin responder.
  // Publicando una sola vez es una ordenación y un aviso.
  property var _cajonFuentes: []
  property var _cajonCursores: []
  property var _cajonTerminales: []

  // La última vez que se pidió CADA lista, en milisegundos.
  //
  // Una sola marca para las tres estaba mal por partida doble: en cuanto una
  // contestaba, `pedirSiHaceFalta` daba por hechas las otras y se saltaba su
  // petición durante seis horas. Y era un `int`: `Date.now()` son ~1,76·10¹² y
  // no cabe en 32 bits, así que el valor se recortaba y la resta siempre salía
  // mayor que seis horas — la caché no llegaba a funcionar nunca.
  property double _pedidoFuentes: 0
  property double _pedidoCursores: 0
  property double _pedidoTerminales: 0
  property double _pedidoTemas: 0

  function pedir(que: string): void {
    if (que === "fuentes") {
      // El `[0]` es la familia principal de cada cara. Sin él salen los nombres
      // completos con estilos y idiomas («JetBrainsMono Nerd Font Mono, Bold
      // Italic»), que no son nombres que nadie pueda escribir de memoria.
      root._lanza(fuentesProc, ["fc-list", "--format=%{family[0]}\n"])
    } else if (que === "cursores") {
      // Un tema de cursor es un directorio con `index.theme` dentro, y su nombre
      // es el del directorio. Es la forma canónica, y no un `ls` de carpetas:
      // muchos directorios de icono no son temas de cursor y no sirven de nada.
      root._lanza(cursoresProc, ["sh", "-c",
        "for d in /usr/share/icons/* \"$HOME\"/.icons/* \"$HOME\"/.themes/*; do " +
        "  [ -f \"$d/index.theme\" ] || continue; printf '%s\\n' \"$(basename \"$d\")\"; done"])
    } else if (que === "terminales") {
      // Se pregunta por la lista de terminales conocidas, no se busca en el PATH
      // entero: el PATH tiene cientos de cosas y un desplegable de comandos no
      // es un selector de terminal.
      root._lanza(termProc, ["sh", "-c",
        "for t in kitty foot alacritty ghostty wezterm contour rio " +
        "         gnome-terminal kgx konsole xterm urxvt st; do " +
        "  command -v \"$t\" >/dev/null 2>&1 && printf '%s\\n' \"$t\"; done"])
    } else if (que === "temas") {
      root.pedirTemas()
    }
  }

  // El catálogo de temas se pregunta a la shell, que es donde vive (shell/
  // services/Themes.qml). La respuesta es un JSON de UNA línea, así que no pasa
  // por el cajón de líneas de fuentes/terminales: se parsea entera y se publica
  // respetando el orden del catálogo.
  function pedirTemas(): void {
    if (temasProc.running) return
    temasProc.running = true
  }

  function _publicarTemas(raw: string): void {
    var t = String(raw || "").trim()
    if (t === "") return
    var lista
    try { lista = JSON.parse(t) } catch (e) { return }
    if (!lista || lista.length === undefined) return
    var ids = []
    var rotulos = []
    for (var i = 0; i < lista.length; i++) {
      if (!lista[i] || lista[i].id === undefined) continue
      ids.push(String(lista[i].id))
      rotulos.push(String(lista[i].label !== undefined ? lista[i].label
                                                       : lista[i].id))
    }
    if (ids.length === 0) return
    // Se asignan enteras, como las otras listas: un `push` no avisa a las
    // bindings y el desplegable se quedaría con la lista de antes.
    root.temas = ids
    root.temasRotulos = rotulos
    root._pedidoTemas = Date.now()
  }

  function _lanza(proc: var, cmd: var): void {
    if (proc.running) return
    proc.command = cmd
    proc.running = true
  }

  // Se apunta la línea cruda en su cajón, sin publicar todavía. El `indexOf` del
  // cajón quita los repetidos (que `fc-list` trae: 853 líneas para 247 familias)
  // sin tocar la lista publicada, y el cajón es corto: lo que traiga el proceso,
  // no la lista entera.
  function _anota(proc: var, v: string): void {
    var t = String(v).trim()
    if (t === "") return
    var cajon = proc === cursoresProc ? root._cajonCursores
              : proc === termProc ? root._cajonTerminales
              : root._cajonFuentes
    if (cajon.indexOf(t) >= 0) return
    cajon.push(t)
  }

  // El proceso terminó: se funde el cajón con lo que ya hubiera, se ordena una
  // vez y se publica. El `slice` copia la lista publicada para no tocarla antes
  // de tiempo: si se le empujara encima, el aviso saldría por cada línea, que es
  // justo lo que se quiere evitar.
  function _publicar(proc: var): void {
    var cajon = proc === cursoresProc ? root._cajonCursores
              : proc === termProc ? root._cajonTerminales
              : root._cajonFuentes
    var lista = (proc === cursoresProc ? root.cursores
              : proc === termProc ? root.terminales
              : root.fuentes).slice()
    for (var i = 0; i < cajon.length; i++)
      if (lista.indexOf(cajon[i]) < 0) lista.push(cajon[i])
    lista.sort(function (a, b) {
      var x = a.toLowerCase(), y = b.toLowerCase()
      return x < y ? -1 : (x > y ? 1 : 0)
    })
    if (proc === cursoresProc) {
      root.cursores = lista
      root._cajonCursores = []
      root._pedidoCursores = Date.now()
    } else if (proc === termProc) {
      root.terminales = lista
      root._cajonTerminales = []
      root._pedidoTerminales = Date.now()
    } else {
      root.fuentes = lista
      root._cajonFuentes = []
      root._pedidoFuentes = Date.now()
    }
    root.pedido = true
  }

  // Solo si hace falta: hasta seis horas no se vuelve a preguntar la MISMA
  // lista. Preguntar en cada apertura del desplegable sería lanzar `fc-list` cada
  // vez que alguien mira qué fuentes tiene.
  function pedirSiHaceFalta(que: string): void {
    if (que === "temas") {
      // El catálogo de temas puede cambiar al editar y recargar la shell, así
      // que la caché es de un minuto y no de seis horas. La consulta es un IPC
      // barato; no se pide en cada fila porque el panel reconstruye filas al
      // cambiar de sección.
      if (root._pedidoTemas !== 0 && Date.now() - root._pedidoTemas < 60 * 1000)
        return
      root.pedirTemas()
      return
    }
    var marca = que === "fuentes" ? root._pedidoFuentes
              : que === "cursores" ? root._pedidoCursores
              : root._pedidoTerminales
    if (marca !== 0 && Date.now() - marca < 6 * 3600 * 1000) return
    root.pedir(que)
  }

  // Las tres listas llegan por su proceso. Cada línea se apunta a su cajón, y al
  // terminar el proceso se ordena y se publica de una vez.
  Process {
    id: fuentesProc
    stdout: SplitParser {
      onRead: (line) => root._anota(fuentesProc, line)
    }
    onExited: root._publicar(fuentesProc)
  }
  Process {
    id: cursoresProc
    stdout: SplitParser {
      onRead: (line) => root._anota(cursoresProc, line)
    }
    onExited: root._publicar(cursoresProc)
  }
  Process {
    id: termProc
    stdout: SplitParser {
      onRead: (line) => root._anota(termProc, line)
    }
    onExited: root._publicar(termProc)
  }

  Process {
    id: temasProc
    command: ["qs", "-c", "shell", "ipc", "call", "shell", "themes"]
    stdout: StdioCollector {
      onStreamFinished: root._publicarTemas(this.text)
    }
  }

  Component.onCompleted: {
    pedir("cursores")
    pedir("terminales")
  }
}