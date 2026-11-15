pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import "../util/Shell.js" as Shell

// Lanzador de aplicaciones del island (Mod+Space).
//
//  - La lista sale de `Quickshell.DesktopEntries`: Quickshell escanea los
//    .desktop de XDG y VIGILA esos directorios, así que instalar/quitar una app
//    se refleja solo. Aquí no hay `find`, ni parser de .desktop, ni timers, ni
//    listas de apps: solo se normaliza y se deduplica lo que publica el sistema.
//  - Cada app queda como {id, name, icon, exec, command, terminal, search} y el
//    panel solo pinta ese array.
//  - Iconos: nombre de tema -> Quickshell.iconPath(); ruta -> file://; y si el
//    tema no conoce el nombre (p.ej. un icono instalado después de arrancar la
//    shell, que QIcon no refresca en caliente) se busca el fichero en los
//    directorios de iconos XDG. Es genérico: no hay ninguna app ni icono
//    concreto escrito en el código.
//  - Lanzar: `entry.command` ya viene parseado del .desktop (comillas y %F
//    resueltos); se lanza sin pasar por una shell. `Terminal=true` usa
//    Settings.terminalForApps.
//  - "Lo último gana": abrir el launcher descarta todo lo demás (ver
//    services/Surfaces.qml, que tiene la tabla entera).
Singleton {
  id: root

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  // Apps listas para el panel. Ver `_rebuild()`.
  property var apps: []

  // ── Iconos ────────────────────────────────────────────────────────────────
  // Índice nombre -> ruta de fichero, solo para los iconos que el tema no
  // conoce. Se llena con un único `find` por tanda de nombres desconocidos.
  property var iconIndex: ({})
  property var iconPending: ({})
  property var iconTried: ({})
  property bool iconScanning: false

  // Directorios estándar de iconos, calculados desde XDG. No hay ningún
  // directorio "hardcodeado" a una app ni a un tema: si mañana se añade otro
  // directorio (flatpak, XDG_DATA_HOME distinto...) entra por aquí.
  function _iconDirs(): var {
    const home = Quickshell.env("HOME") || ""
    const out = []

    const dataHome = Quickshell.env("XDG_DATA_HOME") || ""
    out.push((dataHome !== "" ? dataHome : home + "/.local/share") + "/icons")

    const dataDirs = Quickshell.env("XDG_DATA_DIRS") || "/usr/local/share:/usr/share"
    const parts = dataDirs.split(":")
    for (var i = 0; i < parts.length; i++) {
      const d = parts[i].trim()
      if (d !== "" && out.indexOf(d + "/icons") < 0) out.push(d + "/icons")
    }

    // Rutas legacy y exportaciones de flatpak que XDG_DATA_DIRS no siempre trae.
    const extra = [
      home + "/.icons",
      "/usr/share/pixmaps",
      "/var/lib/flatpak/exports/share/icons",
      home + "/.local/share/flatpak/exports/share/icons"
    ]
    for (var j = 0; j < extra.length; j++) {
      if (out.indexOf(extra[j]) < 0) out.push(extra[j])
    }
    return out
  }

  // `Image.source` a partir de una ruta local. Los espacios van codificados
  // (`%20`), como en Notifications.appIconPath: una ruta con espacios sin
  // codificar deja el Image roto y la app se queda con la inicial.
  function _fileUrl(path: string): string {
    return "file://" + path.replace(/ /g, "%20")
  }

  // Puntúa una variante de icono para quedarse con la mejor: SVG manda; si no,
  // el PNG de mayor tamaño (el panel pinta a 38 px, así que 128/256 sobran y
  // 16 se nota).
  function _iconScore(path: string): int {
    if (path.indexOf("/scalable/") !== -1) return 1000
    const m = path.match(/\/(\d+)x(\d+)(?:@\d+)?\//)
    return m !== null ? parseInt(m[1], 10) : 0
  }

  function _iconFor(icon: string): string {
    if (icon === undefined || icon === "") return ""
    // Ruta en el propio .desktop: se usa tal cual. Los nombres de tema no
    // llevan barra, así que esto también cubre rutas relativas raras.
    if (icon.indexOf("/") >= 0) return root._fileUrl(icon)
    // Nombre de tema: lo normal y lo más barato.
    if (Quickshell.hasThemeIcon(icon)) return Quickshell.iconPath(icon)
    // El tema no lo ve (típico: icono instalado con la shell ya arrancada).
    const cached = root.iconIndex[icon]
    return cached !== undefined ? root._fileUrl(cached) : ""
  }

  // Pide al `find` las rutas de los nombres que el tema no ha resuelto.
  function _requestIcons(names: var): void {
    var added = false
    for (var i = 0; i < names.length; i++) {
      const n = names[i]
      if (n === "" || root.iconTried[n] || root.iconPending[n]) continue
      root.iconPending[n] = true
      added = true
    }
    if (added && !root.iconScanning) root._startIconScan()
  }

  function _startIconScan(): void {
    const names = Object.keys(root.iconPending)
    if (names.length === 0) return

    // Se vacía antes de lanzar y se marcan como probados: si un icono no
    // existe de verdad, no se reintenta en bucle. Al abrir el launcher o al
    // cambiar la lista de apps se limpian las marcas y se vuelve a probar.
    root.iconPending = ({})
    for (var i = 0; i < names.length; i++) root.iconTried[names[i]] = true

    const preds = []
    const exts = [".png", ".svg", ".xpm"]
    for (var j = 0; j < names.length; j++) {
      for (var k = 0; k < exts.length; k++) {
        preds.push("-name " + Shell.shq(names[j] + exts[k]))
      }
    }

    const dirs = root._iconDirs().map(d => Shell.shq(d)).join(" ")
    iconScan.command = ["sh", "-c",
      "find " + dirs + " -maxdepth 4 -type f \\( "
        + preds.join(" -o ") + " \\) 2>/dev/null"]
    root.iconScanning = true
    iconScan.running = true
  }

  function _mergeIcons(out: string): void {
    for (const line of String(out).split("\n")) {
      if (line === "") continue
      const base = line.slice(line.lastIndexOf("/") + 1).replace(/\.(png|svg|xpm)$/i, "")
      const prev = root.iconIndex[base]
      if (prev === undefined || root._iconScore(line) > root._iconScore(prev)) {
        root.iconIndex[base] = line
      }
    }
  }

  function _afterIconScan(): void {
    root.iconScanning = false
    if (Object.keys(root.iconPending).length > 0) root._startIconScan()
    // Repinta con las rutas nuevas. Los nombres ya probados no se piden otra
    // vez, así que esto no puede entrar en bucle.
    root._rebuild(false)
  }

  Process {
    id: iconScan
    stdout: StdioCollector { id: iconOut }
    onExited: (code, status) => {
      root._mergeIcons(iconOut.text)
      root._afterIconScan()
    }
  }

  // ── Lista de aplicaciones ─────────────────────────────────────────────────
  // `DesktopEntries.applications` ya excluye NoDisplay/Hidden y resuelve las
  // colisiones de id entre directorios (gana el del usuario). Aquí solo se
  // deduplica por id y por nombre y se prepara el texto de búsqueda.
  function _rebuild(retryIcons: bool): void {
    if (retryIcons) {
      root.iconTried = ({})
      root.iconPending = ({})
    }

    const entries = DesktopEntries.applications.values
    const seenIds = new Set()
    const seenNames = new Set()
    const list = []
    const unknown = []

    for (var i = 0; i < entries.length; i++) {
      const entry = entries[i]
      if (entry === null || entry === undefined) continue

      const id = entry.id
      const name = entry.name !== "" ? entry.name : id
      if (seenIds.has(id) || seenNames.has(name)) continue

      // Sin Exec no hay nada que lanzar (algunos .desktop solo traen acciones).
      const command = entry.command
      if (command === undefined || command === null || command.length === 0) continue

      seenIds.add(id)
      seenNames.add(name)

      const icon = root._iconFor(entry.icon)
      if (icon === "" && entry.icon !== "" && entry.icon.indexOf("/") < 0
          && !root.iconTried[entry.icon]) {
        unknown.push(entry.icon)
      }

      const generic = entry.genericName !== undefined ? entry.genericName : ""
      const keywords = entry.keywords !== undefined ? entry.keywords.join(" ") : ""
      list.push({
        id: id,
        name: name,
        icon: icon,
        exec: entry.execString,
        command: command,
        terminal: entry.runInTerminal,
        // Texto ya en minúsculas para que el filtro del panel sea una sola
        // comparación por app en cada tecla.
        search: (name + " " + generic + " " + entry.execString + " " + keywords).toLowerCase()
      })
    }

    list.sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()))
    root.apps = list

    if (unknown.length > 0) root._requestIcons(unknown)
  }

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    Surfaces.open("launcher")
    root.menuActive = true
    root.lastError = ""
    // Al abrir se reintentan los iconos que faltaban: si los instalaste con la
    // shell ya en marcha, aparecen sin reiniciar nada.
    root._rebuild(true)
  }

  function close(): void {
    root.menuActive = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  // Compatibilidad con el IPC (`qs -c shell ipc call shell launcher refresh`).
  // DesktopEntries ya vigila los directorios; esto solo refresca la vista y
  // reintenta los iconos desconocidos.
  function refresh(): void {
    root._rebuild(true)
  }

  // ── Lanzar una aplicación y cerrar el launcher ─────────────────────────────
  function launch(app: var): void {
    if (app === undefined || app === null) return
    root.lastError = ""

    const command = app.command
    if (command === undefined || command === null || command.length === 0) return

    if (app.terminal) {
      const term = Settings.terminalForApps
      if (term === undefined || term === "") {
        root.lastError = Lang.tr("launch.err.noTerm")
        root.menuActive = true
        return
      }
      root.menuActive = false
      const quoted = []
      for (var i = 0; i < command.length; i++) quoted.push(Shell.shq(command[i]))
      Quickshell.execDetached(["sh", "-c", "env -u DISPLAY " + term + " " + quoted.join(" ")])
    } else {
      root.menuActive = false
      // Stremio es Qt5/X11: necesita DISPLAY para conectar con Xwayland.
      // Para el resto se quita DISPLAY para que las apps wayland nativas no
      // caigan al backend X11 (y el cursor no lo pinte Xwayland).
      const needsDisplay = String(command[0] || "").toLowerCase().indexOf("stremio") !== -1
      // Stremio es Qt5/X11: necesita DISPLAY=:1 (Xwayland) para arrancar.
      const cmd = needsDisplay ? ["env", "DISPLAY=:1"] : ["env", "-u", "DISPLAY"]
      for (var j = 0; j < command.length; j++) cmd.push(command[j])
      Quickshell.execDetached(cmd)
    }
  }

  // Ejecuta una orden escrita a mano en el buscador (`!comando`) dentro de la
  // terminal configurada. Va por `sh -c` para que pipes/redirecciones funcionen.
  function runInTerminal(command: string): void {
    const term = Settings.terminalForApps
    if (term === undefined || term === "") {
      root.lastError = Lang.tr("launch.err.noTerm")
      root.menuActive = true
      return
    }
    root.menuActive = false
    Quickshell.execDetached(["sh", "-c",
      "env -u DISPLAY " + term + " sh -c " + Shell.shq(command)])
  }

  // Aviso de la última app que no se pudo lanzar. Vacío = nada que avisar. El
  // launcher lo pinta encima de la lista; se limpia al abrir y al elegir otra
  // app, así que no se queda pegado.
  property string lastError: ""

  // La lista de apps vive en Quickshell.DesktopEntries, que vigila los
  // directorios XDG: cada alta/baja dispara applicationsChanged. No hay timer
  // ni re-escaneo manual.
  Connections {
    target: DesktopEntries
    function onApplicationsChanged(): void { root.refresh() }
  }

  Component.onCompleted: root.refresh()
}
