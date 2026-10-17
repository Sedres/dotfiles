pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import QtQuick

import qs.services

// Pantalla de bloqueo de la shell (ext-session-lock-v1): el estado y la
// autenticación; el aspecto vive en `LockSurface`/`LockMedia`.
//
//  - `locked` es la PETICIÓN de bloqueo; la superficie real la crea `shell.qml`
//    con un `WlSessionLock` atado a este booleano. `secure` lo escribe el
//    componedor cuando confirma que la sesión está bloqueada de verdad.
//  - La contraseña se verifica con PAM (Quickshell.Services.Pam), en un
//    subproceso, sin privilegios y sin salir a un binario externo. La config
//    "login" es la misma que usa swaylock por defecto en Arch.
//  - La contraseña en tránsito (`pending`) vive solo mientras PAM la pide y se
//    limpia en cuanto la conversación termina.
//  - `closing` es el desbloqueo CON animación: la superficie encoge el panel de
//    vuelta y avisa con `finishUnlock()`. `closeGuard` garantiza el fin aunque
//    no haya superficie que responda.
//
// OJO: esto es un bloqueo REAL. Si la shell muere con la sesión bloqueada, el
// componedor deja la pantalla con su color de bloqueo (como si se cayera
// swaylock) y hay que recuperar desde una TTY. Por eso `shell.qml` vigila que
// el componedor confirme el bloqueo y lo cancela si no lo hace.
Singleton {
  id: lock

  // ── Estado ────────────────────────────────────────────────────────────────
  property bool locked: false       // petición de bloqueo
  property bool secure: false       // el componedor da la sesión por bloqueada
  property bool busy: false         // hay una verificación de contraseña en curso
  property bool closing: false      // desbloqueo en curso (la superficie se encoge)
  property string error: ""         // último fallo, para pintarlo bajo el campo
  property int failed: 0            // contador: cada fallo dispara la sacudida

  // Contraseña en tránsito. Nunca se persiste; se limpia al acabar.
  property string pending: ""

  // Usuario de la sesión: el que se autentica. `Quickshell.env` devuelve "null"
  // (texto) cuando la variable no existe, así que se filtra igual que HOME en
  // Events.qml.
  readonly property string user: {
    var u = Quickshell.env("USER")
    if (u === "" || u === "null" || u === undefined) u = Quickshell.env("LOGNAME")
    return (u === "" || u === "null" || u === undefined) ? "" : u
  }

  // ── Acciones ──────────────────────────────────────────────────────────────
  // Captura del escritorio tomada justo antes de bloquear: es el fondo que la
  // LockSurface difumina. "" = no hay captura (se usa el wallpaper). Se borra
  // al desbloquear.
  property string lockBgPath: ""
  property bool _capturing: false

  function lock(): void {
    if (lock.locked || lock._capturing) return
    // Nada del island debe quedar abierto al bloquear.
    Surfaces.closeAll()
    lock.error = ""
    lock.busy = false
    lock.closing = false
    lock.pending = ""
    lock.lockBgPath = ""
    // Captura el escritorio ANTES de que el componedor lo apague: es el fondo
    // del lock (niri no sirve screencopy estando bloqueado, así que se toma la
    // foto en el último momento con el escritorio aún visible). Si falla o se
    // eterniza, se bloquea igual con el wallpaper de respaldo.
    lock._capturing = true
    capProc.running = true
    capGuard.restart()
  }

  Process {
    id: capProc
    command: ["sh", "-c",
      "rm -f /tmp/quickshell-lock-bg.png; "
      + "grim /tmp/quickshell-lock-bg.png 2>/dev/null && echo OK || echo FAIL"]
    stdout: StdioCollector {
      onStreamFinished: lock._onCapture(String(this.text).trim())
    }
  }

  Timer {
    id: capGuard
    interval: 900
    onTriggered: {
      if (lock._capturing) {
        capProc.running = false
        lock._onCapture("FAIL")
      }
    }
  }

  function _onCapture(res: string): void {
    if (!lock._capturing) return
    lock._capturing = false
    capGuard.stop()
    if (res === "OK")
      lock.lockBgPath = "/tmp/quickshell-lock-bg.png"
    lock.locked = true
  }

  // Desbloqueo normal: animado (lo remata la superficie con finishUnlock()).
  function unlock(): void {
    if (!lock.locked || lock.closing) return
    lock.closing = true
    closeGuard.restart()
  }

  // Fin del desbloqueo: aquí se baja `locked` y el componedor retira las
  // superficies. También lo llama `closeGuard` si no hay quien responda.
  function finishUnlock(): void {
    closeGuard.stop()
    lock.closing = false
    lock.locked = false
  }

  function toggle(): void {
    if (lock.locked) lock.unlock()
    else lock.lock()
  }

  // Envía la contraseña a PAM. Solo desde la superficie de bloqueo.
  function submit(password: string): void {
    if (lock.busy || !lock.locked || lock.closing) return
    lock.error = ""
    lock.pending = password
    lock.busy = true
    pam.active = true
  }

  function _fail(message: string): void {
    pam.active = false
    lock.pending = ""
    lock.busy = false
    lock.error = message
    lock.failed = lock.failed + 1
  }

  // Red de seguridad del desbloqueo animado: si la superficie no remata (p. ej.
  // no llegó a crearse), el fin se fuerza igualmente.
  Timer {
    id: closeGuard
    interval: 700
    onTriggered: lock.finishUnlock()
  }

  // Si PAM no arranca ni contesta (config desaparecida, subproceso roto…), no se
  // queda el intento "en curso" para siempre: se aborta y se avisa.
  Timer {
    id: busyGuard
    interval: 6000
    running: lock.busy
    onTriggered: {
      if (lock.busy) {
        pam.abort()
        lock._fail(Lang.tr("lock.err.timeout"))
      }
    }
  }

  // Al desbloquear se sanea todo y se borra la captura del fondo.
  onLockedChanged: {
    if (!lock.locked) {
      if (pam.active) pam.active = false
      lock.pending = ""
      lock.busy = false
      lock.error = ""
      lock.closing = false
      lock.lockBgPath = ""
      lock._capturing = false
      Quickshell.execDetached(["sh", "-c", "rm -f /tmp/quickshell-lock-bg.png"])
    }
  }

  // ── Autenticación (PAM) ───────────────────────────────────────────────────
  PamContext {
    id: pam
    user: lock.user
    config: "login"
    active: false

    // PAM pide la contraseña (la conversación pide una respuesta): se la damos.
    onResponseRequiredChanged: {
      if (pam.responseRequired && lock.busy)
        pam.respond(lock.pending)
    }

    onCompleted: (result) => {
      pam.active = false
      if (result === PamResult.Success) {
        lock.pending = ""
        lock.busy = false
        lock.unlock()          // animado
      } else if (result === PamResult.MaxTries) {
        lock._fail(Lang.tr("lock.err.maxTries"))
      } else if (result === PamResult.Failed) {
        lock._fail(Lang.tr("lock.err.failed"))
      } else {
        lock._fail(Lang.tr("lock.err.verify"))
      }
    }
  }
}
