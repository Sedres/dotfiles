pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Las redes y los dispositivos bluetooth del panel de ajustes.
//
// ══════════════════════════════════════════════════════════════════════════
// POR QUÍ NO HAY NMCLI NI BLUETOOTHCTL AQUÍ
// ══════════════════════════════════════════════════════════════════════════
//
// Porque la shell ya los tiene: `Network` (nmcli) y el modelo de dispositivos de
// Quickshell, que son los mismos que ve la hoja de la píldora. Pedirlos por IPC y
// que la lista y las acciones salgan de un solo sitio es lo que hace que las dos
// piezas no puedan enseñar cosas distintas: si mañana se añade un filtro a las
// redes visibles, sale en las dos.
//
// ══════════════════════════════════════════════════════════════════════════
// EL FORMATO
// ══════════════════════════════════════════════════════════════════════════
//
// La shell devuelve una línea: una cabecera y luego una entrada por elemento, con
// `;;` entre entradas y `|` entre campos. Los nombres que vienen de fuera —un
// SSID, el nombre de un auricular— se limpian allí antes de meterse, porque un
// separador dentro de un nombre partía la entrada y aquí se pintaba una red que
// no existía.
//
// Los datos de una red:  `nombre|señal|segura|enUso`
// Los de un dispositivo: `nombre|dirección|banderas`, con las banderas en letras
// (`C` conectado, `g` vinculando, `P` emparejado), porque un dispositivo sin
// emparejar no se lista: la lista es de lo que se puede usar.
Singleton {
  id: root

  property bool cargando: false
  // Hasta que haya llegado una respuesta NO se afirma nada. Sin esto, el valor de
  // partida («no hay adaptador», «la radio está apagada») se lee como un dato y
  // la fila de Conectividad sale diciendo dos mentiras antes de preguntar.
  property bool cargado: false
  property string aviso: ""

  // ── Redes ───────────────────────────────────────────────────────────────────
  property bool radioEncendido: false
  property var redes: []

  // ── Bluetooth ───────────────────────────────────────────────────────────────
  property bool btSinAdaptador: true
  property bool btApagado: true
  property var dispositivos: []

  // ── Pedir ───────────────────────────────────────────────────────────────────
  // `que` es "wifi" o "bt". Un solo proceso para todo, como en el resto del panel:
  // dos procesosoltarían a la vez y el que contestara último se comería al otro.
  property string _pendiente: ""
  property bool _reintentado: false

  // El reintento del hueco de nmcli: corto, porque el hueco dura menos que un
  // parpadeo, y solo uno por petición.
  Timer {
    id: reintento
    interval: 700
    onTriggered: root._llamar("wifiList", [])
  }

  function pedir(que: string): void {
    if (root.cargando) return
    root._pendiente = que
    root._reintentado = false
    root.cargando = true
    root.aviso = ""
    root._llamar(que === "bt" ? "btList" : "wifiList", [])
  }

  // Refresca lo que se le pida, o las dos cosas si no se dice nada.
  function refrescar(): void {
    root._pendiente = "ambas"
    root.cargando = true
    root._llamar("wifiList", [])
  }

  function _llamar(verbo: string, resto: var): void {
    var linea = ["qs", "-c", "shell", "ipc", "call", "devices", verbo]
    for (var i = 0; i < resto.length; i++) linea.push(String(resto[i]))
    cmd.command = linea
    cmd.salida = ""
    cmd.running = true
  }

  function _terminado(): void {
    var txt = String(cmd.salida || "").trim()
    cmd.salida = ""
    root.cargando = false
    if (txt === "") {
      root.aviso = Lang.tr("dev.noReply")
      return
    }
    if (txt.indexOf("error ") === 0) {
      root.aviso = txt.slice(6)
      return
    }
    root.cargado = true
    root._leer(txt, root._pendiente)
    // «ambas» y unDeviceson dos viajes: se pide la segunda mitad al terminar
    // esta, porque el proceso es uno solo y relanzarlo en caliente lo perdía.
    if (root._pendiente === "ambas") {
      root._pendiente = "bt"
      root.cargando = true
      root._llamar("btList", [])
    }
  }

  function _leer(txt: string, que: string): void {
    var trozos = txt.split(";;")
    var cabeza = trozos[0].trim()
    if (que === "bt" || (que === "ambas" && cabeza.indexOf("adaptador=") === 0)) {
      root.btSinAdaptador = cabeza.indexOf("adaptador=0") >= 0
      root.btApagado = cabeza.indexOf("encendido=0") >= 0
      root.dispositivos = root._leerBt(trozos)
      return
    }
    root.radioEncendido = cabeza.indexOf("radio=1") >= 0
    root.redes = root._leerRedes(trozos)
    // Una lista VACÍA con la radio encendida no suele ser la verdad: la shell
    // reconstruye su modelo cuando le llega un evento de nmcli, y se le pregunta
    // justo en ese hueco. Sin esto, el panel se quedaba con «ninguna red» para
    // siempre, con la fila mintiendo y sin nada que la despertara.
    //
    // Un reintento, y solo uno: si de verdad no hay redes, el segundo intento
    // también viene vacío y se queda como está, que es la respuesta correcta.
    if (root.redes.length === 0 && root.radioEncendido && !root._reintentado) {
      root._reintentado = true
      reintento.start()
    }
  }

  // ── Lectura ────────────────────────────────────────────────────────────────
  //
  // Se monta la lista ENTERA en una variable y se asigna UNA sola vez, y no se
  // vacía y se va metiendo con `push`.
  //
  // Con `push` el aviso de cambio salía en el `= []` —cuando la lista todavía
  // estaba vacía— y el relleno no vuelve a avisar, porque mutar un array dentro
  // no genera señal. Las filas se quedaban enseñando «ninguna red» para siempre,
  // con el servicio con la red dentro y todo pareciendo correcto: el texto se
  // recalcula al vuelo y nadie ve el momento en que se queda corto.
  function _leerRedes(trozos: var): var {
    var out = []
    for (var j = 1; j < trozos.length; j++) {
      var s = trozos[j].trim()
      if (s === "") continue
      var c = s.split("|")
      if (c.length < 4) continue
      out.push({
        ssid: c[0],
        senal: parseInt(c[1], 10) || 0,
        segura: c[2] === "1",
        enUso: c[3] === "1"
      })
    }
    return out
  }

  function _leerBt(trozos: var): var {
    var out = []
    for (var i = 1; i < trozos.length; i++) {
      var t = trozos[i].trim()
      if (t === "") continue
      var f = t.split("|")
      if (f.length < 3) continue
      var banderas = f[2]
      out.push({
        nombre: f[0],
        direccion: f[1],
        conectado: banderas.indexOf("C") >= 0,
        emparejando: banderas.indexOf("g") >= 0,
        emparejado: banderas.indexOf("P") >= 0
      })
    }
    return out
  }

  // ── Acciones ────────────────────────────────────────────────────────────────
  //
  // Todas pasan por la shell, que es quien tiene el objeto: aquí no hay ni una
  // red ni un dispositivo, solo texto. Y todas vuelven pidiendo la lista, porque
  // conectar tarda y la fila tiene que reflejar la verdad un par de segundos
  // después, no solo pulsar.
  function red(accion: string, ssid: string): void {
    root._mandar("wifi", [accion, ssid])
  }

  function dispositivo(accion: string, direccion: string): void {
    root._mandar("bt", [accion, direccion])
  }

  function _mandar(que: string, resto: var): void {
    if (root.cargando) return
    root.cargando = true
    root._accionQue = que
    root._espera = (resto.length > 0 && resto[0] === "scan") ? 3000 : 1200
    root._llamar(que, resto)
    esperando.start()
  }

  property string _accionQue: ""

  // Cuánto se espera antes de volver a mirar cómo ha quedado la cosa.
  //
  // Un ESCANEO tarda más que una conexión: `nmcli dev wifi rescan` no devuelve
  // hasta que ha recorrido el espectro, y a los 1,2 s la lista todavía era la de
  // antes. El botón pulsaba, se veían las mismas redes de siempre y parecía que
  // el buscador no hacía nada. Con 3 s ya hay lista.
  //
  // Para conectar y para emparejar sigue valiendo el plazo corto: ahí lo que se
  // espera es el cambio de estado, que es inmediato.
  Timer {
    id: esperando
    interval: root._espera
    onTriggered: {
      if (root._accionQue === "bt") root.pedir("bt")
      else root.pedir("wifi")
    }
  }

  property int _espera: 1200

  Process {
    id: cmd
    property string salida: ""
    stdout: StdioCollector {
      onStreamFinished: cmd.salida = this.text
    }
    onExited: (code, status) => root._terminado()
  }
}