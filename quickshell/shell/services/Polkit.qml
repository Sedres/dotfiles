pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import QtQuick

// Agente de polkit de la shell.
//
// POR QUÉ EXISTE
//   Antes el diálogo de contraseña lo ponía `polkit-gnome`: una ventana GTK
//   ajena a la estética de la shell y, además, el único agente de la sesión.
//   Aquí se registra el agente de Quickshell (`PolkitAgent`) y la contraseña se
//   pide en `components/PolkitDialog.qml`, con el mismo lenguaje visual que el
//   resto (island, panel, bloqueo).
//
// REGLA DE ORO: UN SOLO AGENTE POR SESIÓN
//   polkit solo admite UN listener por sujeto (sesión). Si `polkit-gnome` sigue
//   vivo, el registro de la shell falla con «An authentication agent already
//   exists for the given subject» y no habría diálogo propio. Por eso:
//     1. al arrancar se retira el agente de GNOME;
//     2. si el registro falla (carrera con el respaldo, por ejemplo), se
//        reintenta: se vuelve a retirar GNOME y se recrea el agente.
//   El respaldo de GNOME vive en `scripts/polkit-fallback.sh`, que lo levanta
//   únicamente cuando la shell NO está corriendo. Así, si la shell se cae (o
//   aún no ha arrancado), sigue habiendo diálogo de contraseña.
//
// El diálogo NO vive aquí: este singleton solo expone el estado (`isActive`,
// `flow`) y `components/PolkitDialog.qml` lo pinta en una capa Overlay.
Singleton {
  id: root

  // `PolkitAgent` no es un singleton y necesita poder recrearse para reintentar
  // el registro; por eso se crea con `createObject` y no se declara fijo.
  property var _agent: null

  readonly property bool registered: root._agent !== null && root._agent.isRegistered
  readonly property bool isActive: root._agent !== null && root._agent.isActive
  readonly property var flow: root._agent !== null ? root._agent.flow : null

  // Salida de niri que tiene el foco (para no pintar el diálogo en todos los
  // monitores). Vacío = no se pudo preguntar; el diálogo se enseña en todas.
  property string focusedOutput: ""
  property string _focusBuf: ""

  Component {
    id: agentComponent

    PolkitAgent {
      path: "/org/quickshell/PolkitAgent"
      // Cada petición nueva (incluidas las que estaban en cola) reapunta al
      // monitor que tiene el foco en ese momento.
      onAuthenticationRequestStarted: root._refreshFocus()
    }
  }

  // ── Registro / reintentos ──────────────────────────────────────────────────
  Process {
    id: killGnome
    // `[p]olkit...` evita que pkill se encuentre a sí mismo en /proc: su propia
    // línea de comandos contiene el patrón con corchetes, que no coincide.
    command: ["pkill", "-f", "[p]olkit-gnome-authentication-agent-1"]
    // Se crea el agente SIEMPRE al terminar, haya o no un GNOME al que matar
    // (pkill devuelve 1 cuando no encuentra nada, y eso no es un error aquí).
    onExited: root._createAgent()
  }

  Timer {
    id: retryTimer
    interval: 3000
    repeat: true
    // Solo late mientras no haya registro; en cuanto lo hay, se para. Si el
    // registro se perdiera (o el agente no llegó a crearse), vuelve a latir.
    running: !root.registered
    onTriggered: {
      // `_agent === null` también cuenta: si la creación falló (por ejemplo,
      // por un error de QML en una recarga), hay que volver a intentarlo; si
      // no, la shell se quedaría sin agente para siempre.
      if (root._agent === null || !root._agent.isRegistered)
        root._recreate()
    }
  }

  function _recreate(): void {
    if (root._agent !== null) {
      root._agent.destroy()
      root._agent = null
    }
    // Al terminar pkill se crea uno nuevo: así el anterior ya está destruido y
    // su `PolkitAgentImpl` ha liberado el nombre en D-Bus antes de registrar.
    killGnome.running = false
    killGnome.running = true
  }

  function _createAgent(): void {
    if (root._agent !== null)
      return
    root._agent = agentComponent.createObject(root)
  }

  // ── Monitor con el foco ────────────────────────────────────────────────────
  Process {
    id: focusProc
    command: ["niri", "msg", "-j", "focused-output"]
    stdout: SplitParser {
      onRead: (d) => { root._focusBuf += d }
    }
    onExited: (code, status) => {
      var name = ""
      try {
        var j = JSON.parse(root._focusBuf)
        if (j && j.name) name = String(j.name)
      } catch (e) { name = "" }
      root._focusBuf = ""
      // Se asigna SIEMPRE: si niri no contesta o falla, "" hace que el
      // diálogo se pinte en todas las pantallas en vez de quedarse esperando
      // en un monitor que ya no existe.
      root.focusedOutput = name
    }
  }

  function _refreshFocus(): void {
    if (focusProc.running)
      return
    root._focusBuf = ""
    focusProc.running = true
  }

  Component.onCompleted: {
    // Primero se retira el agente de GNOME; el `onExited` del proceso crea el
    // nuestro. Si no había ninguno, también se crea (pkill sale con 1).
    killGnome.running = true
    root._refreshFocus()
  }
}
