import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Wayland

import qs.components.island
import qs.components
import qs.services

// =============================================================================
// Punto de entrada de la shell: Dynamic Island para niri.
//   - Pill con la hora que se transforma en OSD (volumen/brillo), banner de
//     notificación o menú de energía (Mod+Shift+Q).
//   - Teclas multimedia, de brillo y el menú de energía llaman aquí por IPC.
// =============================================================================
ShellRoot {
  id: root

  // Instancia BtState desde el arranque: un Singleton QML solo existe si algo
  // lo referencia, y sus Connections (adaptador/settings) necesitan estar
  // vivas para reaplicar el estado BT guardado cuando el adaptador aparece.
  readonly property var _btSeed: BtState

  // El cuidador del Poly (servicio, antes scripts/bt-poly-watcher.sh) es un
  // Singleton más y necesita lo mismo: que exista para que sus dos relojes
  // arranquen. Su work() de arranque no depende de que se abra ningún panel.
  readonly property var _btWatchSeed: BtWatch

  // Agente de polkit: se instancia desde el arranque para que registre el
  // listener ANTES de que ninguna app pida privilegios (si esperase a que
  // alguien lo referencie, la primera petición se perdería).
  readonly property var _polkitSeed: Polkit

  // Bloqueo de mayúsculas: sondeo del LED del teclado (Caps Lock OSD).
  readonly property var _capsSeed: CapsLock

  // ── Island: una por pantalla ──────────────────────────────────────────────
  IslandWindow {}

  // ── Capturador de clics del menú de energía (una por pantalla) ────────────
  // Cierra el menú con un clic fuera de la shell mientras está abierto.
  PowerCatcher {}

  // ── Capturador de clics del panel de ajustes (una por pantalla) ───────────
  // Cierra el panel (burbuja expandida) con un clic fuera mientras está abierto.
  PanelCatcher {}

  // ── Diálogo de contraseña de polkit (capa Overlay, una por pantalla) ──────
  // Aparece cuando una app pide privilegios y la shell es el agente activo.
  PolkitDialog {}

  // ── Pantalla de bloqueo (ext-session-lock-v1) ──────────────────────────────
  // Un `WlSessionLock` por shell: el componedor crea una `LockSurface` por
  // pantalla mientras `locked` esté puesto. La autenticación (PAM), el estado y
  // las animaciones de entrada/salida viven en el servicio `Lock`.
  WlSessionLock {
    id: sessionLock

    locked: Lock.locked

    // Sincroniza de vuelta la fuente de verdad: si el componedor fuerza el fin
    // del bloqueo (o el protocolo no está), `Lock` se entera y sanea su estado.
    onLockStateChanged: {
      if (sessionLock.locked !== Lock.locked)
        Lock.locked = sessionLock.locked
    }
    onSecureStateChanged: Lock.secure = sessionLock.secure

    LockSurface {}
  }

  // Red de seguridad: si tras pedir el bloqueo el componedor no lo confirma,
  // no se queda la shell "bloqueada" sin estarlo.
  Timer {
    interval: 2500
    running: Lock.locked && !Lock.secure
    onTriggered: {
      if (Lock.locked && !Lock.secure) {
        console.warn("Lock: el componedor no confirmó el bloqueo; se cancela")
        Lock.finishUnlock()
      }
    }
  }

  // ── IPC: acciones de audio/brillo (teclas multimedia) ─────────────────────
  //   qs -c shell ipc call shell volume up | down | mute
  //   qs -c shell ipc call shell brightness up | down
  IpcHandler {
    target: "shell"

    function volume(action: string): string {
      if (action === "up") Audio.setVolumeRel(0.05)
      else if (action === "down") Audio.setVolumeRel(-0.05)
      else if (action === "mute") Audio.toggleMute()
      return "ok"
    }

    // Mic mute: qs -c shell ipc call shell mic mute | on | off | state
    function mic(action: string): string {
      if (action === "mute" || action === "" || action === "toggle") Audio.setSourceMuted(!Audio.sourceMuted)
      else if (action === "on") Audio.setSourceMuted(true)
      else if (action === "off") Audio.setSourceMuted(false)
      else if (action === "state") return Audio.sourceMuted ? "muted" : "unmuted"
      return "ok"
    }

    // Do Not Disturb: qs -c shell ipc call shell dnd toggle | on | off | state
    function dnd(action: string): string {
      if (action === "toggle" || action === "") Notifications.toggleMuted()
      else if (action === "on") Settings.set("notifMuted", true)
      else if (action === "off") Settings.set("notifMuted", false)
      else if (action === "state") return Notifications.muted ? "on" : "off"
      return "ok"
    }

    // Modo presentacion: qs -c shell ipc call shell presentation toggle|on|off|state
    function presentation(action: string): string {
      if (action === "toggle" || action === "") Settings.presentationMode = !Settings.presentationMode
      else if (action === "on") Settings.presentationMode = true
      else if (action === "off") Settings.presentationMode = false
      else if (action === "state") return Settings.presentationMode ? "on" : "off"
      return "ok"
    }

    function brightness(action: string): string {
      if (action === "up") Brightness.setRelative(10)
      else if (action === "down") Brightness.setRelative(-10)
      return "ok"
    }

    // Menú de energía: qs -c shell ipc call shell power toggle | open | close
    function power(action: string): string {
      if (action === "toggle" || action === "") Power.toggle()
      else if (action === "open") Power.open()
      else if (action === "close") Power.close()
      return "ok"
    }

    // Temas de la shell:
    //   qs -c shell ipc call shell theme list
    //   qs -c shell ipc call shell theme glass
    // El catálogo y la aplicación viven en services/Themes.qml; aquí solo se
    // expone para que la terminal (función `tema`) y cualquier script puedan
    // cambiarlo sin tocar la shell.
    function theme(action: string): string {
      return Themes.apply(action)
    }

    // Catálogo de temas en JSON, para que el panel de ajustes lo pinte sin
    // duplicar la lista: añadir un tema en services/Themes.qml lo hace aparecer
    // allí. `theme` sigue siendo el verbo de aplicación; este solo lee.
    //   qs -c shell ipc call shell themes
    function themes(): string {
      return JSON.stringify(Themes.catalog.map(function(t) {
        return { id: t.id, label: t.label, hint: t.hint, glass: t.glass }
      }))
    }

    // Pantalla de bloqueo de la shell:
    //   qs -c shell ipc call shell lock lock | unlock | toggle | state
    // "unlock" es el desbloqueo animado; "state" no toca nada.
    function lock(action: string): string {
      if (action === "lock" || action === "") Lock.lock()
      else if (action === "unlock") Lock.unlock()
      else if (action === "toggle") Lock.toggle()
      else if (action === "state")
        return (Lock.locked ? "locked" : "unlocked")
          + (Lock.secure ? " secure" : "")
          + (Lock.busy ? " busy" : "")
          + (Lock.closing ? " closing" : "")
          + (Lock.error !== "" ? " err=" + Lock.error : "")
      return "ok"
    }

    // Selector de fondos: qs -c shell ipc call shell wallpaper toggle | open | close
    function wallpaper(action: string): string {
      if (action === "toggle" || action === "") Wallpapers.toggle()
      else if (action === "open") Wallpapers.open()
      else if (action === "close") Wallpapers.close()
      return "ok"
    }

    // Lanzador de aplicaciones: qs -c shell ipc call shell launcher toggle | open | close | refresh
    function launcher(action: string): string {
      if (action === "toggle" || action === "") Launcher.toggle()
      else if (action === "open") Launcher.open()
      else if (action === "close") Launcher.close()
      else if (action === "refresh") Launcher.refresh()
      return "ok"
    }

    // Historial del portapapeles: qs -c shell ipc call shell clipboard toggle | open | close | refresh
    function clipboard(action: string): string {
      if (action === "toggle" || action === "") Clipboard.toggle()
      else if (action === "open") Clipboard.open()
      else if (action === "close") Clipboard.close()
      else if (action === "refresh") Clipboard.refresh()
      return "ok"
    }

    // Selector de emojis: qs -c shell ipc call shell emoji toggle | open | close
    function emoji(action: string): string {
      if (action === "toggle" || action === "") Emoji.toggle()
      else if (action === "open") Emoji.open()
      else if (action === "close") Emoji.close()
      return "ok"
    }

    // Calculadora: qs -c shell ipc call shell calculator toggle | open | close
    function calculator(action: string): string {
      if (action === "toggle" || action === "") Calculator.toggle()
      else if (action === "open") Calculator.open()
      else if (action === "close") Calculator.close()
      return "ok"
    }

    // Modo noche (filtro anti luz azul): qs -c shell ipc call shell night toggle | cycle
    function night(action: string): string {
      if (action === "cycle") NightLight.cyclePreset()
      else NightLight.toggle()
      return "ok"
    }

    // Perfil de energía (ahorro/normal/turbo):
    //   qs -c shell ipc call shell powerprofile cycle | next | prev
    //   qs -c shell ipc call shell powerprofileSet <power-saver|balanced|performance>
    function powerprofile(action: string): string {
      if (action === "prev") PowerProfile.cycle(-1)
      else PowerProfile.cycle(1)
      return "ok"
    }

    // Diagnóstico Bluetooth (estado en vivo del singleton):
    //   qs -c shell ipc call shell btstatus
    function btstatus(action: string): string {
      var ad = Bluetooth.defaultAdapter
      var n = "?"
      var names = ""
      try {
        var vals = Bluetooth.devices.values
        n = String(vals.length)
        for (var i = 0; i < vals.length; i++)
          names += (i > 0 ? ", " : "") + (vals[i].name || vals[i].address || "?")
      } catch (e) { n = "err" }
      var st = "panel=" + Panel.view + "/" + (Panel.expanded ? "open" : "closed")
      if (ad === null) return st + " adapter=null enabled=n/a devices=" + n + " [" + names + "]"
      var adAddr = (ad.address && ad.address !== "") ? ad.address : "<default>"
      return st + " adapter=" + adAddr + " enabled=" + (ad.enabled ? "true" : "false") +
        " discovering=" + (ad.discovering ? "true" : "false") +
        " devices=" + n + " [" + names + "]"
    }

    // Encendido del Bluetooth con estado PERSISTIDO (Settings.btPower):
    //   qs -c shell ipc call shell btpower on | off | toggle
    // Aplica al momento y guarda el estado: al reiniciar se respeta (no
    // arranca solo). El toggle del panel pasa por la misma ruta (BtState).
    function btpower(action: string): string {
      var ad = Bluetooth.defaultAdapter
      var v = action === "on"
      if (action === "toggle") v = !(ad !== null && ad.enabled)
      BtState.setEnabled(v)
      return "ok"
    }

    function powerprofileSet(id: string): string {
      PowerProfile.setProfile(id)
      return "ok"
    }

    // Captura de pantalla con menú (Mod+Shift+S, estilo Win+Shift+S):
    //   qs -c shell ipc call shell screenshot menu | toggle | open | close
    // La captura la hacen los scripts del repo (scripts/screenshot-*.sh: grim o
    // el pick de niri): guardan en la carpeta de capturas de `Settings`
    // (`screenshotDir`, vacía = la de capturas del sistema) y la copian al
    // portapapeles solo si `Settings.screenshotClip` lo pide, confirmando
    // siempre con el banner del island; el menú solo elige la forma
    // (rect/window/screen).
    function screenshot(action: string): string {
      if (action === "toggle" || action === "") Screenshot.toggle()
      else if (action === "open" || action === "menu") Screenshot.open()
      else if (action === "close") Screenshot.close()
      else if (action === "capture") Screenshot.capture("rect")
      return "ok"
    }

    // Captura directa sin pasar por el menú: elige la forma de una vez.
    function screenshotCapture(mode: string): string {
      Screenshot.capture(mode)
      return "ok"
    }

    // Panel de ajustes rápidos (burbuja expandida): toggle | open | close.
    // No se cierra solo: clic fuera, Escape o ✕ (ver services/Panel.qml).
    function panel(action: string): string {
      if (action === "toggle" || action === "") Panel.toggle()
      else if (action === "open") Panel.open("toggles")
      else if (action === "close") Panel.close()
      return "ok"
    }

    // Abrir el panel en una vista concreta: qs -c shell ipc call shell panelview bluetooth
    function panelview(view: string): string {
      Panel.open(view && view !== "" ? view : "toggles")
      return "ok"
    }

    function keybinds(action: string): string {
      if (action === "toggle" || action === "") Keybinds.toggle()
      else if (action === "open") Keybinds.open()
      else if (action === "close") Keybinds.close()
      return "ok"
    }

    function system(action: string): string {
      if (action === "toggle" || action === "") SystemUsage.toggle()
      else if (action === "open") SystemUsage.open()
      else if (action === "close") SystemUsage.close()
      return "ok"
    }




    // Burbuja de medios (música/vídeo MPRIS): toggle | open | close, más
    // controles del reproductor: playPause | next | previous | stop.
    function media(action: string): string {
      if (action === "playPause") Media.playPause()
      else if (action === "next") Media.next()
      else if (action === "previous") Media.previous()
      else if (action === "stop") Media.stop()
      else if (action === "toggle" || action === "") Media.toggle()
      else if (action === "open") Media.open()
      else if (action === "close") Media.close()
      return "ok"
    }

    // Temporizador / cronómetro (Mod+Shift+T alterna entre su panel de config y
    // el de control, los dos en el pill; al arrancar, la cuenta es una cara del
    // pill):
    //   toggle   — config abierta/closed; cerrada y con algo en marcha, la reabre
    //   open     — abre el panel de config
    //   close    — cierra config y opciones (no detiene la marcha)
    //   start    — arranca (cuenta atrás desde la duración, o cronómetro desde 0)
    //   pause    — pausa; resume | start también valen para reanudar
    //   resume   — reanuda
    //   reset    — vuelve al inicio sin salir de la marcha
    //   cancel   — cancela y borra la cuenta (la cara del pill vuelve a la hora)
    //   dismiss  — descarta el aviso de fin (deja la cuenta en su valor inicial)
    //   quick    — Mod+Ctrl+T: alterna marcha/pausa al instante con la última
    //              configuración, sin abrir nada
    //   mode     — countdown | stopwatch
    //   options  — abre el panel de CONTROL (en el pill; lo normal es Mod+Shift+T)
    //   sound    — suena el aviso de fin sin esperar a que acabe una cuenta
    //              (para oírlo y decidir si el timbre te convence)
    //   parse    — devuelve las formas que entiende el editor del número
    //   <tiempo> — cualquier tiempo, como se escribiría: segundos sueltos
    //              (`600`) o con unidad (`3h`, `90m`, `45s`) o con dos puntos
    //              (`1:30`). Va al valor del modo en curso: la duración en
    //              cuenta atrás, el objetivo en cronómetro.
    //   state    — devuelve el estado como texto (diagnóstico)
    function timer(action: string): string {
      if (action === "" || action === "toggle") Chrono.toggle()
      else if (action === "open") Chrono.openConfig()
      else if (action === "options") Chrono.openOptions()
      else if (action === "close") Chrono.closeAll()
      else if (action === "start") Chrono.start()
      else if (action === "pause") Chrono.pause()
      else if (action === "resume") Chrono.start()
      else if (action === "reset") Chrono.reset()
      else if (action === "cancel") Chrono.cancel()
      else if (action === "dismiss") Chrono.dismiss()
      else if (action === "quick") Chrono.quickToggle()
      else if (action === "mode") Chrono.cycleMode()
      else if (action === "pomodoro") Chrono.togglePomodoro()
      else if (action === "state") return Chrono.state()
      else if (action === "sound") Chrono.playDone()
      else if (action === "parse") return Chrono.parseHint
      else {
        // Un entero suelto son SEGUNDOS, que es lo que este verbo siempre quiso
        // decir (`timer 600` = 10 min) y lo que puede tener detrás un atajo o un
        // script. Todo lo demás pasa por el parser del editor, con unidades y
        // dos puntos. La diferencia con el EDITOR es a propósito: allí un número
        // sin letra son MINUTOS, porque quien teclea "90" pensando en el café de
        // una hora y media es mucho más probable que quien piensa en 90
        // segundos; aquí manda el significado antiguo, que es el que no rompe a
        // quien ya usaba esto. En los dos casos se contesta en qué quedó, para
        // que la comprobación por IPC no haya que adivinarlo.
        if (/^\d+$/.test(action)) Chrono.setValue(parseInt(action))
        else if (!Chrono.applyTyped(action)) return "no se entiende: " + action
        return "ok " + Chrono.presetLabel(Chrono.editSec)
      }
      return "ok"
    }

    // Cara del pill (services/Faces.qml):
    //   ciclo   — un paso por la línea hacia delante: grabación → temporizador →
    //             hora → grabación, y saltando las que no existen. Es lo que
    //             hace la rueda del ratón o del touchpad sobre el pill; por
    //             aquí, para probarlo sin rueda y para dejar la cuenta del
    //             temporizador a la vista desde un atajo. Sin argumento ("")
    //             también avanza, como los demás verbos.
    //   atras   — el mismo paso hacia atrás (lo que hace la rueda hacia arriba).
    //   hora | rec | timer — apunta esa cara, y es el mismo camino que el resto
    //                        (la rueda y el encendido de las dos unidades): la
    //                        elección se queda. El clic del pill ya no está en
    //                        esta lista, porque el suyo NO es apuntarse la hora
    //                        sino mirarla mientras el panel esté abierto (ver
    //                        `Faces.openHour`). Es un volcado para probar; en el
    //                        uso normal manda la rueda.
    //   auto    — vuelve al modo automático: el pill enseña lo que esté
    //              pasando (la grabación, la cuenta o la hora). Es el estado de
    //              partida y lo que se repara solo cuando la cara elegida deja
    //              de existir.
    //   state   — devuelve qué cara se está viendo, cuál se eligió, si hay
    //             relevo y qué caras existen (diagnóstico). El `!` detrás del
    //             relevo quiere decir que es SIN RELOJ, el de la hora del panel:
    //             no se acaba solo, lo acaba `Today.close()`. Con nada en marcha
    //             la rueda no se mueve y eso es lo correcto, no un fallo.
    //
    // El verbo es de nivel superior y no `rec face` porque la cara dejó de ser
    // del grabador cuando el temporizador entró en el pill: con los dos en
    // marcha son tres caras y la elección es de las tres, no de uno (Faces).
    function face(action: string): string {
      if (action === "" || action === "ciclo" || action === "cycle") Faces.move(1)
      else if (action === "atras" || action === "back") Faces.move(-1)
      else if (action === "hora") Faces.hour()
      else if (action === "rec") Faces.pick(1)
      else if (action === "timer") Faces.pick(2)
      else if (action === "auto") Faces.clear()
      else if (action === "state") return Faces.state()
      else return "no se entiende: " + action
      return Faces.state()
    }

    // Grabador de pantalla (Mod+Shift+R, Mod+Ctrl+R):
    //   toggle   — panel de configuración si no hay nada, panel de CONTROL si ya
    //              hay grabación. Los dos en el pill, con las mismas medidas.
    //   open     — abre el panel de configuración
    //   options  — abre el panel de control (lo normal es Mod+Shift+R con una
    //              grabación ya en marcha)
    //   close    — cierra los dos paneles (NO detiene la grabación)
    //   start    — empieza a grabar ya, con el modo configurado
    //   select   — abre el overlay para ELEGIR la zona o la ventana, y empieza al
    //              soltar. Es lo que hace el botón del panel en modo región/ventana
    //   stop     — para la grabación y remata el fichero
    //   pause    — pausa; resume también valen para reanudar
    //   quick    — Mod+Ctrl+R: arranca (o para) al instante con la última
    //              configuración, sin abrir nada
    //   mode     — sin argumento, alterna; con él, fija: screen | region | window
    //   fps      — fotogramas (24 | 30 | 60; acepta cualquier entero)
    //   audio    — sin argumento, alterna; con él, fija: 1 | 0
    //   mic      — micrófono: sin argumento, alterna; con él, fija: 1 | 0. Es
    //              aparte del audio del sistema porque son dos capturas: el
    //              micrófono va en un ffmpeg aparte y se pega al final
    //   backend  — backend de captura del audio: pulse | pipewire. No hay
    //              atajo ni botón para esto (ver Settings.recordAudioBackend:
    //              el de serie es el único que se ha medido que funciona aquí)
    //   dir      — ruta de destino; "" vuelve a la de vídeo del sistema
    //   state    — devuelve el estado como texto (diagnóstico)
    // El nombre del verbo es `rec` y no `record` porque se escribe mucho en un
    // atajo (`qs -c shell ipc call shell rec toggle`) y `record` son dos teclas
    // más cada vez.
    //
    // El segundo argumento va en la firma (como en `cal`) porque Quickshell
    // rechaza en un IpcHandler los parámetros sin anotación de tipo y los valores
    // por defecto. En las acciones que no lo usan se pasa "".
    function rec(action: string, arg: string): string {
      if (action === "" || action === "toggle") Record.toggle()
      else if (action === "open") Record.openMenu()
      else if (action === "options") Record.openOptions()
      else if (action === "close") Record.closeAll()
      else if (action === "start") Record.start()
      else if (action === "select") Record.beginSelect()
      else if (action === "stop") Record.stop()
      else if (action === "pause") Record.pause()
      else if (action === "resume") Record.resume()
      else if (action === "dismiss") Record.dismiss()
      else if (action === "quick") Record.quickToggle()
      else if (action === "mode") {
        if (arg === "") Record.cycleMode()
        else Record.setMode(arg)
      }
      else if (action === "fps") {
        var f = parseInt(arg)
        // Un valor que no es un número NO se aplica en silencio: se contesta con
        // lo que había, para que un `rec fps mucho` mal escrito se note en vez de
        // dejar los fotogramas donde estaban sin decir nada.
        if (isNaN(f)) return "fps inválido: " + arg
        Record.setFps(f)
        return "ok " + Record.fps
      }
      else if (action === "audio") {
        if (arg === "") Record.toggleAudio()
        else Settings.set("recordAudio", arg !== "0")
      }
      else if (action === "mic") {
        // `setMic` y no el ajuste suelto: escrito por aquí, apagar el micrófono
        // con la grabación en marcha apagaba el interruptor y la voz seguía
        // grabándose (el ffmpeg del micro no se enteraba).
        if (arg === "") Record.toggleMic()
        else Record.setMic(arg !== "0")
      }
      else if (action === "backend") {
        // Cualquier otra cosa se rechaza con lo que hay, y se contesta: un
        // backend que wf-recorder no conoce no da error, graba sin audio y
        // parece que funciona (audio.cpp: AudioReader::create devuelve nullptr).
        if (arg !== "pulse" && arg !== "pipewire")
          return "backend inválido: " + arg + " (usa pulse o pipewire)"
        Settings.set("recordAudioBackend", arg)
        return "ok " + Record.audioBackend
      }
      else if (action === "dir") {
        Settings.set("recordDir", arg)
        return "ok " + Record.dir
      }
      else if (action === "state") return Record.state()
      return "ok"
    }

    // Vista "hoy" del pill central (calendario + notificaciones):
    //   toggle | open | close
    // Solo se puede abrir con nada abierto; clic fuera, Escape o clic en el
    // reloj la cierran (ver services/Today.qml).
    function today(action: string): string {
      if (action === "toggle" || action === "") Today.toggle()
      else if (action === "open") Today.open()
      else if (action === "close") Today.close()
      return "ok"
    }

    // Calendario (dentro de la vista "hoy"):
    //   qs -c shell ipc call shell cal next "" | prev "" | today "" | new ""
    //   qs -c shell ipc call shell cal agenda ""     (despliega/recoge el gestor)
    //   qs -c shell ipc call shell cal preview ""    (abre/cierra el vistazo del día)
    //   qs -c shell ipc call shell cal select YYYY-MM-DD
    //   qs -c shell ipc call shell cal day ±N        (salta N días)
    //   qs -c shell ipc call shell cal edit <id>     (abre el formulario)
    //   qs -c shell ipc call shell cal close ""      (cierra el formulario)
    // Atajos: abrir la vista "hoy" y, si ya lo está, operar sobre ella.
    // El segundo argumento es obligatorio para el IPC (Quickshell rechaza tanto
    // los valores por defecto como los parámetros sin anotación de tipo), así que
    // en las acciones sin argumento se pasa "".
    function cal(action: string, arg: string): string {
      if (action === "" || action === "toggle") {
        if (Today.active) return "ok"
        Today.open()
        return "ok"
      }
      if (!Today.active) Today.open()
      if (action === "next") Today.nextMonth()
      else if (action === "prev") Today.prevMonth()
      else if (action === "today") Today.goToday()
      else if (action === "new") Today.openNew()
      else if (action === "agenda") Today.toggleDay()
      else if (action === "preview") Today.togglePreview()
      else if (action === "close") Today.closeEditor()
      else if (action === "select") Today.select(arg)
      else if (action === "day") Today.selectOffset(parseInt(arg) || 0)
      else if (action === "edit") Today.openEdit(Events.eventById(Number(arg)))
      return "ok"
    }

    // Agenda local (sin Google, sin red): crear, editar, borrar y listar. Todo
    // se guarda en ~/.config/shell/events.json, a través de services/Events.qml.
    // El payload es UN objeto (los espacios y las tildes van tal cual).
    //   qs -c shell ipc call shell eventCreate '{"title":"Pan","date":"2026-09-26","start":"09:00","end":"10:00"}'
    //   qs -c shell ipc call shell eventUpdate '{"id":1758…,"title":"Pan XL"}'
    //   qs -c shell ipc call shell eventDel <id>
    //   qs -c shell ipc call shell eventUndo
    //   qs -c shell ipc call shell eventRange YYYY-MM
    function eventCreate(payload: string): string {
      var ev = {}
      try { ev = JSON.parse(payload || "{}") } catch (e) { return "json inválido" }
      if (Today.active) Today.select(ev.date || Today.selectedDate)
      Events.createEvent(ev)
      return agendaOk()
    }

    function eventUpdate(payload: string): string {
      var ev = {}
      try { ev = JSON.parse(payload || "{}") } catch (e) { return "json inválido" }
      Events.updateEvent(ev)
      return agendaOk()
    }

    function eventDel(id: string): string {
      // Borra un evento por su id (depuración; la papelera de la agenda hace lo
      // mismo, con "deshacer" debajo).
      Events.removeEvent(Number(id))
      return agendaOk()
    }

    function eventUndo(): string {
      Events.undoRemove()
      return agendaOk()
    }

    function eventRange(month: string): string {
      Events.loadMonth(month || "")
      // Se devuelve el mes que ha quedado apuntado, que es lo único que hace
      // falta para confirmar que el argumento se entendió.
      return "mes=" + Events.month
    }

    // "ok" o el motivo del rechazo. Antes estos verbos devolvían "ok" siempre, y
    // desde el terminal no había forma de distinguir un evento guardado de uno
    // descartado por la validación (título vacío, fecha imposible, ids de 64
    // bits…) o por un disco que no deja escribir.
    function agendaOk(): string {
      return Events.phase === "error" ? Events.lastError : "ok"
    }

    // Depuración: estado de la agenda (fase/mes/nº eventos/días/undo/error).
    function eventState(): string {
      return Events.state()
    }

    // Depuración: estado de la vista "hoy" y del calendario (mes, día elegido,
    // qué está desplegado —gestor o previsualización— y si el formulario está
    // abierto).
    function todayState(): string {
      return "active=" + Today.active + " mes=" + Today.viewMonth
        + " dia=" + Today.selectedDate
        + " gestor=" + (Today.bandOpen ? (Today.editorOpen ? "editor" : "agenda") : "-")
        + " vistazo=" + (Today.dayPreview ? "si" : "-")
        + " editor=" + (Today.editorMode === "" ? "-" : Today.editorMode)
        + " alto=" + Today.openHeight
    }

    // Estado actual (volumen/mute/brillo/OSD) para depuración.
    function status(): string {
      var osd = "none"
      if (Audio.osdActive) osd = "audio"
      else if (Brightness.osdActive) osd = "brightness"
      else if (Notifications.osdActive) osd = "notif"
      else if (Wallpapers.menuActive) osd = "wallpaper"
      else if (Power.menuActive) osd = "power"
      else if (Launcher.menuActive) osd = "launcher"
      else if (Clipboard.menuActive) osd = "clipboard"
      else if (Emoji.menuActive) osd = "emoji"
      else if (Calculator.menuActive) osd = "calc"
      else if (Panel.expanded) osd = "panel"
      else if (Media.expanded) osd = "media"
      else if (Today.active) osd = "today"
      else if (Chrono.configOpen) osd = "timer"
      else if (Chrono.expanded) osd = "timeropts"
      else if (Record.expanded) osd = "recordopts"
      else if (Record.menuOpen) osd = "record"
      else if (Screenshot.menuOpen || Screenshot.selecting) osd = "screenshot"
      return "vol=" + Audio.volumePct + (Audio.muted ? " (muted)" : "")
        + " bri=" + Brightness.level
        + " writable=" + Brightness.writable
        + " osd=" + osd
        + (Notifications.osdActive ? " app=" + Notifications.appName
            + " u=" + Notifications.urgency : "")
        + (Wallpapers.menuActive ? " fondos=" + Wallpapers.wallpapers.length : "")
        + (Launcher.menuActive ? " apps=" + Launcher.apps.length : "")
        + (Clipboard.menuActive ? " clip=" + Clipboard.entries.length : "")
        + (Panel.expanded ? " view=" + Panel.view : "")
        + (Media.expanded ? " media=1" : "")
        + " chrono=" + Chrono.state()
        + " " + Record.state()
        + " ws=" + Workspaces.state()
        + (Screenshot.menuOpen ? " shot=" + Screenshot.mode : "")
        + (Screenshot.selecting ? " selecting=1" : "")
        + (Media.available ? " song=" + Media.title + " (" + Media.status + ")"
            + " pos=" + Math.round(Media.displayPosUs / 1000000)
            + "s/" + Math.round(Media.lengthUs / 1000000)
            + "s prog=" + Media.progress.toFixed(2) : "")
        + " players=" + Media.players.length
        + (NightLight.enabled ? " night=" + Math.round(NightLight.intensity) : "")
        + " profile=" + (PowerProfile.active !== "" ? PowerProfile.active : "?")
        + (Today.active ? " notifs=" + Notifications.history.count : "")
        + (Notifications.muted ? " muted=1" : "")
        + " lock=" + (Lock.locked ? "si" : "no") + (Lock.secure ? " segura" : "")
    }
  }

  // ── IPC: configurar sin interfaz ───────────────────────────────────────────
  //   qs -c shell ipc call settings reload                       (recarga JSON)
  //   qs -c shell ipc call settings setValue islandTopMargin 12
  //   qs -c shell ipc call settings setValue clockFormat "HH:mm:ss"
  //   qs -c shell ipc call settings getValue clockFormat
  IpcHandler {
    target: "settings"

    function reload(): void { Settings.loadFromFile() }

    function setValue(key: string, value: string): void {
      var v
      if (String(Number(value)) === value) v = Number(value)
      else if (value === "true") v = true
      else if (value === "false") v = false
      else v = value
      Settings.set(key, v)
    }

    function getValue(key: string): string {
      var v = Settings[key]
      return v === undefined ? "<no existe>" : String(v)
    }
  }

  // ── IPC: agente polkit (diagnóstico) ───────────────────────────────────────
  //   qs -c shell ipc call polkit status
  //   qs -c shell ipc call polkit cancel
  IpcHandler {
    target: "polkit"

    function status(): string {
      var flow = Polkit.flow
      var s = "registrado=" + (Polkit.registered ? "si" : "no")
        + " activo=" + (Polkit.isActive ? "si" : "no")
        + " salida=" + (Polkit.focusedOutput !== "" ? Polkit.focusedOutput : "?")
      if (flow !== null) {
        s += " usuario=" + (flow.selectedIdentity ? String(flow.selectedIdentity.string) : "?")
          + " campo=" + (flow.isResponseRequired ? "si" : "no")
          + " error=" + (flow.supplementaryIsError ? "si" : "no")
          + " fin=" + (flow.isCompleted ? "si" : "no")
          + " exito=" + (flow.isSuccessful ? "si" : "no")
          + " cancelado=" + (flow.isCancelled ? "si" : "no")
          + " fallo=" + (flow.failed ? "si" : "no")
          // El texto va al final: puede llevar espacios (y comillas).
          + " aviso=" + ((flow.supplementaryMessage !== ""
              ? String(flow.supplementaryMessage) : "-").replace(/\s+/g, " "))
      }
      return s
    }

    function cancel(): string {
      if (Polkit.flow !== null) Polkit.flow.cancelAuthenticationRequest()
      return "ok"
    }
  }

  // ── IPC: los colores del fondo ─────────────────────────────────────────────
  //   qs -c shell ipc call wallpaperColors start   (arranca el cálculo)
  //   qs -c shell ipc call wallpaperColors state   (cómo va, o qué pasó)
  //
  // Son DOS verbos y no uno porque matugen tarda medio segundo en leer la
  // imagen: un solo verbo que arrancara y devolviera el resultado mentiría,
  // porque volvería con lo de la vez anterior. Quien llama (el botón del panel)
  // arranca con `start` y pregunta con `state` hasta que ya no diga «en marcha».
  IpcHandler {
    target: "wallpaperColors"

    function start(): string {
      WallpaperColors.apply(true)
      return "en marcha"
    }

    function state(): string {
      if (WallpaperColors.running) return "en marcha"
      if (WallpaperColors.lastError !== "") return "error " + WallpaperColors.lastError
      // Nunca cadena vacía: quien pregunta no distingue "" de "no ha pasado
      // nada" y se quedaría con el botón a medias sin saber por qué.
      return WallpaperColors.report !== "" ? WallpaperColors.report : "sin cambios"
    }

    // Los dos mandos, para poder probarlos sin abrir el panel. Se devuelven como
    // `clave=valor` separados por punto y coma y NO por espacios: el IPC parte
    // sus argumentos por espacios, así que un rótulo con palabras («Lo que más
    // se ve») se haría pedazos y quien lo leyera desde fuera no sabría
    // recombinarlo. El `|` tampoco vale porque `lightness` no lo lleva, pero
    // compartir separador con el resto de targets tampoco es la idea.
    //
    //   qs -c shell ipc call wallpaperColors mandos
    //   → tipo=tonal-spot;prefer=value;tipos=tonal-spot,vibrant;pref=value,lightness,...
    function mandos(): string {
      return "tipo=" + WallpaperColors.schemeType
        + ";prefer=" + WallpaperColors.schemePrefer
        + ";tipos=" + Object.keys(WallpaperColors.tipos).join(",")
        + ";pref=" + Object.keys(WallpaperColors.prefers).join(",")
        + ";etiquetaTipo=" + JSON.stringify(WallpaperColors.tipos)
        + ";etiquetaPref=" + JSON.stringify(WallpaperColors.prefers)
    }
  }

// ═══════════════════════════════════════════════════════════════════════════
//  IPC: la gestión de redes y de dispositivos bluetooth
// ═══════════════════════════════════════════════════════════════════════════
//
//   qs -c shell ipc call devices wifiList
//   qs -c shell ipc call devices wifi connect "DIGIFIBRA-PLUS-28F3"
//   qs -c shell ipc call devices wifi disconnect
//   qs -c shell ipc call devices wifi scan
//   qs -c shell ipc call devices btList
//   qs -c shell ipc call devices bt connect AA:BB:CC:DD:EE:FF
//   qs -c shell ipc call devices bt forget  AA:BB:CC:DD:EE:FF
//
// Existe para el panel de ajustes, que antes solo podía encender y apagar el
// adaptador: los datos y las acciones viven aquí, que es donde ya viven para la
// hoja de la píldora.
//
// ── POR QUÉ EL FORMATO ES ESTE ────────────────────────────────────────────
//
// El IPC solo sabe devolver una cadena, y el panel necesita una lista. El
// separador de redes (`;;`) y el de campos (`|`) son los de siempre; lo
// importante es que los nombres que vienen de fuera —un SSID, el nombre de un
// auricular— se limpian ANTES de meterlos: un `|` o un `;;` dentro de un
// nombre partía la entrada en dos y el panel pintaba una red que no existe.
// Cambiar el separador no arregla eso, solo lo esconde.
IpcHandler {
  target: "devices"

  // Un texto de la lista, sin los separadores.
  //
  // El argumento va como `string` y no como `var` a propósito: las funciones de
  // un IpcHandler no admiten `var` en los parámetros —Quickshell lo avisa y se
  // come la función entera—, así que quien llama convierte antes.
  function _limpio(s: string): string {
    return String(s).replace(/[\|;]/g, " ").trim()
  }

  function wifiList(): string {
    if (!Network.radioOn) return "radio=0"
    // `Network.networks` es un ListModel, no un array: se recorre con `count` y
    // `get()`, y no con `length` ni con índice. Con `length` sale un `undefined`
    // que hace que el bucle no entre nunca y la lista vuelva vacía siempre.
    var modelo = Network.networks
    var out = []
    for (var i = 0; modelo && i < modelo.count; i++) {
      var n = modelo.get(i)
      if (!n || !n.ssid) continue
      out.push(_limpio(String(n.ssid || "")) + "|" + n.signal + "|" + (n.secured ? 1 : 0)
        + "|" + (n.inUse ? 1 : 0))
    }
    return "radio=1 n=" + out.length + " ;; " + out.join(" ;; ")
  }

  // OJO con los dos argumentos: el IPC no los hace opcionales, así que para lo
  // que no necesita red se pasa "" detrás (`devices wifi scan ""`).
  function wifi(action: string, ssid: string): string {
    if (action === "scan") {
      Network.rescan()
      return "ok escaneando"
    }
    if (action === "disconnect") {
      Network.disconnect()
      return "ok"
    }
    if (action === "connect") {
      if (ssid === "") return "error falta el nombre de la red"
      Network.connectTo(ssid)
      return "ok conectando a " + ssid
    }
    return "error no sé qué es " + action
  }

  function btList(): string {
    if (!Bluetooth.defaultAdapter) return "adaptador=0"
    if (!Bluetooth.enabled) return "adaptador=1 encendido=0"
    var lista = Bluetooth.devices ? Bluetooth.devices.values : null
    var out = []
    for (var i = 0; lista && i < lista.length; i++) {
      var d = lista[i]
      if (!d) continue
      // Las banderas en una letra: C conectado, g vinculando, P emparejado.
      // Un dispositivo que no está emparejado no sale, que es lo mismo que hace
      // la hoja: la lista es de lo que se puede usar, no de lo que se ve.
      if (!d.paired) continue
      var f = (d.connected ? "C" : "") + (d.pairing ? "g" : "") + "P"
      out.push(_limpio(String(d.name || d.deviceName || d.address || "")) + "|"
        + String(d.address) + "|" + f)
    }
    return "adaptador=1 encendido=1 n=" + out.length + " ;; " + out.join(" ;; ")
  }

  function bt(action: string, address: string): string {
    var d = BtState.byAddress(address)
    if (action === "scan") {
      if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.startDiscovery()
      return "ok buscando"
    }
    if (!d) return "error no encuentro " + address
    if (action === "primary") {
      BtState.primaryAction(d)
      return "ok"
    }
    if (action === "forget") {
      d.forget()
      return "ok olvidado"
    }
    return "error no sé qué es " + action
  }

  // ══════════════════════════════════════════════════════════════════════════
  // Conexiones para el panel GRANDE: red cableada e IPv4 avanzado
  // ══════════════════════════════════════════════════════════════════════════
  //
  // El estado vive en `NetAdmin` (allí está documentado por qué no se reutiliza
  // el de `Network`: las dos ventanas pueden editar a la vez y no se pisan).
  // El reparto de los siete verbos:
  //
  //   devices conList              pide la lista (la siguiente conState la trae)
  //   devices conState             volcado completo: cabecera + filas + formulario
  //   devices conOpen <nombre>     abre el IPv4 de esa conexión (o "" para cerrar)
  //   devices conApply <m> <dir> <gw> <dns>   aplica al perfil abierto
  //   devices conAct <nombre> <1|0>           sube / baja una conexión
  //   devices conForget <nombre>   borra el perfil guardado (olvidar la red)
  //
  // `conState` es para POLLING y no lanza nada: devuelve el estado del servicio
  // tal cual está y el panel lo repite mientras haya algo en curso (lectura,
  // aplicación). Es el mismo patrón de "pregunta y pregunta" de todo el
  // panel —el IPC solo devuelve cadenas y no puede esperar a que nmcli termine—
  // y evita que dos verbos de lectura se cuelen cuando el proceso anterior aún
  // corre.
  //
  // La cabecera trae además lo que NO es de `NetAdmin`: `cable` (¿hay ethernet?).
  // El resto (`act` subir/bajar, `olvidando` borrar un perfil) sí es de estos
  // servicios y está aquí porque el panel no tiene otra forma de saber si algo
  // sigue en marcha antes de dejar de preguntar.
  function _conCabecera(): string {
    return "cargando=" + (NetAdmin.cargando ? 1 : 0)
      + " act=" + (NetAdmin.actuando ? 1 : 0)
      + " olvidando=" + (NetAdmin.borrando ? 1 : 0)
      + " cable=" + (Network.ethernet ? 1 : 0)
  }

  function _conFilas(): string {
    var out = []
    for (var i = 0; i < NetAdmin.conexiones.length; i++) {
      var c = NetAdmin.conexiones[i]
      out.push(_limpio(String(c.nombre || "")) + "|" + c.tipo
        + "|" + (c.activo ? 1 : 0) + "|" + _limpio(String(c.dispositivo || "")))
    }
    return out.join(" ;; ")
  }

  function conList(): string {
    NetAdmin.refresh()
    var f = _conFilas()
    return _conCabecera() + (f !== "" ? " ;; " + f : "")
  }

  function conState(): string {
    var f = _conFilas()
    // El formulario va el ÚLTIMO campo, con el error delante: un mensaje de
    // nmcli puede traer espacios pero nunca `|` (`_limpio` lo limpia allí).
    var form = "form|" + (NetAdmin.formListo ? 1 : 0)
      + "|" + (NetAdmin.manual ? 1 : 0)
      + "|" + NetAdmin.dir
      + "|" + NetAdmin.puerta
      + "|" + NetAdmin.dns
      + "|" + NetAdmin.vivo
      + "|" + (NetAdmin.aplicando ? 1 : 0)
      + "|" + _limpio(NetAdmin.formError)
      + "|" + _limpio(NetAdmin.perfil)
    return _conCabecera() + (f !== "" ? " ;; " + f : "") + " ;; " + form
  }

  function conOpen(name: string): string {
    NetAdmin.abrir(name)
    return "ok"
  }

  function conApply(manual: string, dir: string, gw: string, dns: string): string {
    if (NetAdmin.perfil === "") return "error no hay conexión abierta"
    NetAdmin.aplicar(manual === "1", dir, gw, dns)
    return "ok"
  }

  function conAct(name: string, up: string): string {
    if (name === "") return "error falta el nombre de la conexión"
    NetAdmin.act(name, up === "1")
    return "ok"
  }

  function conForget(name: string): string {
    if (name === "") return "error falta el nombre de la conexión"
    NetAdmin.forget(name)
    return "ok"
  }
  }
}
