pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import qs.services

// Las conexiones de NetworkManager para el panel GRANDE de ajustes: la lista
// (cable, VPN y todo lo guardado), la lectura y la escritura del IPv4 y las
// subidas/bajadas de perfil.
//
// ══════════════════════════════════════════════════════════════════════════
// POR QUÉ NO SE REUTILIZA EL ESTADO DE Network (la píldora)
// ══════════════════════════════════════════════════════════════════════════
//
// `Network` ya lee y escribe IPv4, pero con UN solo juego de propiedades
// (`editTarget`/`editProfile`/`ipv4*`) que fija la hoja que se abrió ÚLTIMA.
// Las dos ventanas —hoja de la píldora y panel grande— pueden estar abiertas a
// la vez, y compartiendo ese estado la hoja de una habría empezado a enseñar y
// a escribir la conexión que estaba editando la otra. Son dos contextos de
// edición distintos y por eso cada uno vive en su sitio.
//
// Los COMANDOS, en cambio, son los mismos que los de `Network` a propósito:
// `-t -f` con clave (los vacíos quedan vacíos, no "--"), reactivar con
// `connection up` solo si la conexión editada está ACTIVA, `LC_ALL=C` para que
// ACTIVE salga siempre "yes"/"no". Duplicar aquí la forma de pedirlo es barato;
// que las dos piezas escriban perfiles de maneras distintas no lo es.
//
// ══════════════════════════════════════════════════════════════════════════
// QUÉ NO ESTÁ AQUÍ
// ══════════════════════════════════════════════════════════════════════════
//
// El estado del túnel (¿está arriba?) es de `Network.vpnActive`, y subir o
// bajar un perfil VPN pasa por `Vpn.profileAction`, que sabe encadenar el
// corte del túnel viejo antes de levantar el nuevo y cortar con el cliente de
// Proton cuando el túnel es suyo. Aquí solo se DESVÍA hacia él.
Singleton {
  id: root

  // ── Lista de conexiones ─────────────────────────────────────────────────────
  // Solo los tipos que se pueden gestionar desde el panel: wifi, cable y familia
  // VPN. El resto (`lo`, puentes, `tun` de cosas que no son VPN) se descartan:
  // una fila que no se puede tocar es ruido, y `nmcli con up` sobre `lo` no
  // tiene sentido para nadie.
  readonly property var tiposOk: ["802-11-wireless", "802-3-ethernet",
                                  "vpn", "wireguard", "openvpn", "ipsec"]

  property bool cargando: false
  property bool listo: false
  // Se monta ENTERA en una variable y se asigna UNA vez: vaciar y rellenar con
  // `push` avisa de cambio con la lista todavía vacía y el relleno no vuelve a
  // avisar (mismo motivo que en las redes de `Devices`).
  property var conexiones: []

  // ── Editor IPv4 de UN perfil ────────────────────────────────────────────────
  property string perfil: ""          // perfil abierto en el formulario
  property bool perfilActivo: false   // está conectado ahora (decide reactivar)
  property bool formListo: false      // la lectura terminó
  property bool manual: false         // método = manual (IP estática)
  property string dir: ""             // "192.168.1.50/24" (vacío en DHCP)
  property string puerta: ""
  property string dns: ""             // separados por comas
  property string vivo: ""            // la IP EN VIVO de la interfaz
  property bool aplicando: false
  property string formError: ""

  // ── Subir/bajar una conexión ───────────────────────────────────────────────
  property bool actuando: false
  property string actError: ""

  // ── Olvidar (borrar) un perfil guardado ────────────────────────────────────
  // Va aparte de `actuando` porque el panel sondea los DOS: si se metiera el
  // borrado en la misma bandera, una subida y un borrado se confundirían en la
  // cabecera y el formulario se reabriría con el perfil equivocado.
  property bool borrando: false
  property string borrandoCual: ""   // cuál se está borrando (cierra SU formulario)

  function refresh(): void {
    if (listaProc.running) return
    root.cargando = true
    root._rows = []
    listaProc.running = true
  }

  // Una acción de VPN terminada cambia "en uso" de los perfiles sin que este
  // servicio la haya pedido (fue `Vpn.profileAction`), y el panel que acaba de
  // pulsar «Conectar» está mirando ESTA lista: si nadie la relee, la fila se
  // queda en «Guardada» con el túnel ya arriba. `Network` también se entera,
  // pero con su refresco de eventos; este es el que alimenta al panel.
  Connections {
    target: Vpn
    function onBusyChanged(): void {
      if (!Vpn.busy) root.refresh()
    }
  }

  property var _rows: []

  Process {
    id: listaProc
    command: ["sh", "-c",
      "LC_ALL=C nmcli -t -f NAME,TYPE,ACTIVE,DEVICE con show 2>/dev/null"]
    stdout: SplitParser {
      onRead: (data) => root._rows.push(data)
    }
    onExited: (code, status) => root.commitLista()
  }

  function commitLista(): void {
    var out = []
    for (var i = 0; i < root._rows.length; i++) {
      var line = root._rows[i].trim()
      if (line === "") continue
      // Se reparte desde la DERECHA (NOMBRE puede llevar ':' escapado) y con la
      // MISMA función que usa Network para lo mismo.
      var r = Network.splitConRow(line)
      if (r === null) continue
      if (root.tiposOk.indexOf(r.type) < 0) continue
      var tipo = Network.mapConType(r.type)
      if (tipo === "") tipo = "vpn"
      out.push({
        nombre: Network.unescapeNm(r.name),
        tipo: tipo,
        activo: r.active,
        dispositivo: r.device
      })
    }
    root.conexiones = out
    root.listo = true
    root.cargando = false
  }

  // ── Leer el IPv4 de un perfil ──────────────────────────────────────────────
  //
  // `name === ""` cierra el formulario sin tocar la red: es el "cerrar" del
  // panel y por eso no devuelve error.
  function abrir(name: string): void {
    if (name === "") {
      root.perfil = ""
      root.perfilActivo = false
      root.formListo = false
      root.formError = ""
      root._clearForm()
      return
    }
    var con = null
    for (var i = 0; i < root.conexiones.length; i++)
      if (root.conexiones[i].nombre === name) { con = root.conexiones[i]; break }
    if (con === null) {
      root.formError = "No está la conexión «" + name + "»"
      return
    }
    root.perfil = name
    root.perfilActivo = con.activo
    root.formListo = false
    root.formError = ""
    root._clearForm()

    // `-f` con `-t` y NO `-g`: con `-t` cada valor sale en su propia línea con
    // la clave delante y los vacíos quedan vacíos; sin `-t` los vacíos son "--"
    // y ese "--" se colaría como dirección (misma razón que en `Network`).
    var safe = Network.shellQuote(name)
    var cmd = "LC_ALL=C nmcli -t -f ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns" +
      " con show '" + safe + "' 2>/dev/null"
    if (con.dispositivo !== "") {
      // La dirección EN VIVO de la interfaz: en DHCP el perfil guarda vacío y
      // sin esto el formulario no diría qué IP tiene la máquina AHORA.
      cmd += "; echo '#live'; ip -4 -o addr show dev '" +
        Network.shellQuote(con.dispositivo) + "' 2>/dev/null | awk '{print $4}' | head -n1"
    }
    root._formRows = []
    formProc.command = ["sh", "-c", cmd]
    formProc.running = true
  }

  function _clearForm(): void {
    root.manual = false
    root.dir = ""
    root.puerta = ""
    root.dns = ""
    root.vivo = ""
    root.aplicando = false
  }

  property var _formRows: []

  Process {
    id: formProc
    command: []
    stdout: SplitParser {
      onRead: (data) => root._formRows.push(data)
    }
    onExited: (code, status) => root.commitForm()
  }

  function commitForm(): void {
    var method = "", d = "", g = "", s = "", live = ""
    var liveSection = false
    for (var i = 0; i < root._formRows.length; i++) {
      var line = root._formRows[i]
      if (line.trim() === "#live") { liveSection = true; continue }
      if (liveSection) {
        var lv = line.trim()
        if (lv !== "" && live === "") live = lv
        continue
      }
      var p = line.indexOf(":")
      if (p < 0) continue
      var key = line.slice(0, p)
      var val = Network.unescapeNm(line.slice(p + 1)).trim()
      if (key === "ipv4.method") method = val
      else if (key === "ipv4.addresses") d = val
      else if (key === "ipv4.gateway") g = val
      else if (key === "ipv4.dns") s = val
    }
    root.manual = method === "manual"
    root.dir = d
    root.puerta = g
    root.dns = s
    root.vivo = live
    root.formListo = true
  }

  // ── Escribir el IPv4 del perfil abierto ────────────────────────────────────
  //
  // Los valores no son secretos (dirección, enlace, DNS), así que van en el
  // comando como en `Network.applyIpv4`. `aplicar` guarda el perfil y, si está
  // ACTIVO, lo reactiva para que el cambio se note ya: cambiar de DHCP a
  // estática sin reactivar no toca la interfaz y el formulario seguiría
  // enseñando la IP de antes. Un perfil INACTIVO solo se guarda: levantarlo
  // sería conectarlo sin que nadie lo pidiera.
  function aplicar(manualOn: bool, address: string, gateway: string, servers: string): void {
    if (root.perfil === "" || root.aplicando) return
    var safe = Network.shellQuote(root.perfil)
    var up = root.perfilActivo ? "1" : "0"
    var reactivate = "if [ $rc -eq 0 ] && [ " + up + " -eq 1 ]; then " +
      "LC_ALL=C nmcli connection up '" + safe + "' 2>&1; rc=$?; fi; exit $rc"
    var cmd
    if (manualOn) {
      cmd = "LC_ALL=C nmcli connection modify '" + safe + "'" +
        " ipv4.method manual" +
        " ipv4.addresses '" + Network.shellQuote(address) + "'" +
        " ipv4.gateway '" + Network.shellQuote(gateway) + "'" +
        " ipv4.dns '" + Network.shellQuote(servers) + "'" +
        " ipv4.ignore-auto-dns yes 2>&1; rc=$?; " + reactivate
    } else {
      // De vuelta a DHCP: se limpian los valores estáticos para que no queden
      // restos, y el DNS automático vuelve a mandar.
      cmd = "LC_ALL=C nmcli connection modify '" + safe + "'" +
        " ipv4.method auto ipv4.addresses '' ipv4.gateway '' ipv4.dns ''" +
        " ipv4.ignore-auto-dns no 2>&1; rc=$?; " + reactivate
    }
    root.formError = ""
    root.aplicando = true
    root._applyRows = []
    applyProc.command = ["sh", "-c", cmd]
    applyProc.running = true
  }

  property var _applyRows: []

  Process {
    id: applyProc
    command: []
    stdout: SplitParser {
      onRead: (data) => root._applyRows.push(data)
    }
    stderr: SplitParser {
      onRead: (data) => root._applyRows.push(data)
    }
    onExited: (code, status) => root.commitApply(code)
  }

  function commitApply(code: int): void {
    root.aplicando = false
    var out = root._applyRows.join("\n").trim()
    if (code !== 0) {
      var msg = Network._compactError(out)
      root.formError = msg !== "" ? msg : "No se pudo aplicar el cambio"
    } else {
      root.formError = ""
    }
    // Se relee lo GUARDADO (no lo tecleado) y se avisa a Network: si la
    // reactivación reinició la conexión, la píldora tiene que enterarse.
    if (root.perfil !== "") root.abrir(root.perfil)
    Network.refresh()
    root.refresh()
  }

  // ── Subir / bajar una conexión ─────────────────────────────────────────────
  //
  // Las VPN se DESVÍAN a `Vpn.profileAction`: es quien sabe que NetworkManager
  // no encadena dos túneles (baja el viejo antes de subir el nuevo) y que un
  // túnel levantado por el cliente de Proton se corta con SU cliente. Si aquí se
  // hiciera un `nmcli con up` a secas, un perfil VPN fallaría con "already
  // active" dejando al usuario con un error que no explica nada.
  //
  // El resto (cable, wifi guardado) es un `con up`/`con down` directo.
  function act(name: string, up: bool): void {
    if (name === "" || root.actuando) return
    var con = null
    for (var i = 0; i < root.conexiones.length; i++)
      if (root.conexiones[i].nombre === name) { con = root.conexiones[i]; break }
    var tipo = con !== null ? con.tipo : ""
    if (tipo === "vpn") {
      Vpn.profileAction(name, up)
      return
    }
    root.actError = ""
    root.actuando = true
    var safe = Network.shellQuote(name)
    actProc.command = ["sh", "-c",
      "LC_ALL=C nmcli connection " + (up ? "up" : "down") + " '" + safe + "' 2>&1"]
    actProc.running = true
  }

  Process {
    id: actProc
    command: []
    stdout: StdioCollector {
      id: actOut
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: actErr
      waitForEnd: true
    }
    onExited: (code, status) => root.commitAct(code)
  }

  function commitAct(code: int): void {
    root.actuando = false
    // La salida va por stderr en nmcli (o por stdout, según el caso): se mira
    // la de atrás si la delantera viene vacía, igual que en `Vpn.finishAction`.
    var out = String(actErr.text || "").trim()
    if (out === "") out = String(actOut.text || "").trim()
    if (code !== 0 && out !== "") {
      root.actError = Network._compactError(out)
    } else {
      root.actError = ""
    }
    // La píldora se entera por su propio monitor, pero refrescar aquí no cuesta
    // nada y hace que la próxima lectura del panel no muestre el estado viejo.
    root.refresh()
    Network.refresh()
  }

  // ── Olvidar un perfil guardado ─────────────────────────────────────────────
  //
  // Mismo comando que `Network.forget` (`nmcli connection delete`, que además
  // tira el túnel si el perfil es VPN y está arriba), pero con el estado propio:
  // el panel tiene que saber que hay un borrado EN CURSO para no leer la lista
  // a medias y para no reabrir el formulario de un perfil que ya no existe.
  //
  // Si el perfil borrado es el que estaba abierto en el formulario, se cierra
  // aquí mismo: leer o escribir un perfil recién borrado daría un error que no
  // explica nada, y el panel solo reabrirá si alguien lo pide otra vez.
  function forget(name: string): void {
    if (name === "" || root.borrando || root.actuando) return
    var con = null
    for (var i = 0; i < root.conexiones.length; i++)
      if (root.conexiones[i].nombre === name) { con = root.conexiones[i]; break }
    if (con === null) {
      root.borrandoCual = ""
      return
    }
    if (root.perfil === name) root.abrir("")
    root.borrando = true
    root.borrandoCual = name
    var safe = Network.shellQuote(name)
    forgetProc.command = ["sh", "-c",
      "LC_ALL=C nmcli connection delete '" + safe + "' 2>&1"]
    forgetProc.running = true
  }

  Process {
    id: forgetProc
    command: []
    stdout: StdioCollector {
      id: forgetOut
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: forgetErr
      waitForEnd: true
    }
    onExited: (code, status) => root.commitForget(code)
  }

  function commitForget(code: int): void {
    root.borrando = false
    root.borrandoCual = ""
    var out = String(forgetErr.text || "").trim()
    if (out === "") out = String(forgetOut.text || "").trim()
    if (code !== 0 && out !== "") {
      // Si el perfil no existía (carrera) o nmcli se negó, se relee igual: la
      // lista que ve el panel tiene que ser la verdad, no la esperanza.
      root.formError = Network._compactError(out)
    }
    root.refresh()
    Network.refresh()
  }
}
