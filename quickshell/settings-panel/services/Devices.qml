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

  // ══════════════════════════════════════════════════════════════════════════
  // CONEXIONES: perfiles cableados/VPN y formularios IPv4 de Wi‑Fi/cable
  // ══════════════════════════════════════════════════════════════════════════
  //
  // La misma regla que las listas de arriba: aquí no hay ni un `nmcli`, solo
  // texto que viene de la shell por IPC (`devices conList/conState/conOpen/
  // conApply/conAct/conForget`). El estado vive en el servicio `NetAdmin` de la
  // shell, y `conState` es un volcado que se PREGUNTA y se vuelve a preguntar
  // mientras haya algo en curso: el IPC solo devuelve cadenas y no puede esperar
  // a que nmcli termine.
  //
  // ── Por qué un proceso aparte y no el `cmd` de wifi/bt ────────────────────
  // Porque los dos se solaparían: el sondeo de `conState` (cada 700 ms mientras
  // hay algo pendiente) llegaría en medio de la petición de la lista de redes y
  // `_pendiente` no sabría de qué respuesta habla. Dos procesos, dos colas.
  // ══════════════════════════════════════════════════════════════════════════
  property bool conCargando: false      // la lista se está leyendo
  property bool conListo: false         // hubo al menos una lectura completa
  property bool conActuando: false      // subir/bajar conexión en curso
  property bool conOlvidando: false     // borrar un perfil guardado en curso
  property bool cableConectado: false
  property bool tunelActivo: false
  property bool vpnOcupada: false
  // { nombre, tipo: "wifi"|"ethernet"|"vpn", activo, dispositivo }
  property var conexiones: []

  // ── Formulario IPv4 del perfil abierto ──────────────────────────────────────
  property bool formListo: false
  property string formPerfil: ""
  property bool formManual: false
  property string formDir: ""
  property string formPuerta: ""
  property string formDns: ""
  property string formVivo: ""
  property bool formAplicando: false
  property string formError: ""
  // Lo que se teclea, hasta pulsar «Aplicar». Va aparte de lo leído para que
  // escribir en un campo no pise la respuesta de la shell ni la fila se
  // reconstruya con cada tecla. Se re-sincroniza con lo leído CADA VEZ que la
  // lectura termina (`formListo` → true), que es cuando se sabe la verdad.
  property var borrador: ({ manual: false, dir: "", puerta: "", dns: "" })

  property bool _conPendiente: false
  property int _conIntentos: 0
  // Verbo en cola si el proceso está ocupado: una acción que llega mientras suena
  // el sondeo no se pierde, se lanza al terminar este.
  property string _conEspera: ""
  property var _conEsperaArgs: []

  // Se pide al entrar en Wi‑Fi, cableada o VPN: perfiles guardados y edición IPv4.
  function pedirConexiones(): void {
    root._conPendiente = true
    root._conIntentos = 0
    root._llamarCon("conList", [])
  }

  function abrirForm(nombre: string): void {
    root.formPerfil = nombre
    root.formListo = false
    root.formError = ""
    root.formManual = false
    root.formDir = ""
    root.formPuerta = ""
    root.formDns = ""
    root.formVivo = ""
    root.formAplicando = false
    // El borrador se vacía YA, antes de que conteste la shell: si se abriera
    // otra conexión dejando el de la anterior, los campos enseñarían durante un
    // instante la IP de una conexión distinta —apagados, pero con el dato
    // equivocado, que es peor que estar vacíos—.
    root.borrador = { manual: false, dir: "", puerta: "", dns: "" }
    if (nombre === "") {
      // Cerrar: no hay nada que sondear, pero la shell limpia su copia.
      root._conPendiente = false
      root._llamarCon("conOpen", [""])
      return
    }
    root._conPendiente = true
    root._conIntentos = 0
    root._llamarCon("conOpen", [nombre])
  }

  function aplicarForm(): void {
    if (root.formPerfil === "" || root.formAplicando) return
    root._conPendiente = true
    root._conIntentos = 0
    root._llamarCon("conApply", [
      root.borrador.manual ? "1" : "0",
      String(root.borrador.dir || ""),
      String(root.borrador.puerta || ""),
      String(root.borrador.dns || "")
    ])
  }

  function actConexion(nombre: string, up: bool): void {
    if (nombre === "") return
    root._conPendiente = true
    root._conIntentos = 0
    root._llamarCon("conAct", [nombre, up ? "1" : "0"])
  }

  // Olvidar un perfil guardado: lo borra NetworkManager (y su contraseña con
  // él). Si el borrado se lleva por delante el formulario ABIERTO de esa misma
  // conexión, el panel lo cierra él —que `formPerfil` es suyo—: enseñar campos
  // de un perfil que ya no existe llevaría a «Aplicar» a un error mudo.
  function olvidarCon(nombre: string): void {
    if (nombre === "" || root.conOlvidando) return
    if (root.formPerfil === nombre) root.abrirForm("")
    root._conPendiente = true
    root._conIntentos = 0
    root._llamarCon("conForget", [nombre])
  }

  function setBorrador(campo: string, valor: var): void {
    var b = {}
    for (var k in root.borrador) b[k] = root.borrador[k]
    b[campo] = valor
    // Objeto ENTERO nuevo: mutar el de dentro no dispara `borradorChanged` y
    // ni el segmentado ni los campos se enterarían del cambio.
    root.borrador = b
  }

  function _llamarCon(verbo: string, resto: var): void {
    if (cmdCon.running) {
      root._conEspera = verbo
      root._conEsperaArgs = resto
      return
    }
    root._conLanzar(verbo, resto)
  }

  function _conLanzar(verbo: string, resto: var): void {
    var linea = ["qs", "-c", "shell", "ipc", "call", "devices", verbo]
    for (var i = 0; i < resto.length; i++) linea.push(String(resto[i]))
    cmdCon.command = linea
    cmdCon.salida = ""
    cmdCon.running = true
  }

  function _conHecho(txt: string): void {
    if (txt.indexOf("error ") === 0) {
      // La shell rechazó la llamada (perfil sin abrir, nombre vacío…): es el
      // motivo del formulario, que es donde el panel sabe mostrar errores.
      root.formError = txt.slice(6)
      root.conCargando = false
    } else if (txt.indexOf("cargando=") >= 0) {
      root._leerCon(txt)
    }
    // Un verbo en cola manda sobre el sondeo: la acción del dedo no se pierde.
    if (root._conEspera !== "") {
      var v = root._conEspera
      var a = root._conEsperaArgs
      root._conEspera = ""
      root._conEsperaArgs = []
      root._conLanzar(v, a)
      return
    }
    if (root._conPendiente) conPoll.start()
  }

  // Sondeo: solo mientras haya algo en curso, y con tope de intentos para que
  // un nmcli colgado no deje el proceso repitiéndose para siempre.
  Timer {
    id: conPoll
    interval: 700
    onTriggered: {
      if (!root._conPendiente || cmdCon.running) return
      root._conIntentos++
      if (root._conIntentos > 25) { root._conPendiente = false; return }
      root._conLanzar("conState", [])
    }
  }

  function _bandera(txt: string, clave: string): string {
    var m = txt.match(new RegExp("(?:^| )" + clave + "=([^ ]*)"))
    return m ? m[1] : "0"
  }

  function _leerCon(txt: string): void {
    var trozos = txt.split(";;")
    var cabeza = trozos[0].trim()
    var filas = []
    var form = ""
    for (var i = 1; i < trozos.length; i++) {
      var t = trozos[i].trim()
      if (t === "") continue
      if (t.indexOf("form|") === 0) form = t
      else filas.push(t)
    }

    root.conCargando = root._bandera(cabeza, "cargando") === "1"
    root.conActuando = root._bandera(cabeza, "act") === "1"
    root.conOlvidando = root._bandera(cabeza, "olvidando") === "1"
    root.cableConectado = root._bandera(cabeza, "cable") === "1"
    root.tunelActivo = root._bandera(cabeza, "tunel") === "1"
    root.vpnOcupada = root._bandera(cabeza, "vpnOcup") === "1"

    // La lista se asigna SOLO si ha cambiado: `conexiones` nueva array en cada
    // sondeo rehacería las filas 25 veces mientras suena la cola de intentos.
    var out = []
    for (var j = 0; j < filas.length; j++) {
      var c = filas[j].split("|")
      if (c.length < 4) continue
      out.push({
        nombre: c[0],
        tipo: c[1],
        activo: c[2] === "1",
        dispositivo: c[3]
      })
    }
    var misma = out.length === root.conexiones.length
    if (misma) {
      for (var m2 = 0; m2 < out.length; m2++) {
        var a2 = root.conexiones[m2]
        var b2 = out[m2]
        if (a2.nombre !== b2.nombre || a2.tipo !== b2.tipo
            || a2.activo !== b2.activo || a2.dispositivo !== b2.dispositivo) {
          misma = false
          break
        }
      }
    }
    if (!misma) root.conexiones = out
    if (!root.conCargando) root.conListo = true

    if (form !== "") {
      var f = form.split("|")
      // form|listo|manual|dir|gw|dns|vivo|aplicando|error|perfil
      //
      // `formPerfil` NO se toca desde aquí: quién dice qué formulario está
      // abierto es el PANEL (lo abre y lo cierra él), y copiarlo de la
      // respuesta daba una vuelta fea: al cerrar, una lectura que ya estaba en
      // vuelo devolvía el perfil viejo, el panel lo reabría de golpe y la
      // respuesta de «cerrar» ya no traía nada que lo deshiciera.
      var listo = f.length > 1 && f[1] === "1"
      root.formListo = listo
      root.formManual = f.length > 2 && f[2] === "1"
      root.formDir = f.length > 3 ? f[3] : ""
      root.formPuerta = f.length > 4 ? f[4] : ""
      root.formDns = f.length > 5 ? f[5] : ""
      root.formVivo = f.length > 6 ? f[6] : ""
      root.formAplicando = f.length > 7 && f[7] === "1"
      root.formError = f.length > 8 ? f[8] : ""
      // La lectura terminó: el borrador se pone al día con lo GUARDADO, que es
      // lo que hay que enseñar y lo que «Aplicar» usará si no se toca nada.
      if (listo) {
        root.borrador = {
          manual: root.formManual,
          dir: root.formDir,
          puerta: root.formPuerta,
          dns: root.formDns
        }
      }
    }

    // ¿Sigue algo en marcha? Mientras sí, el sondeo no para: una aplicación
    // reactiva la conexión (segundos) y un túnel VPN tarda lo suyo.
    var ocupado = root.conCargando || root.conActuando || root.conOlvidando
      || root.formAplicando
      || root.vpnOcupada || (root.formPerfil !== "" && !root.formListo)
    root._conPendiente = ocupado
  }

  Process {
    id: cmdCon
    property string salida: ""
    stdout: StdioCollector {
      onStreamFinished: cmdCon.salida = this.text
    }
    onExited: (code, status) => root._conHecho(String(cmdCon.salida || "").trim())
  }
}
