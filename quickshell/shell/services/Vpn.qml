pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services

// VPN — el túnel y quién lo levanta.
//
// El ESTADO NO SE PREGUNTA AQUÍ, y es lo importante. Una VPN de NetworkManager
// —el wireguard que levanta `protonvpn-cli`, un openvpn, un ipsec— aparece en la
// MISMA salida de `nmcli dev status` que el wifi y el ethernet, así que `Network`
// ya la ve sin que nadie ejecute un proceso nuevo: `Network.vpnActive` es la
// única fuente de verdad de "hay túnel", y se refresca sola con los eventos de
// `nmcli monitor` que la shell ya tenía. Un servicio aparte con su propio
// watcher o su propio temporizador habría sido releer cada pocos segundos lo que
// la shell ya estaba leyendo.
//
// Lo que sí vive aquí es lo que `nmcli` NO cuenta: qué servidor es el que está
// conectado, en qué ciudad, con qué protocolo y con cuánta carga; y las acciones,
// que van por el cliente de Proton.
//
// ACCIONES por `protonvpn` (paquete `protonvpn-cli`): conectar corta por el
// servidor libre más rápido que haya, porque el plan gratis NO deja elegir país
// ("Location selection is not available on the free plan"). Es una limitación del
// plan, no una decisión de aquí, y la hoja la dice en vez de prometer una lista
// de países que no existe.
//
// El botón se ATENÚA si no hay cliente. No al revés: `cliAvailable` nace
// verdadera y solo la lectura inicial puede tumbarla, para que el tile no
// parpadee atenuado durante los primeros milisegundos al arrancar la shell.
Singleton {
  id: vpn

  // ── Lo que ve el panel ─────────────────────────────────────────────────────
  // `connected` sale de Network (no de aquí): si la VPN la levanta otra cosa que
  // no sea el cliente de Proton, el panel la ve igual de encendida.
  readonly property bool connected: Network.vpnActive

  // De dónde sale el túnel que hay ahora. Es una pregunta de tres partes porque
  // cualquiera de las dos fuentes puede estar en silencio: hay túnel Y el cliente
  // dice estar conectado → es suyo; hay túnel Y el cliente calla → es un perfil
  // guardado (u otra cosa que no es el cliente). Con el nombre del perfil a
  // mano, la hoja puede decirlo sin adivinar.
  readonly property bool viaProfile:
    vpn.connected && !vpn.cliReportsConnected && Network.activeVpnProfile !== ""

  // Optimista: se confirma en la primera lectura (ver `applyRead`).
  property bool cliAvailable: true

  property bool signedIn: false
  property string account: ""

  property string server: ""        // "NL-FREE#82"
  property string location: ""      // "Amsterdam, Netherlands"
  property string protocol: ""      // "wireguard"
  property int load: -1             // -1 = no lo dice

  // ¿Dice el cliente que él está conectado? NO es lo mismo que `connected`:
  // `connected` es la verdad (Network, mirando la interfaz) y esta es la opinión
  // del cliente. Sirve para distinguir quién levantó el túnel, que es lo que
  // decide si la hoja enseña la tabla del servidor de Proton o la del perfil.
  property bool cliReportsConnected: false

  property bool busy: false
  property bool busyConnect: false  // qué acción está en curso (para el rótulo)
  // Qué botón está levantando o cortando un PERFIL. Es un flag aparte y no
  // `busyConnect` porque quien mira el rótulo solo necesita saber que hay un
  // túnel levantándose, no quién lo pidió: los dos casos dicen "Conectando…".
  property bool busyProfile: false
  property string lastError: ""

  // El texto corto del tile. Vive AQUÍ y no en el panel para que el tile y la
  // hoja no puedan discrepar sobre qué pone exactamente el estado: cuando la VPN
  // la levanta otro cliente no hay `server`, y el plan es caerse al "Conectado"
  // genérico en vez de inventar un nombre.
  readonly property string shortLabel: {
    if (!vpn.connected) return Lang.tr("vpn.short.off")
    if (vpn.server !== "") return vpn.server
    return Lang.tr("vpn.short.on")
  }

  // Rótulo mientras hay una acción en curso: "Conectando…" / "Cortando…". El
  // tile, el botón grande y el interruptor lo comparten para que el panel no diga
  // una cosa y el tile otra.
  readonly property string busyLabel: {
    if (vpn.busyProfile) return Lang.tr("vpn.busy.connecting")
    return vpn.busyConnect ? Lang.tr("vpn.busy.connecting") : Lang.tr("vpn.busy.stopping")
  }

  // ── Lectura ────────────────────────────────────────────────────────────────
  //
  // Un solo proceso para las dos preguntas (¿está? ¿con quién?), porque las dos
  // son del mismo cliente y en la hoja siempre se necesitan juntas. Cada bloque
  // va con su marca `#` porque las dos salidas son `Clave: valor` y sin ella no
  // se sabe de dónde salió cada línea.
  readonly property string readCmd:
    "if ! command -v protonvpn >/dev/null 2>&1; then echo NOCLI; exit 0; fi; " +
    "echo CLI; " +
    "echo '#s'; protonvpn status 2>&1; " +
    "echo '#i'; protonvpn info 2>&1"

  Process {
    id: readProc
    command: ["sh", "-c", vpn.readCmd]
    stdout: StdioCollector {
      id: readCol
      waitForEnd: true
    }
    onExited: (code, status) => {
      vpn.applyRead(readCol.text)
      // Refresco pedido a mitad de la lectura anterior (ver `refresh`): se sirve
      // ahora. Se limpia ANTES de arrancar, porque `running = true` vuelve a
      // pasar por `refresh()` y marcarla desde dentro sería un bucle.
      if (!vpn._refreshPending) return
      vpn._refreshPending = false
      readProc.running = true
    }
  }

  function applyRead(text: string): void {
    // `protonvpn status` contesta una sola línea ("Status: Disconnected") o cinco;
    // `info` contesta "Account: 'x@y.com'" o un error si la sesión caducó. Se
    // recorre por secciones en vez de por líneas sueltas para no confundir un
    // "Status:" de una con un "Server:" de otra.
    var section = ""
    var account = ""
    var lines = text.split("\n")
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      if (line === "NOCLI") {
        vpn.cliAvailable = false
        vpn.signedIn = false
        return
      }
      if (line === "CLI") { vpn.cliAvailable = true; continue }
      if (line.charAt(0) === "#") { section = line; continue }

      var sep = line.indexOf(":")
      if (sep < 0) continue
      var key = line.slice(0, sep).trim().toLowerCase()
      var value = line.slice(sep + 1).trim()

      if (section === "#s") {
        if (key === "status") {
          // La línea "Status: Connected/Disconnected" NO decide si hay túnel —
          // eso lo dice Network, mirando el dispositivo de verdad, y mandaría más
          // que el cliente—. Lo que sí sirve es para saber QUIÉN levantó el
          // túnel: si el cliente dice "Disconnected" pero hay una interfaz
          // WireGuard arriba, ese túnel no es suyo (es un perfil guardado o lo
          // que sea), y la hoja tiene que teach lo otro en vez de un nombre de
          // servidor vacío.
          var dis = value.toLowerCase().indexOf("disconnected") === 0
          vpn.cliReportsConnected = !dis
          // Y de paso LIMPIA: sin túnel del cliente no hay servidor, y dejarlo
          // puesto hacía que al reconectar en otro se enseñara un instante el
          // nombre del anterior.
          if (dis) {
            vpn.server = ""
            vpn.location = ""
            vpn.protocol = ""
            vpn.load = -1
          }
        } else if (key === "error") {
          // `protonvpn status` contesta "Error: <motivo>" cuando no puede ni
          // siquiera preguntar (sin sesión, sin red). Sin esto el panel se
          // quedaría callado con un `signedIn` en false y el usuario sin saber
          // por qué; con esto el motivo sale en la hoja, en rojo.
          vpn.lastError = value
        } else if (key === "server") {
          // "NL-FREE#82 in Amsterdam, Netherlands" → nombre + ubicación. Se parte
          // por " in " y no por el espacio porque los nombres de servidor llevan
          // su "#" pero nunca esa palabra dentro.
          var parts = value.split(" in ")
          vpn.server = parts[0]
          vpn.location = parts.length > 1 ? parts.slice(1).join(" in ") : ""
        } else if (key === "load") {
          vpn.load = parseInt(value, 10) || 0
        } else if (key === "protocol") {
          vpn.protocol = value
        }
      } else if (section === "#i") {
        if (key === "account") {
          // Se le quitan las comillas del cliente ('x@y.com') para que el texto
          // que se pinta en la hoja sea el correo y no el correo entrecomillado.
          account = value.replace(/^'/, "").replace(/'$/, "")
        }
      }
    }
    // La cuenta se decide AL FINAL y no sobre la marcha: el cliente solo dice si
    // hay sesión con esa línea, así que si no aparece es que no la hay —tanto si
    // `status` falló como si simplemente no la ha dado. Lo que NO se hace aquí es
    // vaciar servidor/ubicación/protocolo cuando la lectura viene incompleta: un
    // fallo puntual no debe apagar el servidor que se está enseñando.
    vpn.account = account
    vpn.signedIn = account !== ""
  }

  // ── Acciones ───────────────────────────────────────────────────────────────
  //
  // `command` es un array con el binario DIRECTO, sin envoltorio `sh`: Quickshell
  // solo mata al hijo directo al cerrar el panel, y con un `sh -c` de por medio
  // el proceso se quedaría conectado a medio hacer.
  Process {
    id: actionProc
    command: []
    stdout: StdioCollector {
      id: actOut
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: actErr
      waitForEnd: true
    }
    onExited: (code, status) => vpn.finishAction(code, actOut.text, actErr.text)
  }

  function finishAction(code: int, out: string, err: string): void {
    vpn.busy = false
    // El cliente de Proton NO es de fiar con el CÓDIGO DE SALIDA: `protonvpn
    // disconnect` termina con 1 y escribe "Disconnected." por stderr aunque
    // todo haya ido bien (comprobado en terminal). Fiarse de `code != 0` para
    // decidir si ha fallado llenaba el panel de errores fantasma.
    //
    // Lo que sí es fiable es el TEXTO, y aquí mandan los dos formatos: el cliente
    // de Proton escribe "Error: <motivo>" y nmcli escribe "Error: failed to
    // activate connection…", pero también cosas que NO llevan los dos puntos
    // ("unknown connection", "se requiere una contraseña"). Por eso se mira solo
    // el prefijo "Error" y se enseña el texto entero, sin recortar: aquí el
    // motivo de un fallo de polkit o de una config importa entero.
    // El código de salida solo se usa para el caso mudo: no imprimió nada y
    // devolvió algo distinto de cero, que de verdad no se sabe qué es.
    var message = (err || "").trim()
    if (message === "") message = (out || "").trim()
    if (message.indexOf("Error") === 0) {
      vpn.lastError = message
    } else if (message === "" && code !== 0) {
      vpn.lastError = Lang.tr("vpn.err.action")
    } else {
      vpn.lastError = ""
    }
    // Una acción encadenada (bajar el túnel viejo antes de levantar otro perfil)
    // se dispara AQUÍ y no con un `&&` dentro de un `sh -c`: Quickshell solo mata
    // al hijo directo, así que un envoltorio dejaría el segundo proceso
    // conectando huérfano si el panel se cierra entre medias.
    if (vpn._pendingChain !== "") {
      var next = vpn._pendingChain
      vpn._pendingChain = ""
      if (next === "up") vpn.runNm(["con", "up", vpn._pendingProfile], true)
      return
    }
    vpn.busyProfile = false
    // La conexión la refleja Network desde nmcli; sin esta lectura el tile
    // seguiría en el estado viejo hasta el próximo evento del monitor. Los
    // perfiles también se releen: un `nmcli con up` puede haberlos cambiado de
    // "en uso" a "guardado" o al revés.
    vpn.refresh()
    Network.refreshVpnProfiles()
  }

  // Un refresco pedido mientras la lectura corría no se pierde: se APUNTA y se
  // sirve en cuanto termina. Sin esto, abrir la hoja justo después de una acción
  // se tragaba la lectura y los datos del servidor llegaban tarde.
  property bool _refreshPending: false

  function refresh(): void {
    if (readProc.running) {
      vpn._refreshPending = true
      return
    }
    readProc.running = true
  }

  // El clic del tile y el interruptor de la hoja caen en lo mismo.
  //
  // OJO con `args: var` y NO con `args: list`: `list` como tipo de parámetro deja
  // la función "insufficiently annotated" a ojos de Qt 6.11, y entonces CADA
  // llamada escupe un ERROR ("connect should be coerced to void…") aunque no haya
  // nada que coercionar —ni el `void` explícito lo calla—. Con `var` el aviso
  // desaparece y estas cuatro funciones pueden llevar su `-> void` como las demás
  // del proyecto.
  function toggle(): void {
    // El botón grande y el interruptor de la hoja NO pasan por `connect`/
    // `disconnect` del cliente, sino por aquí: si el túnel actual es un perfil
    // guardado, "desconectar" significa cortar ESE perfil, no lanzar un
    // `protonvpn disconnect` que no lo tocaría y además levantaría el suyo.
    if (vpn.busy) return
    if (!vpn.connected) {
      vpn.connect()
      return
    }
    if (vpn.viaProfile) vpn.profileAction(Network.activeVpnProfile, false)
    else vpn.disconnect()
  }

  function connect(): void {
    vpn.runCli(["connect"], true)
  }

  function disconnect(): void {
    vpn.runCli(["disconnect"], false)
  }

  function runCli(args: var, connecting: bool): void {
    if (!vpn.cliAvailable || actionProc.running) return
    vpn.busy = true
    vpn.busyConnect = connecting
    vpn.lastError = ""
    actionProc.command = ["protonvpn"].concat(args)
    actionProc.running = true
  }

  // ── Perfiles de NetworkManager ─────────────────────────────────────────────
  //
  // Esto es lo que hace que "elegir servidor" sea posible con un plan gratis. El
  // cliente de Proton conecta siempre al mismo —su "más rápido" es
  // determinista: comprobado, tres `connect` seguidos al mismo servidor— y su
  // plan no deja pasar ni `--country` ni el ID del servidor. Los perfiles
  // importados a mano con `nmcli con import` SÍ se eligen uno a uno, y además
  // PERSISTEN, que es justo lo que los del cliente no hacen (los crea al
  // conectar y los borra al cortar).
  //
  // `nmcli` y no NetworkManager por D-Bus porque es lo que ya usa el resto de la
  // shell, y porque un `con up` de VPN puede necesitar contraseña (polkit), que
  // debe resolver el agente y no el panel.
  property string _pendingChain: ""      // "" | "up"   (segunda mitad de la cadena)
  property string _pendingProfile: ""

  function profileAction(name: string, up: bool): void {
    if (vpn.busy || actionProc.running) return
    vpn.lastError = ""
    vpn.busyProfile = true

    if (!up) {
      vpn.runNm(["con", "down", name], false)
      return
    }
    // NetworkManager no encadena dos túneles VPN: si hay otro levantado, el
    // `con up` de este fallaría con "already active" y el panel se quedaría
    // enseñando el servidor viejo con un error que no explica la causa. Así que
    // se cierra primero y se abre después, en dos pasos encadenados.
    if (vpn.connected && Network.activeVpnProfile !== name) {
      vpn._pendingChain = "up"
      vpn._pendingProfile = name
      if (Network.activeVpnProfile !== "")
        vpn.runNm(["con", "down", Network.activeVpnProfile], true)
      else
        // Hay túnel y no es de un perfil guardado: lo levantó el cliente de
        // Proton, así que se corta con SU cliente, que es quien lolevantó.
        vpn.runCli(["disconnect"], true)
      return
    }
    vpn.runNm(["con", "up", name], true)
  }

  // Lanza un `nmcli` por el MISMO proceso de acciones que el cliente. Uno solo y
  // un solo `busy` para las dos fuentes de túnel: con dos procesos se podría
  // solapar un `protonvpn connect` con un `nmcli con up` y quedar dos interfaces
  // WireGuard arriba sin que nadie lo hubiera pedido.
  function runNm(args: var, connecting: bool): void {
    vpn.busy = true
    vpn.busyConnect = connecting
    actionProc.command = ["nmcli", "--terse"].concat(args)
    actionProc.running = true
  }

  Component.onCompleted: refresh()
}
