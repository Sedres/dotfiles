pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import "../util/Shell.js" as Shell

// Lanzador de aplicaciones del island (Mod+Space).
//  - Lista las aplicaciones instaladas leyendo sus .desktop, re-escaneada al
//    arrancar, al abrir, tras instalar/quitar paquetes (hook de pacman -> IPC) y
//    cada 2 minutos mientras el lanzador está abierto:
//    apps = [{name, icon (source lista para Image o ""), exec, terminal, id}].
//    El icono sale del TEMA de iconos del sistema (Quickshell.iconPath), que
//    además sabe de donde el usuario prefiera; si el tema no lo tiene, `icon`
//    queda vacío y el panel muestra la inicial del nombre.
//  - Lanzar: `gtk-launch <id>` por el .desktop; las apps con Terminal=true se
//    abren con Settings.terminalCmd seguido del Exec (sin códigos de campo).
//  - "Lo último gana": abrir el launcher descarta todo lo demás (ver
//    services/Surfaces.qml, que tiene la tabla entera).
Singleton {
  id: root

  property bool menuActive: false
  readonly property bool isOpen: menuActive

  // Aplicaciones instaladas: array de {name, icon, exec, terminal, id}.
  property var apps: []

  // Directorios de .desktop, en orden de PRIORIDAD: el del usuario primero, para
  // que su fichero gane sobre el del sistema con el mismo id, y luego los del
  // sistema en el orden de XDG. Flatpak va el último porque sus exporting suelen
  // repetir la app del sistema con el mismo id.
  //
  // Se leen las variables XDG reales (XDG_DATA_HOME / XDG_DATA_DIRS) con su valor
  // por defecto: el usuario puede tenerlas apuntadas a otro sitio (p.ej. un
  // directorio personal como ~/.config/sistema) y ahí es donde Instalan las apps
  // que uno mismo pone (ArtCraft y su launcher). Con el directorio "hardcodeado" en
  // ~/.local/share el launcher no veía esas apps ni sus iconos.
  function _appDirs(): var {
    const home = Quickshell.env("HOME") || ""
    const xdataHome = Quickshell.env("XDG_DATA_HOME") || ""
    const dataHome = xdataHome !== "" ? xdataHome : (home + "/.local/share")
    const dirs = [
      dataHome + "/applications",
      "/usr/local/share/applications",
      "/usr/share/applications",
      "/var/lib/flatpak/exports/share/applications"
    ]
    const xdataDirs = Quickshell.env("XDG_DATA_DIRS") || ""
    const dataDirs = xdataDirs !== "" ? xdataDirs : "/usr/local/share:/usr/share"
    const extra = dataDirs.split(":")
    for (var i = 0; i < extra.length; i++) {
      const d = extra[i].trim()
      if (d !== "") dirs.push(d + "/applications")
    }
    dirs.push(home + "/.local/share/flatpak/exports/share/applications")
    return dirs
  }

  readonly property var appDirs: _appDirs()

  // ── Listar aplicaciones ────────────────────────────────────────────────────
  // Se re-escanea al arrancar, al abrir, cuando lo pide el IPC (hook de pacman
  // tras instalar/quitar paquetes) y con el Timer de abajo. El panel lee `apps`
  // en caliente. El guard evita lanzar dos re-escaneos a la vez (el proceso
  // tardaría en solaparse y duplicaría el trabajo).
  function refresh(): void {
    if (listProcess.running) return
    listProcess.running = true
  }

  Process {
    id: listProcess
    // Lo ÚNICO de todo el escaneo que todavía necesita una shell es enumerar los
    // directorios: en Quickshell 0.3.1 no hay `FileSystemView` (el módulo Io solo
    // trae `FileView`), así que pedirle la lista de rutas a `find` es lo más
    // corto. Lo que venía después —leer cada .desktop, filtrarlo, quitar
    // duplicados y resolver los iconos— lo hace `_onListed()` en JS, contra un
    // `FileView` reutilizado, sin un solo subproceso por aplicación.
    //
    // `-maxdepth 1` porque solo valen los .desktop sueltos. Los directorios que
    // no existan (aquí hay tres de los cinco) se avisan por stderr y se saltan;
    // `find` sale con código 1 en ese caso y sigue con el resto, así que el
    // código de salida no se mira. `2>/dev/null` es solo para que ese aviso no
    // llene el log de la shell.
    command: ["sh", "-c",
      "find " + root.appDirs.map(d => Shell.shq(d)).join(" ")
        + " -maxdepth 1 -type f -name '*.desktop' 2>/dev/null"]
    stdout: StdioCollector {
      onStreamFinished: root._onListed(this.text)
    }
  }

  // El mismo `FileView` para todos los .desktop, cambiado de ruta en cada lectura.
  // Con `blockLoading` el `text()` es síncrono, que es lo que hace falta para
  // recorrer la lista en un bucle. `printErrors` va activado: si algún .desktop
  // desaparece entre el `find` y su lectura, avisa en vez de callar.
  FileView {
    id: desktopFile
    blockLoading: true
    printErrors: true
  }

  // Lee un fichero de forma SÍNCRONA, que es lo que hace falta para recorrer una
  // lista en un bucle.
  //
  // El paso por la cadena vacía no es cosmético. `text()` reasigna `__path` al
  // valor que ya tenía —lo había puesto `onPathChanged`—, así que poner la ruta
  // nueva NO cambia la propiedad y no dispara nada: `text()` devolvería el
  // contenido del fichero ANTERIOR. Pasar por `""` obliga a que la propiedad
  // cambie dos veces, y el segundo `text()` sí lee el fichero nuevo. Sin esto la
  // lista entera salía con el contenido del primer .desktop.
  function _leer(ruta: string): string {
    desktopFile.path = ""
    desktopFile.path = ruta
    return desktopFile.text()
  }

  // Traduce la salida del `find` (una ruta por línea) a la lista de apps.
  function _onListed(out: string): void {
    const porId = new Set()
    const porNombre = new Set()
    const lista = []
    for (const ruta of String(out).split("\n")) {
      if (ruta === "") continue
      const app = _parse(ruta)
      if (app === null) continue
      // Duplicados por id (el mismo .desktop en varios directorios) y por NOMBRE
      // (dos .desktop distintos con el mismo Name: el del paquete y el hecho a
      // mano, o el `zathura-pdf-mupdf` que repite «Zathura»). Se queda el
      // primero, que por el orden de `appDirs` es el del usuario o el del
      // sistema. La comparación es EXACTA a propósito: el script anterior
      // comparaba con un `case` de shell sobre la cadena de nombres ya vistos, y
      // eso descartaba de más —con «Zathura PDF» en la lista, «Zathura» no
      // aparecía nunca en el lanzador.
      if (porId.has(app.id) || porNombre.has(app.name)) continue
      porId.add(app.id)
      porNombre.add(app.name)
      lista.push(app)
    }
    root.apps = lista
  }

  // Lee un .desktop y devuelve {name, icon, exec, terminal, id}, o null si no es
  // una aplicación visible y lanzable.
  function _parse(ruta: string): var {
    const id = ruta.slice(ruta.lastIndexOf("/") + 1).slice(0, -".desktop".length)
    const campos = _entrada(_leer(ruta))
    if (campos === null) return null
    // Ocultas y plantillas fuera. El script anterior las buscaba con un `grep` por
    // todo el fichero, así que un `Hidden=true` en `[Desktop Action]` también
    // ocultaba la entrada; aquí solo cuenta dentro de `[Desktop Entry]`, que es lo
    // que dice la especificación. Nota: el `grep` viejo era sensible a
    // mayúsculas (`NoDisplay=True` no ocultaba nada) y este `_bool()` no lo es.
    if (_bool(campos, "NoDisplay") || _bool(campos, "Hidden")) return null
    const exec = _sinCampos(campos["Exec"])
    if (exec === "") return null
    let name = campos["Name"]
    if (name === undefined || name === "") name = id
    return {
      name: name,
      icon: _icono(campos["Icon"]),
      exec: exec,
      terminal: _bool(campos, "Terminal"),
      id: id
    }
  }

  // Los campos del grupo [Desktop Entry] de un .desktop, ya sin los escapes de la
  // especificación (\s espacio, \n, \t, \\, \"...). Valen null si el fichero no
  // tiene ese grupo, que es lo que distingue a una entrada de una plantilla.
  //
  // Las claves van en un objeto SIN prototipo (`Object.create(null)`): los
  // nombres de campo de un .desktop los pone quien lo escribe, y en un `{}` normal
  // un campo llamado `constructor` o `__proto__` se colaría en el prototipo en
  // vez de aparecer como clave.
  function _entrada(texto: string): var {
    const campos = Object.create(null)
    let dentro = false
    for (const linea of String(texto).split("\n")) {
      const s = linea.trim()
      if (s === "" || s[0] === "#") continue
      if (s[0] === "[") {
        // Solo el grupo principal; `[Desktop Action ...]` y compañía no mandan.
        dentro = s === "[Desktop Entry]"
        continue
      }
      if (!dentro) continue
      const eq = s.indexOf("=")
      if (eq < 0) continue
      const clave = s.slice(0, eq).trim()
      // El primero gana: `Name` está localizado con `Name[es]`, y la clave base
      // sola puede salir más de una vez en un grupo.
      if (clave === "" || clave in campos) continue
      campos[clave] = s.slice(eq + 1).trim()
        // Los escapes de la especificación. `\s` va aparte y ANTES que el resto:
        // un `\\s` de verdad (una barra invertida literal seguida de una «s»)
        // se comería la barra si se deshaciera en el mismo paso.
        .replace(/\\s/g, " ")
        .replace(/\\([\\"'nrt])/g, "$1")
    }
    return Object.keys(campos).length > 0 ? campos : null
  }

  // Un campo booleano del .desktop, sin distinguir mayúsculas, como el `sed -n
  // 's/^Terminal[[:space:]]*=[[:space:]]*true/1/Ip'` del script anterior.
  function _bool(campos: var, clave: string): bool {
    const v = campos[clave]
    return v !== undefined && v.toLowerCase() === "true"
  }

  // El Exec de la vía terminal, sin los códigos de campo (%f, %U, %i...) que el
  // lanzador no puede rellenar, y sin el espacio de más que deja al quitarlos.
  function _sinCampos(exec: string): string {
    if (exec === undefined || exec === "") return ""
    return exec.replace(/%[fFuUdDnNickvm]/g, "").replace(/\s+/g, " ").trim()
  }

  // `source` lista para un `Image`: "" si el tema de iconos no tiene ese icono.
  //
  // El `Icon=` de un .desktop puede ser un NOMBRE de icono (lo normal) o una
  // RUTA, con o sin barra; las rutas se usan tal cual. Los nombres se preguntan al
  // tema con `iconPath(nombre, true)`, que devuelve "" si no lo tiene. El script
  // anterior buscaba a mano en una lista fija de directorios de cinco temas, y
  // por eso se perdía: los tres Avahi (icono `network-wired`) no salían nunca
  // porque ese icono vive en `hicolor/48x48/status/`, no en `*/apps/`. Con el
  // tema se acierta en los 24.
  //
  // Para RUTAS la convertimos en URL `file://` con los espacios codificados
  // (`%20`, como hace Notifications.appIconPath): una ruta con espacios sin
  // codificar queda rota en el `Image` y la app se queda con la inicial en vez
  // del icono real.
  // Fallback: iconos de apps instaladas fuera de los repositorios (ArtCraft).
  // Deja el icono en el user hicolor con el MISMO nombre que el `Icon=` del
  // .desktop (`ai.storyteller.<app>`), en distintos formatos/tamaños. Si el tema
  // no lo resuelve, el launcher se lo trae directamente del user hicolor: sin
  // esto, las apps instaladas así caían al fallback con la letra y no al icono.
  function _iconoUsuario(icono: string): string {
    const home = Quickshell.env("HOME") || ""
    const cand = [
      home + "/.local/share/icons/hicolor/scalable/apps/" + icono + ".svg",
      home + "/.local/share/icons/hicolor/512x512/apps/" + icono + ".png",
      home + "/.local/share/icons/hicolor/256x256/apps/" + icono + ".png",
      home + "/.local/share/icons/hicolor/128x128/apps/" + icono + ".png",
      home + "/.local/share/icons/hicolor/64x64/apps/" + icono + ".png",
      home + "/.local/share/icons/hicolor/48x48/apps/" + icono + ".png",
      home + "/.local/share/icons/hicolor/32x32/apps/" + icono + ".png",
      home + "/.icons/" + icono + ".png",
      home + "/.icons/" + icono + ".svg"
    ]
    for (var i = 0; i < cand.length; i++) {
      if (cand[i].indexOf("/") >= 0) return "file://" + cand[i].replace(/ /g, "%20")
    }
    return ""
  }

  function _icono(icono: string): string {
    if (icono === undefined || icono === "") return ""
    if (icono.indexOf("/") >= 0) return "file://" + icono.replace(/ /g, "%20")
    const tema = Quickshell.iconPath(icono, true)
    if (tema !== "") return tema
    return root._iconoUsuario(icono)
  }

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    Surfaces.open("launcher")
    root.menuActive = true
    // Re-escaneo al abrir: la lista que se lee es la de este momento. Antes
    // solo se refrescaba al arrancar la shell y cada 2 min, así que una app
    // instalada durante la sesión podía no aparecer hasta que se cumpliera el
    // ciclo (y con la isla cerrada no aparecía nunca a tiempo).
    root.refresh()
  }

  function close(): void {
    root.menuActive = false
  }

  function toggle(): void {
    if (root.menuActive) root.close()
    else root.open()
  }

  // ── Lanzar una aplicación y cerrar el launcher ─────────────────────────────
  function launch(app: var): void {
    if (app === undefined || app === null) return
    root.lastError = ""
    root.menuActive = false
    if (app.terminal) {
      // `Settings.terminalForApps` es el ajuste del usuario si lo hay, y si no la
      // terminal detectada al arrancar (ver services/Settings.qml). Si no hay
      // ninguna de las dos, se avisa y se deja el launcher abierto, en vez de
      // lanzar `sh -c "foot -e vim"` contra un binario que no está: el comando
      // se perdería en silencio y parecería que el launcher va roto.
      const term = Settings.terminalForApps
      if (term === "") {
        root.lastError = Lang.tr("launch.err.noTerm")
        root.menuActive = true
        return
      }
      Quickshell.execDetached(["sh", "-c", "env -u DISPLAY " + term + " " + app.exec])
    } else {
      // `env -u DISPLAY`: las Craft Apps y demás apps nativas wayland (winit)
      // caen al backend X11 cuando DISPLAY está en el entorno, y entonces el
      // cursor lo pinta Xwayland como el por defecto de X11. Sin DISPLAY winit
      // elige wayland y el cursor de la sesión (Vision-Black) se ve bien.
      Quickshell.execDetached(["sh", "-c", "env -u DISPLAY gtk-launch " + app.id])
    }
  }

  // Aviso de la última app que no se pudo lanzar. Vacío = nada que avisar. El
  // launcher lo pinta encima de la lista; se limpia al abrir y al elegir otra
  // app, así que no se queda pegado.
  property string lastError: ""

  // Re-escaneo periódico: cubre instalaciones fuera de pacman (flatpak,
  // .desktop hechos a mano en ~/.local) que un hook de pacman no puede ver.
  //
  // SOLO corre con el lanzador abierto. Antes era `running: true` y disparaba
  // cada 2 min durante toda la sesión, con la isla cerrada y sin que nadie
  // pudiera ver el resultado: un `sh` más ~30 subprocesos cada 120 s para nada.
  // Ahora la frescura está donde se ve: `open()` re-escanea al abrir (la lista
  // que vas a leer es la del momento) y este Timer solo la mantiene al día
  // mientras la estás mirando, por si instalas algo sin cerrar el panel.
  Timer {
    interval: 120000
    repeat: true
    running: root.menuActive
    onTriggered: root.refresh()
  }

  Component.onCompleted: root.refresh()
}
