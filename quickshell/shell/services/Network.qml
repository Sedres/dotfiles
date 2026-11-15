pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import QtQml.Models
import qs.components.widgets

// Red (NetworkManager) sin polling:
//  - `nmcli monitor` emite eventos ante cambios de estado (conectar, colgar,
//    radio…); al recibirlos se relee todo una sola vez.
//  - La señal y las redes visibles no emiten eventos: un Timer de 15 s
//    refresca la lista (barato) mientras el radio wifi esté activo.
//  - Expone: estado wifi (connected/ssid/signal/bars), radio (radioOn),
//    ethernet, el listado `networks` para los ajustes de wifi y las acciones
//    toggleWifi/rescan/connectTo.
//  - LC_ALL=C en todos los nmcli porque los campos ACTIVE/IN-USE son
//    localizados ("sí") y así el parseo es estable en cualquier idioma.
Singleton {
  id: network

  property bool connected: false     // hay wifi conectado (device state)
  property string ssid: ""
  property int signal: 0             // 0..100
  property bool ethernet: false      // hay ethernet conectado
  property bool radioOn: false       // radio wifi habilitado

  // Tipo de la conexión PRIMARIA de NetworkManager: "wifi" o "ethernet", o ""
  // si no hay ninguna ruta por defecto física (sin internet, o el default va
  // por otra interfaz — ahí interesa el soporte físico). Es lo que
  // dirime qué icono manda cuando wifi y cable están activos a la vez: al
  // compartir internet por cable, el wifi sigue conectado (es el que da
  // internet) y sin esto el icono se quedaba en wifi y no reflejaba el cable.
  property string primaryType: ""

  // La primaria, con reserva: si no hay ruta por defecto (p. ej. un wifi sin
  // internet o un cable aislado) se usa la conexión física que haya, cable
  // primero. Nunca hay a la vez una primaria vacía y `networkActive` false.
  readonly property string primary: network.primaryType !== ""
    ? network.primaryType
    : (network.ethernet ? "ethernet" : (network.connected ? "wifi" : ""))

  readonly property bool networkActive: network.connected || network.ethernet

  readonly property int bars: network.connected
    ? (network.signal >= 80 ? 4 : network.signal >= 60 ? 3 : network.signal >= 40 ? 2 : network.signal >= 20 ? 1 : 0)
    : 0

  // Redes visibles para los ajustes de wifi (roles: ssid, signal, secured,
  // inUse, bars).
  ListModel {
    id: networksModel
  }
  readonly property var networks: networksModel

  // Perfiles WIFI guardados por nombre (NetworkManager), SIN los de cable ni
  // bucle: `nmcli con show` trae todo, pero esto solo alimenta la lista de
  // redes, y de ahí solo salen wifi. Si la red está aquí, la contraseña ya está
  // almacenada y basta un clic para conectar.
  //
  // Además es la fuente de la sección «Guardadas» de la hoja de Wi‑Fi: los que
  // no estén a la vista (fuera de alcance) siguen apareciendo ahí para poder
  // editar su IP sin conectarse a ellos.
  property var savedWifiProfiles: []

  function hasSavedConnection(name: string): bool {
    return name !== "" && network.savedWifiProfiles.indexOf(name) >= 0
  }

  // ── Re-lectura: lista de redes + entorno (radio/ethernet/wifi) ─────────────
  // `--rescan no`: usa la caché de red NM sin provocar un escaneo RF real en
  // cada refresco de 15 s (el escaneo inalámbrico es caro en CPU y batería).
  // El escaneo bajo demanda solo ocurre con la acción explícita `rescan()`.
  //
  // La barra NO se pide a nmcli (`-f BARS`): se calcula aquí desde el porcentaje
  // con la misma escala que `bars` y `commitList`, para que haya una sola
  // definición de qué es "3 barras" en el sitio.
  StdioProcess {
    id: listProcess
    command: ["sh", "-c",
      "LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null"]
    onFinished: (out, code) => {
      network._bufferList = String(out).trim().split("\n").filter(x => x !== "")
      network.commitList()
      if (network._listRefreshPending) {
        network._listRefreshPending = false
        network._bufferList = []
        listProcess.command = listProcess.command
        listProcess.start()
      }
    }
  }

  // Proceso encapsulado (StdioProcess).
  StdioProcess {
    id: envProcess
    command: ["sh", "-c",
      "r=$(LC_ALL=C nmcli -t -f WIFI radio 2>/dev/null); " +
      "st=$(LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null); " +
      "e=$(printf '%s\\n' \"$st\" | awk -F: '$2==\"ethernet\" && $3 ~ /^connected/ {print \"y\"; exit}'); " +
      "w=$(printf '%s\\n' \"$st\" | awk -F: '$2==\"wifi\" && $3 ~ /^connected/ {print \"y\"; exit}'); " +
      "p=$(for dev in $(ip -o route show default 2>/dev/null | " +
      "awk '{for(i=1;i<=NF;i++) if($i==\"dev\"){print $(i+1)}}'); do " +
      "t=$(printf '%s\\n' \"$st\" | awk -F: -v d=\"$dev\" '$1==d {print $2; exit}'); " +
      "case \"$t\" in ethernet|wifi) echo \"$t\"; break;; esac; done); " +
      "ct=$(LC_ALL=C nmcli -t -f NAME,TYPE connection show 2>/dev/null); " +
      "c=$(printf '%s\\n' \"$ct\" | sed -n 's/:802-11-wireless$//p' | tr '\\n' ';'); " +
      "echo \"${r:-disabled}|${e:-n}|${w:-n}|${c}|${p}\""]
    onFinished: (out, code) => {
      network.onEnvData(String(out).trim())
      if (!network._envRefreshPending) return
      network._envRefreshPending = false
      envProcess.command = envProcess.command
      envProcess.start()
    }
  }

  // Marca de "hay un refresco pendiente para el entorno". Vive como propiedad y
  // no como variable dentro de la función para que se pueda leer desde el
  // `onExited` del proceso.
  property bool _envRefreshPending: false
  property bool _connReadPending: false
  property bool _ipv4ReadPending: false
  property bool _listRefreshPending: false

  // Reparte una fila `NOMBRE:TIPO:DEVICE` desde la DERECHA. Ni el tipo ni el
  // dispositivo llevan ':' (son palabras cortas de NetworkManager), así que los
  // dos últimos ':' son los separadores fiables y el nombre es lo que queda. Es
  // lo que hace falta para que un perfil llamado "Casa: Ámsterdam" llegue entero
  // a `nmcli con up`.
  function splitNmRow(raw: string): var {
    var d = raw.lastIndexOf(":")
    if (d < 0) return null
    var device = raw.slice(d + 1)
    var rest = raw.slice(0, d)
    var t = rest.lastIndexOf(":")
    if (t < 0) return null
    return { name: rest.slice(0, t), type: rest.slice(t + 1), device: device }
  }

  // nmcli en modo `-t` escapa ':' y '\' para que no rompan el formato. Se
  // desescapa con un centinela intermedio, como en `onEnvData`: si se cambiara
  // primero el '\' por '\', la secuencia que protege al ':' se desharia antes de
  // tiempo.
  function unescapeNm(s: string): string {
    return s.replace(/\\:/g, "\u0001").replace(/\\\\/g, "\\")
      .replace(/\u0001/g, ":")
  }

  // ── Detalles de red (IPv4) de la conexión ACTIVA — lectura A DEMANDA ─────────
  //
  // Qué conexión se edita lo decide la conexión FÍSICA en uso: la primaria de
  // NetworkManager (la Wi‑Fi si vas por Wi‑Fi, la cableada si vas por cable),
  // que es la misma que decide el icono de la isla (`primary`). Se lee A DEMANDA,
  // al abrir la hoja de ajustes IPv4:
  // es un dato que no cambia solo y que solo se mira cuando hay algo que pintar,
  // así que meterlo en el refresco de 15 s sería otro `nmcli` para nada.
  //
  // El NOMBRE de la conexión sale de `dev status`, no de `con show`: en
  // `con show` el TYPE es el de CONEXIÓN ("802-11-wireless"/"802-3-ethernet") y
  // habría que traducirlo; en `dev status` TYPE ya es "wifi"/"ethernet" —el
  // mismo vocabulario que `primaryType`— y el nombre de la conexión viene en el
  // ÚLTIMO campo (puede llevar ':' escapado, ver `splitDevRow`/`unescapeNm`).
  property string activeConnection: ""
  property string activeConnectionType: ""    // "wifi" | "ethernet" | ""
  property string activeConnectionDevice: ""

  // Qué conexión hay que leer/editar: "" = la PRIMARIA (comportamiento de
  // siempre), o un TIPO de enlace ("wifi"/"ethernet") para leer ESA aunque no
  // lleve el tráfico. Lo fija `refreshNetDetails` al abrir cada hoja: con las
  // dos fichas de red separadas, cada una tiene SUS ajustes avanzados y no debe
  // pasar que la IP de la hoja de Wi‑Fi edite la del cable solo porque el cable
  // sea la primaria (ni al revés).
  property string editTarget: ""

  // Nombre de un PERFIL concreto que editar, o "" para lo de arriba. Lo usa la
  // lista de Wi‑Fi: el botón de ajustes de una red GUARDADA abre SU IPv4 sin
  // necesidad de estar conectado a ella (la IP se lee del perfil, no del
  // dispositivo). Con esto el editor deja de depender de que haya conexión.
  property string editProfile: ""
  // ¿El perfil editado (`editProfile`) es el que está activo ahora? Solo si lo
  // está tiene sentido REACTIVARLO al aplicar: un perfil inactivo se modifica y
  // ya se aplicará cuando se conecte (no se levanta solo).
  property bool editProfileActive: false

  // ¿«Aplicar» debe REACTIVAR la conexión? Sí salvo que se esté editando un
  // perfil concreto que está INACTIVO: levantarlo lo CONECTARÍA, y eso no es lo
  // que se ha pedido (solo se guarda el perfil; se aplicará al conectarse).
  readonly property bool applyNeedsUp: network.editProfile === "" || network.editProfileActive

  property bool ipv4Loaded: false             // la lectura terminó (dato fresco)
  property bool ipv4Manual: false             // método = manual (IP estática)
  property string ipv4Address: ""             // "192.168.1.50/24" (vacío = DHCP)
  property string ipv4Gateway: ""
  property string ipv4Dns: ""                 // separados por comas
  // La dirección EN VIVO (la que tiene ahora la interfaz, la dé DHCP o la
  // estática). Es la que se enseña en la hoja; `ipv4Address` es lo GUARDADO en
  // el perfil, que en DHCP va vacío aunque la interfaz tenga IP.
  property string ipv4Live: ""

  // Feedback de la última aplicación (error de nmcli) y marca de "aplicando".
  property string netError: ""
  property bool netBusy: false

  // Lee TODO lo que hace falta en UNA pasada, en dos secciones marcadas:
  //  - `#dev` (`dev status`): estado de cada interfaz y conexión montada. Es lo
  //    que permite preferir la PRIMARIA y editar por TIPO.
  //  - `#con` (`con show`): TODOS los perfiles guardados —activos o no— con su
  //    tipo, su marca de activo y su dispositivo. Es lo que permite editar un
  //    PERFIL concreto aunque no esté conectado (ver `editProfile`).
  // Las dos en el MISMO proceso: así una lectura ya en marcha sirve para
  // cualquiera de los dos objetivos (el objetivo solo decide qué sección se
  // mira) y cambiar de hoja mientras corre no deja datos de la forma equivocada.
  StdioProcess {
    id: activeConnProcess
    command: ["sh", "-c",
      "echo '#dev'; LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status 2>/dev/null; " +
      "echo '#con'; LC_ALL=C nmcli -t -f NAME,TYPE,ACTIVE,DEVICE con show 2>/dev/null"]
    onFinished: (out, code) => {
      var lines = String(out).split("\n")
      for (var i = 0; i < lines.length; i++) network.onConnLine(lines[i])
      network.commitActiveConn()
      if (network._connReadPending) {
        network._connReadPending = false
        network._devRows = []
        network._conRows = []
        activeConnProcess.command = activeConnProcess.command
        activeConnProcess.start()
      }
    }
  }

  property var _devRows: []
  property var _conRows: []
  property string _connSection: ""

  function onConnLine(raw: string): void {
    var line = raw.trim()
    if (line === "") return
    if (line === "#dev") { network._connSection = "d"; return }
    if (line === "#con") { network._connSection = "c"; return }
    if (network._connSection === "d") network._devRows.push(raw)
    else if (network._connSection === "c") network._conRows.push(raw)
  }

  // Lee `ipv4.*` del perfil elegido. Se usa `-f` con `-t` (y NO `-g`) porque
  // con `-t` cada valor sale en su propia línea CON la clave delante
  // ("ipv4.dns:") y los vacíos quedan VACÍOS; sin `-t`, nmcli pinta los vacíos
  // como "--" y ese "--" se colaría como dirección. Con `-g` las líneas vacías
  // se pueden descartar y el orden se correría, mezclando puerta de enlace y DNS.
  // `-t` escapa ':' y '\', y `unescapeNm` ya lo deshace.
  StdioProcess {
    id: ipv4Process
    command: []
    onFinished: (out, code) => {
      var lines = String(out).split("\n")
      if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop()
      network._ipv4Rows = lines
      network.commitIpv4()
      if (network._ipv4ReadPending) {
        network._ipv4ReadPending = false
        network.readIpv4(network.activeConnectionDevice)
      }
    }
  }

  property var _ipv4Rows: []

  function refreshNetDetails(kind: string, profile: string): void {
    var changed = network.editTarget !== kind || network.editProfile !== profile
    network.editTarget = kind
    network.editProfile = profile
    // Al cambiar de objetivo se limpia el error anterior; no se limpia en cada
    // relectura (p. ej. tras «Aplicar»), para que un fallo de nmcli siga visible.
    if (changed) {
      network._clearDetails()
      network.netError = ""
    }
    network.ipv4Loaded = false
    if (activeConnProcess.running) {
      network._connReadPending = true
      return
    }
    network._devRows = []
    network._conRows = []
    activeConnProcess.command = activeConnProcess.command
    activeConnProcess.start()
  }

  // Parte una fila `DEVICE:TYPE:STATE:CONNECTION`. Los TRES primeros campos no
  // llevan ':' (dispositivo, tipo y estado son palabras), así que se parte por
  // los tres primeros ':' y el nombre de la conexión es TODO lo que queda — que
  // puede haber escapado ':' dentro (se desescapa con `unescapeNm`).
  function splitDevRow(raw: string): var {
    var a = raw.indexOf(":")
    if (a < 0) return null
    var b = raw.indexOf(":", a + 1)
    if (b < 0) return null
    var c = raw.indexOf(":", b + 1)
    if (c < 0) return null
    return {
      device: raw.slice(0, a),
      type: raw.slice(a + 1, b),
      state: raw.slice(b + 1, c),
      connection: raw.slice(c + 1)
    }
  }

  function commitActiveConn(): void {
    // Un PERFIL concreto (botón de ajustes de una red guardada): se resuelve por
    // nombre en `con show`, esté o no activo, y su IP sale del perfil guardado.
    if (network.editProfile !== "") { network.commitNamedProfile(); return }

    var best = null
    for (var i = 0; i < network._devRows.length; i++) {
      var row = network._devRows[i].trim()
      if (row === "") continue
      var r = network.splitDevRow(row)
      if (r === null) continue
      if (r.type !== "wifi" && r.type !== "ethernet") continue
      // El estado puede ser "connected" o "connected (externally)"; el prefijo
      // vale para los dos. "connecting" NO cuenta: todavía no hay IP que editar.
      if (r.state.indexOf("connected") !== 0) continue
      if (r.connection === "") continue
      // Con objetivo explícito (la hoja que se abrió) solo cuenta ESE tipo: la
      // IP de la hoja de Wi‑Fi nunca acaba editando la conexión del cable.
      if (network.editTarget !== "" && r.type !== network.editTarget) continue
      var cand = {
        name: network.unescapeNm(r.connection),
        type: r.type,
        device: r.device
      }
      if (best === null) best = cand
      // La PRIMARIA manda: con wifi y cable a la vez se edita la que lleva el
      // tráfico (la misma que decide el icono, ver `primary`).
      if (network.primary !== "" && r.type === network.primary) { best = cand; break }
    }

    if (best === null) {
      // Sin conexión física activa no hay nada que editar: la hoja lo dirá y el
      // botón de aplicar quedará muerto.
      network._clearDetails()
      network.ipv4Loaded = true
      return
    }

    network.activeConnection = best.name
    network.activeConnectionType = best.type
    network.activeConnectionDevice = best.device
    network.readIpv4(best.device)
  }

  // Resuelve el perfil pedido en `con show` y lee su IPv4. Puede no estar: el
  // perfil se borró entre pintar el botón y pulsarlo. Entonces se comporta como
  // "sin conexión", que es la verdad — no se inventa una conexión.
  function commitNamedProfile(): void {
    var found = null
    for (var i = 0; i < network._conRows.length; i++) {
      var raw = network._conRows[i].trim()
      if (raw === "") continue
      var r = network.splitConRow(raw)
      if (r === null) continue
      if (network.unescapeNm(r.name) !== network.editProfile) continue
      found = r
      break
    }
    if (found === null) {
      network._clearDetails()
      network.ipv4Loaded = true
      return
    }
    network.activeConnection = network.unescapeNm(found.name)
    network.activeConnectionType = network.mapConType(found.type)
    network.activeConnectionDevice = found.device
    network.editProfileActive = found.active
    network.readIpv4(found.device)
  }

  // `con show` da `NAME:TYPE:ACTIVE:DEVICE`. Los TRES últimos campos no llevan
  // ':' (tipo, "yes"/"no" y dispositivo), así que se parte desde la DERECHA por
  // los tres últimos ':' y el nombre queda entero a la izquierda — aunque lleve
  // ':' escapado (lo deshace `unescapeNm`). Ojo: NO vale reutilizar `splitNmRow`
  // dos veces, porque tras quitar dos campos solo queda UN ':' y `splitNmRow`
  // exige dos.
  function splitConRow(raw: string): var {
    var d = raw.lastIndexOf(":")
    if (d < 0) return null
    var rest1 = raw.slice(0, d)
    var a = rest1.lastIndexOf(":")
    if (a < 0) return null
    var rest2 = rest1.slice(0, a)
    var t = rest2.lastIndexOf(":")
    if (t < 0) return null
    return {
      name: rest2.slice(0, t),
      type: rest2.slice(t + 1),
      active: rest1.slice(a + 1) === "yes",
      device: raw.slice(d + 1)
    }
  }

  // El TYPE de `con show` es el de CONEXIÓN ("802-11-wireless"/"802-3-ethernet"),
  // no el vocabulario de `dev status` ("wifi"/"ethernet"). Se traduce para que
  // `activeConnectionType` signifique lo mismo venga de donde venga.
  function mapConType(t: string): string {
    if (t === "802-11-wireless") return "wifi"
    if (t === "802-3-ethernet") return "ethernet"
    return ""
  }

  // "Sin conexión que editar": la hoja lo dice y «Aplicar» queda muerto.
  function _clearDetails(): void {
    network.activeConnection = ""
    network.activeConnectionType = ""
    network.activeConnectionDevice = ""
    network.editProfileActive = false
    network.ipv4Manual = false
    network.ipv4Address = ""
    network.ipv4Gateway = ""
    network.ipv4Dns = ""
    network.ipv4Live = ""
  }

  // Lee `ipv4.*` del perfil ya resuelto (`activeConnection`) y, si hay
  // dispositivo, también su dirección EN VIVO en dos bloques de UN proceso:
  // primero el perfil guardado (`-f` con clave) y tras el centinela `#live` la
  // dirección de la interfaz (`ip -o`, campo 4 = "192.168.1.42/24"). Sin
  // dispositivo (perfil inactivo) no hay sección `#live`: no hay interfaz.
  function readIpv4(device: string): void {
    if (ipv4Process.running) { network._ipv4ReadPending = true; return }
    network._ipv4ReadPending = false
    var safe = network.shellQuote(network.activeConnection)
    var cmd = "LC_ALL=C nmcli -t -f ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns" +
      " con show '" + safe + "' 2>/dev/null; "
    if (device !== "") {
      cmd += "echo '#live'; ip -4 -o addr show dev '" +
        network.shellQuote(device) + "' 2>/dev/null | awk '{print $4}' | head -n1"
    }
    network._ipv4Rows = []
    ipv4Process.command = ["sh", "-c", cmd]
    ipv4Process.start()
  }

  function commitIpv4(): void {
    var method = "", addr = "", gw = "", dns = "", live = ""
    var liveSection = false
    for (var i = 0; i < network._ipv4Rows.length; i++) {
      var line = network._ipv4Rows[i]
      if (line.trim() === "#live") { liveSection = true; continue }
      if (liveSection) {
        var lv = line.trim()
        if (lv !== "" && live === "") live = lv
        continue
      }
      var p = line.indexOf(":")
      if (p < 0) continue
      var key = line.slice(0, p)
      var val = network.unescapeNm(line.slice(p + 1)).trim()
      if (key === "ipv4.method") method = val
      else if (key === "ipv4.addresses") addr = val
      else if (key === "ipv4.gateway") gw = val
      else if (key === "ipv4.dns") dns = val
    }
    network.ipv4Manual = method === "manual"
    network.ipv4Address = addr
    network.ipv4Gateway = gw
    network.ipv4Dns = dns
    network.ipv4Live = live
    network.ipv4Loaded = true
  }

  // Escapa un valor para meterlo entre comillas simples en `sh -c`.
  function shellQuote(s: string): string {
    return String(s).replace(/'/g, "'\\''")
  }

  StdioProcess {
    id: applyProcess
    command: []
    onFinished: (out, code) => {
      var lines = String(out).split("\n")
      if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop()
      network._applyRows = lines
      network.commitApply(code)
    }
  }

  property var _applyRows: []

  // Aplica el método IPv4 a la conexión activa. **Los valores NO son secretos**
  // (dirección, puerta de enlace, DNS), así que van en el comando y no en el
  // entorno como la clave del wifi.
  //
  // `nmcli connection modify` guarda el perfil, pero el cambio de IPv4 no se
  // aplica a una conexión YA activa: hace falta reactivarla, y de ahí el
  // `connection up`. Eso reinicia la conexión (en Wi‑Fi, un reconecte breve) —
  // es el precio de cambiar de DHCP a estática o al revés. Salvo que la conexión
  // editada NO esté activa (`applyNeedsUp`): entonces solo se guarda el perfil,
  // porque levantarla la conectaría sin haberlo pedido.
  function applyIpv4(manual: bool, address: string, gateway: string, dns: string): void {
    if (network.activeConnection === "" || network.netBusy) return
    var safe = network.shellQuote(network.activeConnection)
    var up = network.applyNeedsUp ? "1" : "0"
    var reactivate = "if [ $rc -eq 0 ] && [ " + up + " -eq 1 ]; then " +
      "LC_ALL=C nmcli connection up '" + safe + "' 2>&1; rc=$?; fi; exit $rc"
    var cmd
    if (manual) {
      cmd = "LC_ALL=C nmcli connection modify '" + safe + "'" +
        " ipv4.method manual" +
        " ipv4.addresses '" + network.shellQuote(address) + "'" +
        " ipv4.gateway '" + network.shellQuote(gateway) + "'" +
        " ipv4.dns '" + network.shellQuote(dns) + "'" +
        " ipv4.ignore-auto-dns yes 2>&1; rc=$?; " + reactivate
    } else {
      // Volver a DHCP: se LIMPIAN los valores estáticos (dirección, puerta de
      // enlace y DNS vacíos) para que no queden restos del modo manual, y se
      // devuelve el DNS automático (`ignore-auto-dns no`).
      cmd = "LC_ALL=C nmcli connection modify '" + safe + "'" +
        " ipv4.method auto ipv4.addresses '' ipv4.gateway '' ipv4.dns ''" +
        " ipv4.ignore-auto-dns no 2>&1; rc=$?; " + reactivate
    }
    network.netError = ""
    network.netBusy = true
    network._applyRows = []
    applyProcess.command = ["sh", "-c", cmd]
    applyProcess.start()
  }

  function commitApply(code: int): void {
    network.netBusy = false
    var out = network._applyRows.join("\n").trim()
    if (code !== 0) {
      var msg = network._compactError(out)
      network.netError = msg !== "" ? msg : "No se pudo aplicar el cambio"
    } else {
      network.netError = ""
    }
    // Releer lo GUARDADO (no lo que se tecleó) y refrescar el entorno: si el
    // cambio reinició la conexión, el icono/tile tienen que enterarse. Se relee
    // con el MISMO objetivo (la hoja abierta sigue abierta), incluido el perfil
    // concreto si se estaba editando una red guardada.
    network.refreshNetDetails(network.editTarget, network.editProfile)
    network.refresh()
  }

  // Acciones (toggle/rescan/connect/disconnect): se disparan y el monitor
  // avisa después. La salida se captura (stdout+stderr) para dar feedback:
  // si una conexión falla (clave errónea, red caída…) se expone en lastError
  // y el panel puede mostrar el motivo y volver a pedir la contraseña.
  // Proceso encapsulado (StdioProcess).
  StdioProcess {
    id: actionProcess
    command: []
    environment: network._actionEnv
    onLineRead: (line) => {
      if (network._actionBuffer !== undefined) network._actionBuffer.push(line)
    }
    onFinished: (out, code) => {
      if (typeof network._actionExited === "function") void network._actionExited(code)
    }
  }

  // ── Watcher de eventos de NetworkManager ───────────────────────────────────
  Process {
    id: monitorProcess
    command: ["setpriv", "--pdeathsig", "TERM", "--", "nmcli", "monitor"]
    stdout: SplitParser {
      onRead: (data) => network.onMonitorEvent(data)
    }
    onExited: (code, status) => monitorRetry.gone()
  }

  // Reintento si nmcli muere (componente compartido).
  WatcherRetry {
    id: monitorRetry
    proc: monitorProcess
  }

  // Los eventos de NetworkManager llegan en ráfagas: una conexión emite
  // scanning → authenticating → associating → 4way_handshake → completed, y
  // refrescar la lista en cada evento la reconstruye a mitad de la interacción
  // (parpadea, la fila se recrea y se pierde el despliegue de contraseña/error).
  // Se rebotan: un solo refresh ~350 ms después del último evento de la ráfaga.
  Timer {
    id: monitorDebounce
    interval: 350
    onTriggered: network.refresh()
  }

  function onMonitorEvent(line: string): void {
    if (line.trim() === "") return
    monitorDebounce.stop()
    monitorDebounce.start()
  }

  // Refresco lento de señal/redes mientras haya radio.
  Timer {
    id: signalRefresh
    interval: 15000
    repeat: true
    running: network.radioOn
    onTriggered: network.refresh()
  }

  property var _bufferList: []
  // Marcas de ausencia por SSID (commitList): cuántas lecturas seguidas lleva
  // una red sin aparecer. Se evita quitar la fila a la primera (parpadeo).
  property var _absentMarks: ({})

  function refresh(): void {
    if (!listProcess.running) {
      network._listRefreshPending = false
      network._bufferList = []
      listProcess.command = listProcess.command
      listProcess.start()
    } else {
      network._listRefreshPending = true
    }
    // La lectura de entorno (radio/ethernet/wifi) no tiene buffer, así que
    // una petición que llega mientras corre no se pierde: se APUNTA y se sirve
    // en cuanto termina. Sin esto, el refresco se descartaba en silencio y el
    // estado se quedaba viejo hasta el siguiente evento del monitor — hasta
    // 15 s.
    if (!envProcess.running) { envProcess.command = envProcess.command; envProcess.start() }
    else network._envRefreshPending = true
  }

  function onEnvData(data: string): void {
    var f = data.trim().split("|")
    // 5 campos: radio, ethernet, wifi, nombres de conexión y tipo primario.
    // Con menos se descarta la línea entera y se pierden wifi y ethernet.
    if (f.length < 5) return
    network.radioOn = f[0] === "enabled"
    network.ethernet = f[1] === "y"
    network.connected = f[2] === "y"
    network.primaryType = f[4] === "ethernet" || f[4] === "wifi" ? f[4] : ""
    // Perfiles wifi guardados (por nombre): sirve para saber si una red
    // protegida ya tiene contraseña almacenada (clic = conectar directo) o hay
    // que pedirla (clic = desplegar el campo de clave), y para pintar la
    // sección «Guardadas» de la hoja con los que no están a la vista.
    var names = []
    if (f[3] !== "") {
      var parts = f[3].split(";")
      for (var i = 0; i < parts.length; i++) {
        var s = parts[i].trim()
        if (s === "") continue
        // nmcli escapa ':' y '\' en -t; desescapar igual que en la lista.
        s = s.replace(/\\:/g, "\u0001").replace(/\\\\/g, "\\").replace(/\u0001/g, ":")
        if (names.indexOf(s) < 0) names.push(s)
      }
    }
    network.savedWifiProfiles = names
  }

  function commitList(): void {
    // En una recarga en caliente la propiedad _absentMarks puede tardar un
    // instante en inicializarse; sin esta guarda commitList reventaría.
    if (network._absentMarks === undefined || network._absentMarks === null)
      network._absentMarks = {}
    // Parsear la lectura nueva: lista de redes sin duplicar por SSID
    // (doble banda: se queda con la mejor señal y el "en uso").
    var next = []
    var idxBySsid = {}
    var found = false
    for (var i = 0; i < network._bufferList.length; i++) {
      var line = network._bufferList[i].trim()
      if (line === "") continue
      // nmcli escapa los ':' del SSID como \: ; desescapar antes de partir.
      var s = line.replace(/\\:/g, "\u0001").replace(/\\\\/g, "\\").replace(/\u0001/g, ":")
      var f = s.split(":")
      // 4 campos, no 5: son IN-USE, SSID, SIGNAL y SECURITY. Con un 5 aquí se
      // descartaba TODA línea (nmcli no da un quinto campo ni cuando SECURITY va
      // vacío, que es cuando sí sale la última `:`) y el servicio se quedaba sin
      // ssid, sin señal y con la lista de redes vacía: el panel pintaba
      // «Buscando…» estando conectado.
      if (f.length < 4) continue
      var inUse = f[0].indexOf("*") >= 0
      var name = f[1] || ""
      if (name === "") continue
      var sig = Math.max(0, Math.min(100, parseInt(f[2], 10) || 0))
      var secured = (f[3] || "") !== ""
      var bars = sig >= 80 ? 4 : sig >= 60 ? 3 : sig >= 40 ? 2 : sig >= 20 ? 1 : 0

      if (inUse) {
        found = true
        network.ssid = name
        network.signal = sig
      }

      var e = idxBySsid[name]
      if (e !== undefined) {
        // Mismo SSID ya visto (2.4/5 GHz): conservar la mejor señal.
        if (sig > next[e].signal || inUse) {
          next[e].signal = sig
          next[e].bars = bars
          next[e].inUse = next[e].inUse || inUse
          next[e].secured = next[e].secured || secured
        }
        continue
      }
      idxBySsid[name] = next.length
      next.push({ ssid: name, signal: sig, secured: secured, inUse: inUse, bars: bars })
    }

    // Merge en sitio contra el modelo actual. NO se hace clear(): recrear los
    // delegados en cada refresh destruiría la fila mientras se escribe la
    // contraseña (se perdería el texto y el error volvería a aparecer).
    // Además, una red que desaparece de UNA sola lectura (AP que parpadea)
    // NO se quita en seguida: solo tras 2 lecturas consecutivas sin verla.
    // Quitarla recrea el delegado y perdería la clave a medio escribir.
    var claimed = {}
    for (var m = networksModel.count - 1; m >= 0; m--) {
      var cur = networksModel.get(m)
      var nu = idxBySsid[cur.ssid] !== undefined ? next[idxBySsid[cur.ssid]] : undefined
      if (nu === undefined) {
        var misses = (network._absentMarks[cur.ssid] || 0) + 1
        if (misses >= 2) {
          delete network._absentMarks[cur.ssid]
          networksModel.remove(m, 1)
        } else {
          network._absentMarks[cur.ssid] = misses
        }
      } else {
        network._absentMarks[cur.ssid] = 0
        if (cur.signal !== nu.signal) networksModel.setProperty(m, "signal", nu.signal)
        if (cur.secured !== nu.secured) networksModel.setProperty(m, "secured", nu.secured)
        if (cur.inUse !== nu.inUse) networksModel.setProperty(m, "inUse", nu.inUse)
        if (cur.bars !== nu.bars) networksModel.setProperty(m, "bars", nu.bars)
        claimed[cur.ssid] = true
      }
    }
    // Redes que no estaban: añadirlas al final.
    for (var k = 0; k < next.length; k++) {
      if (!claimed[next[k].ssid]) networksModel.append(next[k])
    }

    // Podar marcas de ausencia de redes que ya no están en la lista.
    var pruned = {}
    for (var p = 0; p < networksModel.count; p++) {
      var sname = networksModel.get(p).ssid
      if (network._absentMarks[sname] !== undefined) pruned[sname] = network._absentMarks[sname]
    }
    network._absentMarks = pruned

    // Si el AP activo es oculto (no sale en la lista) se conserva el último;
    // solo se limpia cuando NO hay wifi conectado, si no la señal/el nombre
    // parpadearían mientras la red activa falta de una lectura puntual.
    if (!found && !network.connected) {
      network.ssid = ""
      network.signal = 0
    }
  }

  // ── Acciones ────────────────────────────────────────────────────────────────
  // Estado de feedback del último connectTo: la red cuyo intento falló y el
  // motivo (clave errónea, red caída…). El panel muestra esto y re-abre el
  // campo de contraseña.
  property string lastError: ""
  property string lastErrorSsid: ""

  // Token de la acción en curso: onExited solo consume si sigue siendo la misma.
  property int _actionToken: 0
  property var _actionBuffer: []
  property bool _actionIsConnect: false
  property string _actionSsid: ""
  // La acción en curso es un BORRADO de perfil (forget): al terminar hay que
  // releer los guardados, porque borrar un perfil no cambia el estado de
  // ningún dispositivo y nmcli no dispara ningún evento de red por ello.
  property bool _actionForget: false
  // Variables de entorno de la acción en curso. La contraseña del Wi-Fi viaja
  // AQUÍ y no dentro del comando (ver connectTo). `Process.environment` EXTIENDE
  // el entorno heredado (comprobado: con `environment` puesto, HOME/PATH/DBUS
  // siguen llegando al proceso), así que solo hay que añadir la que hace falta.
  property var _actionEnv: ({})

  function _launch(cmd: string, isConnect: bool, ssid: string, env: var): void {
    network._actionIsConnect = isConnect
    network._actionSsid = ssid
    if (isConnect) {
      // Se limpia el error previo al lanzar un intento nuevo para esa red.
      network.lastError = ""
      network.lastErrorSsid = ""
      network._actionToken++
    }
    // Reinicio seguro: si la acción anterior todavía corre, se detiene antes
    // de lanzar la nueva (si no, el clic siguiente podría perderse). El buffer
    // se limpia DESPUÉS de detenerla, no antes: la salida de la anterior puede
    // llegar entre medias y mezclarse con la nueva.
    actionProcess.stop()
    network._actionBuffer = []
    network._actionEnv = (env === undefined || env === null) ? ({}) : env
    actionProcess.environment = network._actionEnv
    actionProcess.command = ["sh", "-c", cmd]
    actionProcess.start()
  }

  // El código de salida de `Process.exited` es un `int`, y `int` es lo que hay que
  // anotar: `number` no es un tipo de QML, así que la anotación anterior se
  // ignoraba (qmllint lo señalaba como unresolved-type) y el parámetro quedaba
  // sin tipo.
  function _actionExited(code: int): void {
    if (!network._actionIsConnect) {
      // Borrado de un perfil (forget): lo único que cambia son los guardados,
      // y eso no lo trae ningún evento de red, así que se pide la relectura a
      // mano (ver `forget`). Se limpia ANTES de releer.
      if (network._actionForget) {
        network._actionForget = false
        network.refresh()
      }
      return
    }
    if (network._actionToken === 0) return
    var out = network._actionBuffer.join("\n").trim()
    // Solo se reporta un fallo si nmcli produjo un mensaje (un proceso
    // detenido por running=false emite exit≠0 sin salida y no debe confundir).
    if (code !== 0 && out !== "") {
      var msg = network._compactError(out)
      // Con una clave errónea el supplicant reporta "psk mismatch" y nmcli
      // devuelve "Secrets were required, but not provided" (confuso: parece
      // que ni se intentó). Se traduce a lenguaje de usuario.
      if (msg.indexOf("Secrets were required") >= 0)
        msg = "Clave incorrecta — comprueba la contraseña"
      network.lastError = msg
      network.lastErrorSsid = network._actionSsid
    } else if (code === 0) {
      network.lastError = ""
      network.lastErrorSsid = ""
    }
  }

  // Reduce la salida de nmcli a una línea legible: la que contiene "Error:"
  // (o "error") si existe; si no, la última línea no vacía.
  function _compactError(raw: string): string {
    var lines = raw.split("\n")
    var last = ""
    for (var i = 0; i < lines.length; i++) {
      var l = lines[i].trim()
      if (l === "") continue
      if (/error/i.test(l)) return l
      last = l
    }
    return last
  }

  function toggleWifi(): void {
    network._launch(
      "nmcli radio wifi " + (network.radioOn ? "off" : "on") + " 2>/dev/null; true",
      false, "")
  }

  function rescan(): void {
    network._launch("nmcli dev wifi rescan 2>/dev/null; true", false, "")
    rescanRefresh.start()
  }

  Timer {
    id: rescanRefresh
    interval: 2500
    onTriggered: network.refresh()
  }

  // Conectar a una red. Sin contraseña = red abierta o perfil guardado con
  // clave almacenada (un clic basta). Con contraseña = red nueva protegida o
  // reintento sobre perfil existente. La salida de nmcli no se descarta: los
  // fallos de clave/red se capturan (ver _actionExited) para dar feedback.
  //
  // La clave NO se pasa como argumento a nmcli en el intento de conexión: se
  // escribe en un fichero temporal 0600 (mktemp) y se entrega con
  // `passwd-file`, que nmcli lee por fichero. Así no aparece en
  // /proc/<pid>/cmdline mientras dura el intento. Solo un `connection modify`
  // final y breve la persiste en el perfil si tuvo éxito (ese modify sí la recibe
  // como argumento: nmcli no acepta passwd-file en `modify`; eliminarlo del todo
  // exigiría un agente de secretos D-Bus, fuera de alcance aquí).
  function connectTo(ssid: string, password: string): void {
    if (actionProcess.running) {
      network.lastError = "Hay una operación de red en curso; espera a que termine"
      network.lastErrorSsid = ssid
      return
    }
    var safe = ssid.replace(/'/g, "'\\''")
    var cmd
    var env = ({})
    if (password !== undefined && password !== "") {
      env = ({ QSPW: String(password) })
      if (network.hasSavedConnection(ssid)) {
        // Perfil existente: se prueba la clave SIN ponerla en la línea de
        // órdenes de nmcli. Se escribe en un fichero 0600 (mktemp) y se pasa
        // con `passwd-file`, que nmcli lee por stdin/fichero; así no aparece en
        // /proc/<pid>/cmdline durante el intento de conexión (solo un `modify`
        // final, breve, la persiste si tuvo éxito).
        cmd = "pwf=$(mktemp); chmod 600 \"$pwf\"; " +
          "printf '802-11-wireless-security.psk:%s\\n' \"$QSPW\" > \"$pwf\"; " +
          "LC_ALL=C nmcli connection modify '" + safe +
          "' 802-11-wireless-security.psk-flags 1 >/dev/null 2>&1; " +
          "LC_ALL=C nmcli connection up '" + safe +
          "' passwd-file \"$pwf\" 2>&1; rc=$?; " +
          "rm -f \"$pwf\"; " +
          "if [ $rc -eq 0 ]; then " +
          "LC_ALL=C nmcli connection modify '" + safe +
          "' 802-11-wireless-security.psk \"$QSPW\"" +
          " 802-11-wireless-security.psk-flags 0 >/dev/null 2>&1; " +
          "else " +
          "LC_ALL=C nmcli connection modify '" + safe +
          "' 802-11-wireless-security.psk-flags 0 >/dev/null 2>&1; " +
          "fi; " +
          "exit $rc"
      } else {
        // Red nueva (sin perfil): se crea sin clave, se prueba con passwd-file y,
        // si tuvo éxito, se guarda la clave; si falló, se borra el perfil.
        cmd = "pwf=$(mktemp); chmod 600 \"$pwf\"; " +
          "printf '802-11-wireless-security.psk:%s\\n' \"$QSPW\" > \"$pwf\"; " +
          "LC_ALL=C nmcli connection add type wifi con-name '" + safe +
          "' ssid '" + safe + "' wifi-sec.key-mgmt wpa-psk >/dev/null 2>&1; " +
          "LC_ALL=C nmcli connection modify '" + safe +
          "' 802-11-wireless-security.psk-flags 2 >/dev/null 2>&1; " +
          "LC_ALL=C nmcli connection up '" + safe +
          "' passwd-file \"$pwf\" 2>&1; rc=$?; " +
          "rm -f \"$pwf\"; " +
          "if [ $rc -eq 0 ]; then " +
          "LC_ALL=C nmcli connection modify '" + safe +
          "' 802-11-wireless-security.psk \"$QSPW\"" +
          " 802-11-wireless-security.psk-flags 0 >/dev/null 2>&1; " +
          "else " +
          "LC_ALL=C nmcli connection delete '" + safe +
          "' >/dev/null 2>&1; " +
          "fi; " +
          "exit $rc"
      }
    } else {
      // Red abierta o perfil guardado con clave almacenada: conectar directo.
      cmd = "LC_ALL=C nmcli dev wifi connect '" + safe + "' 2>&1"
    }
    network._launch(cmd, true, ssid, env)
  }

  // Desconectar el Wi‑Fi (se usa el dispositivo wifi activo).
  function disconnect(): void {
    network._launch(
      "d=$(LC_ALL=C nmcli -t -f DEVICE,TYPE,STATE dev status 2>/dev/null | " +
      "awk -F: '$2==\"wifi\" && $3==\"connected\" {print $1; exit}'); " +
      "LC_ALL=C nmcli dev disconnect \"$d\" 2>/dev/null; true",
      false, "")
  }

  // Olvidar una red GUARDADA: borra su perfil de NetworkManager y con él la
  // contraseña almacenada. Lo usa la sección «Guardadas» de la hoja de Wi‑Fi.
  //
  // Se borra por NOMBRE, que es lo que pinta la fila, y no por SSID: en NM el
  // nombre del perfil suele ser el SSID, pero no tiene por qué serlo. Si el
  // nombre no existe (alguien lo renombró, o ya se borró), nmcli no hace nada y
  // no se borra NADA: se prefiere no actuar a borrar algo que no es.
  //
  // No se desconecta aquí: en la sección solo salen las que NO están a la vista
  // y por tanto no están conectadas. Desconectar es otra acción (`disconnect`).
  function forget(name: string): void {
    if (name === "") return
    var safe = name.replace(/'/g, "'\\''")
    network._actionForget = true
    network._launch("LC_ALL=C nmcli connection delete '" + safe + "' 2>&1", false, "")
  }

  onRadioOnChanged: {
    if (network.radioOn) network.refresh()
  }

  Component.onCompleted: {
    network.refresh()
    monitorProcess.running = true
  }
}
