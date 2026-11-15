pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

import qs.services
import qs.components.widgets

// Captura de pantalla con menú de la shell (Mod+Shift+S, estilo Win+Shift+S).
//  - Abre el overlay que oscurece la pantalla con el menú INFERIOR para elegir
//    la forma. Por defecto entra en modo Rectángulo: basta con arrastrar sobre
//    la pantalla (el menú se oculta al empezar) y al soltar se captura solo.
//  - "rect"   → grim + wl-copy (script screenshot-region.sh): guarda el PNG en
//               la carpeta de capturas (settings `screenshotDir`; vacía = la de
//               capturas del sistema) y lo copia al portapapeles si
//               `screenshotClip` está puesto.
//  - "window" → PICKER PROPIO de la shell (sin el grab de niri): mientras pasas
//               el cursor se DESTACA la ventana bajo él (borde accent + chip
//               con título) en vivo; con un clic se captura esa ventana, aunque
//               no tenga el foco (screenshot-window-id.sh: anillo + captura).
//  - "screen" → grim del monitor enfocado (script screenshot-screen.sh), a la
//               misma carpeta y con la misma copia al portapapeles que "rect",
//               y banner con preview, igual que las demás.
//  - El overlay se oculta ANTES de capturar (si no, saldría en la imagen); un
//    pequeño margen deja que el compositor lo recorra primero.
//
// Picker de ventanas (modo "window"):
//   La shell conoce la geometría de las ventanas por `niri msg --json windows`
//   (layout.pos_in_scrolling_layout = [col,row]; layout.tile_size = [ancho,alto]
//   en píxeles lógicos) y la posición del cursor por el mousemove del overlay
//   (que cubre la pantalla completa). Con eso calcula en qué ventana está el
//   cursor y soporta el layout de columnas de niri (gap+margen de layout.kdl),
//   respetando la zona exclusiva del island arriba. No depende del grab de
//   pick-window (que no destacaba nada hasta hacer clic).
Singleton {
  id: root

  // ── Estado ─────────────────────────────────────────────────────────────────
  // PARA QUÉ se abrió el overlay. "shot" = el menú de captura de siempre (el
  // de Mod+Shift+S) y "rec" = se está eligiendo QUÉ ZONA o QUÉ VENTANA para
  // grabar (el grabador, Mod+Shift+R, abre este mismo overlay en vez de
  // escribir otro desde cero: el arrastre y el picker de ventanas ya estaban
  // hechos y probados, y duplicar cien líneas de overlay para que el resultado
  // sea el mismo es la peor forma de ahorrar trabajo).
  //
  // Solo cambia QUIÉN se avisa al terminar. Con "shot" se lanza el script de
  // grim; con "rec" se llama a Record con la geometría YA GLOBAL, que es
  // justo lo que wf-recorder quiere para su `-g` y lo que aquí no hay que
  // volver a sumar. Al terminar vuelve a "shot" sea cual sea, para que un
  // fallo a medio camino no deje la captura normal en modo grabador.
  property string target: "shot"
  property bool menuOpen: false
  readonly property bool isOpen: menuOpen
  property bool selecting: false         // arrastre de rectángulo en curso
  property bool picking: false           // eligiendo la ventana a capturar con un clic
  property string mode: "rect"           // "rect" | "window" | "screen"
  property point selectStart: Qt.point(0, 0)
  property point selectEnd: Qt.point(0, 0)
  property rect region: Qt.rect(0, 0, 0, 0)   // región elegida (local a la ventana)
  property int regionOffsetX: 0          // posición del output (para grim, global)
  property int regionOffsetY: 0

  // Rectángulos lógicos de los OUTPUTS, o sea dónde se puede dibujar de
  // verdad. Los rellena el mismo poll del picker con `niri msg --json
  // outputs`. Vacío significa "todavía no se sabe": el poll solo corre
  // mientras se está eligiendo o vigilando, y entonces no se acota nada
  // (ver pickLaunch y outputFor).
  property var _outRects: []             // [{x, y, w, h}]

  // Picker: rectángulos globales de las ventanas del workspace activo.
  property var openWindows: []           // [{id, title, x, y, w, h}]
  property int hoveredWinId: -1          // ventana bajo el cursor (-1 = ninguna)
  property string hoveredTitle: ""
  property rect hoveredWinRect: Qt.rect(0, 0, 0, 0)   // global (espacio compositor)

  // Internos del picker (sin dependencias circulares: buffers de polling).
  // _winLines acumula los FRAGMENTOS de SplitParser: emite UNA línea por
  // onRead(s) SIN el delimitador (nunca reconstruye los \n), así que hay que
  // guardarlos en un array y parsear por posición, no buscando separadores
  // en el texto (un título de ventana podría contenerlos).
  property int _pickId: -1
  property string _pickTitle: ""
  // Geometría global de la ventana elegida, congelada en el momento del clic
  // (ver clickPick). La necesita el grabador, que no puede permitirselo: se la
  // pasa a wf-recorder como `-g` y tiene que ser LA ventana que se vio.
  property rect _pickRect: Qt.rect(0, 0, 0, 0)
  // Vigilancia de esa misma ventana mientras se está grabando. El `-g` está
  // congelado y no hay forma de seguir a una ventana, así que no se sigue: se
  // comprueba. Se guarda el rectángulo global del momento de elegirla y el
  // mismo polledor del picker lo compara en cada pasada.
  // Números sueltos y no un `rect` por el mismo motivo que en pickLaunch: un
  // `rect` en QML es un tipo de valor compartido, y aquí se compara contra
  // valores que cambian con cada pasada.
  property int _watchId: -1
  property int _watchX: 0
  property int _watchY: 0
  property int _watchW: 0
  property int _watchH: 0
  property bool _watchSaid: false    // ya se ha avisado: una vez por grabación
  // Última posición GLOBAL del cursor (output + local): el swipe de 3 dedos
  // mueve la vista SIN mover el cursor, así que el re-destacado del polling la
  // usa para re-evaluar qué ventana está bajo el cursor con la geometría nueva.
  property int _lastGx: -1
  property int _lastGy: -1
  // Última viewPos conocida (snap de reposo): continuidad para desempatar
  // cuando la columna activa publica dos snaps (columnas intermedias).
  property double _lastViewPos: -10

  // Geometría de soporte del layout de columnas de niri (ver layout.kdl:
  // `gaps 10` y el espacio reservado por el island arriba).
  readonly property int winGap: 10
  readonly property int winTopY: root.islandZone() + root.winGap
  readonly property int winLeftX: root.winGap

  function islandZone(): int {
    // Lo mismo que reserva la capa del island (ver IslandWindow.pillZone): con
    // «Ocultar sola» no reserva nada, y niri pone las ventanas desde arriba. Si
    // aquí se sumara la banda, el marco del selector caería más abajo que la
    // ventana real. En extendido la banda es la barra entera.
    if (Settings.islandAutoHide) return 0;
    var h = Settings.extendedBar ? BarMetrics.height : Settings.surfaceSizes.collapsed.height;
    return BarMetrics.top + h + Settings.islandBottomMargin;
  }

  // Workspace activo directo desde `niri msg --json workspaces`: primero el
  // del output enfocado (is_focused — el que el usuario está viendo al abrir
  // el picker), y como respaldo el is_active (workspace visible de un output
  // sin foco de teclado). Devuelve -1 si no se puede determinar.
  function activeWorkspaceFromJson(js: string): int {
    try {
      var arr = JSON.parse(js);
      if (!Array.isArray(arr))
        return -1;
      for (var i = 0; i < arr.length; i++) {
        if (arr[i] && arr[i].is_focused === true)
          return arr[i].id;
      }
      for (var j = 0; j < arr.length; j++) {
        if (arr[j] && arr[j].is_active === true)
          return arr[j].id;
      }
    } catch (err) { /* sin data: respaldo en computeWindows */ }
    return -1;
  }

  // Ventana activa del workspace activo desde `niri msg --json workspaces`:
  // active_window_id del workspace enfocado (is_focused / is_active, igual que
  // activeWorkspaceFromJson). Al contrario que windows[].is_focused (que se
  // APAGA cuando el island, capa Exclusive, retiene el foco de teclado durante
  // el picking [KeyboardFocus::LayerShell, ninguna ventana queda focusable]),
  // active_window_id se deriva EN VIVO de la columna activa de niri y SÍ
  // sigue al swipe de 3 dedos (el snap del gesto activa la columna).
  // Devuelve -1 si no se puede determinar (el respaldo en computeWindows
  // intenta is_focused).
  function activeWindowIdFromJson(js: string): int {
    try {
      var arr = JSON.parse(js);
      if (!Array.isArray(arr))
        return -1;
      for (var i = 0; i < arr.length; i++) {
        if (arr[i] && arr[i].is_focused === true)
          return (arr[i].active_window_id !== undefined && arr[i].active_window_id !== null) ? arr[i].active_window_id : -1;
      }
      for (var j = 0; j < arr.length; j++) {
        if (arr[j] && arr[j].is_active === true)
          return (arr[j].active_window_id !== undefined && arr[j].active_window_id !== null) ? arr[j].active_window_id : -1;
      }
    } catch (err) { /* sin data: respaldo en computeWindows */ }
    return -1;
  }

  // Rectángulo normalizado a partir del arrastre.
  readonly property rect selRect: (function () {
      var x = Math.min(root.selectStart.x, root.selectEnd.x);
      var y = Math.min(root.selectStart.y, root.selectEnd.y);
      return Qt.rect(x, y, Math.abs(root.selectEnd.x - root.selectStart.x), Math.abs(root.selectEnd.y - root.selectStart.y));
    })()

  // ── Carpeta y portapapeles de las capturas ─────────────────────────────────
  // Dónde cae el PNG del menú (Mod+Shift+S) y si además se copia al
  // portapapeles. Estos dos ajustes NO son el `screenshotPath` de niri: ese es
  // el sitio donde niri guarda sus capturas NATIVAS (las de sus acciones
  // screenshot-* sin `--path`); el menú de la shell captura con sus propios
  // scripts (scripts/screenshot-region/screen/window-id.sh, grim o el pick de
  // niri) y no pasa por `screenshot-path` del startup.kdl, así que su carpeta
  // es otra llave.
  //
  // La carpeta se resuelve como `Record.dir` con los VÍDEOS, pero para
  // IMÁGENES: el ajuste del usuario manda; con él vacío se busca la carpeta de
  // imágenes del sistema ($XDG_PICTURES_DIR del entorno → el de user-dirs.dirs
  // → ~/Pictures) con /Screenshots al final. El paso user-dirs.dirs no es un
  // adorno: en una instalación en español la variable suele vivir solo ahí y
  // sin él las capturas acabarían en un ~/Pictures recién creado mientras las
  // imágenes están en ~/Imágenes.
  // Carpeta de destino (services/UserDirs.qml): ajuste → $XDG_PICTURES_DIR →
  // user-dirs.dirs → ~/Pictures/Screenshots.
  readonly property string shotDir: UserDirs.resolveDir(Settings.screenshotDir,
    "XDG_PICTURES_DIR", "Screenshots", Quickshell.env("HOME") + "/Pictures/Screenshots")
  // Copia al portapapeles en el formato de un flag de la shell: "1" sí, "0" no.
  readonly property string clipFlag: Settings.screenshotClip ? "1" : "0"

  // (El tercer paso de `shotDir` —user-dirs.dirs— lo lee services/UserDirs
  // una vez para toda la shell.)

  // ── Abrir / cerrar ─────────────────────────────────────────────────────────
  function open(): void {
    // Un picking en curso se interrumpe ANTES de nada (detiene el polling: sin
    // esto winPoller seguiría ciclando porque ya no lo frena ningún picking).
    if (root.picking)
      root.cancelPick();
    // "Lo último gana" (services/Surfaces.qml, que tiene la tabla entera).
    Surfaces.open("screenshot");
    root.resetRec();
    root.mode = "rect";
    root.selecting = false;
    root.picking = false;
    root.menuOpen = true;
  }

  // Abrir el overlay para ELEGIR QUÉ GRABAR, en vez de para capturar. Lo llama
  // Record.beginSelect() (services/Record.qml).
  //
  // "rect" deja el overlay esperando el arrastre, igual que el de captura pero
  // SIN la tarjeta inferior: el modo ya venía elegido en el panel del grabador
  // y ofrecer los otros dos ahí sería ofrecer cambiar a algo que no se va a
  // grabar. "window" entra directo en el picker (que es lo que ya hace
  // capture("window"), con su resaltado en vivo de la ventana bajo el cursor).
  function openRec(m: string): void {
    if (root.picking)
      root.cancelPick();
    Surfaces.open("screenshot");
    root.resetRec();
    root.target = "rec";
    if (m === "window") {
      root.beginPick();
      return;
    }
    root.mode = "rect";
    root.selecting = false;
    root.menuOpen = true;
  }

  // Deja el overlay como estaba, sin abrir nada, y vuelve a "shot". Lo llama
  // Record cuando recoge el overlay por su cuenta (al abrir cualquiera de sus
  // dos paneles). Deliberadamente NO llama a Record: si lo hiciera, abrir el
  // panel del grabador se llamaría a sí mismo una y otra vez.
  function resetRec(): void {
    if (root.picking) {
      root.picking = false;
      winPoller.stop();
      winProc.stop();
      root.openWindows = [];
      root.hoveredWinId = -1;
      root.hoveredTitle = "";
      root.hoveredWinRect = Qt.rect(0, 0, 0, 0);
    }
    root.target = "shot";
    root.menuOpen = false;
    root.selecting = false;
  }

  // Cancelar el overlay. En modo "rec" NO se vuelve al menú de captura (que no
  // tiene sentido: se entró desde el panel del grabador) sino al panel del
  // grabador, en el MISMO fotograma. Sin ese "en el mismo fotograma" habría un
  // instante sin nada abierto —y sin captura en curso ni panel— en el que un
  // Escape a más se iría a la ventana de debajo, que es el síntoma clásico de
  // este tipo de dejar caer un overlay.
  function close(): void {
    if (root.target === "rec") {
      root.resetRec();
      Record.openMenu();
      return;
    }
    if (root.picking)
      root.cancelPick();
    root.menuOpen = false;
    root.selecting = false;
  }

  function toggle(): void {
    if (root.menuOpen || root.selecting)
      root.close();
    else
      root.open();
  }

  function setMode(m: string): void {
    // En modo grabador el modo NO se toca: lo eligió el panel (Región/Ventana)
    // y si aquí se pudiera cambiar, el overlay acabaría enseñando "Ventana"
    // mientras quien lo abrió pidió una región, y soltaría la captura que no
    // se esperaba. Los clics que podrían hacerlo están en la tarjeta oculta,
    // pero el teclado del overlay (1/2/3 y las flechas) sigue llegando aquí, y
    // esa es justo la razón de esta guarda.
    if (root.target === "rec") return
    if (m === "window" || m === "screen" || m === "rect")
      root.mode = m;
  }

  // ── Arrastre de rectángulo ────────────────────────────────────────────────
  // `ox`/`oy` = posición lógica del output en el espacio del compositor: se
  // guarda aquí para traducir la región a coordenadas globales al lanzar grim.
  function beginSelection(p: point, ox: int, oy: int): void {
    root.regionOffsetX = ox;
    root.regionOffsetY = oy;
    root.selectStart = p;
    root.selectEnd = p;
    root.selecting = true;      // oculta el menú al empezar a seleccionar
  }

  function updateSelection(p: point): void {
    root.selectEnd = p;
  }

  function endSelection(p: point): void {
    root.selectEnd = p;
    // Clic sin arrastre (región minúscula): se devuelve el menú, no se captura.
    if (root.selRect.width < 3 || root.selRect.height < 3) {
      root.selecting = false;
      return;
    }
    root.captureRegion(root.selRect);
  }

  function cancelSelection(): void {
    root.selecting = false;
  }

  // ── Captura de región (rectángulo) ─────────────────────────────────────────
  function captureRegion(r: rect): void {
    root.region = r;
    root.selecting = false;
    root.menuOpen = false;      // el overlay debe salir del fotograma
    regionTimer.restart();
  }

  Timer {
    id: regionTimer
    interval: 250              // margen para que el compositor recorra el cierre
    onTriggered: root.launchRegion()
  }

  function launchRegion(): void {
    // Coordenadas enteras en formato grim: "X,Y WxH" (globales = local + output)
    var gx = Math.round(root.region.x) + root.regionOffsetX;
    var gy = Math.round(root.region.y) + root.regionOffsetY;
    var w = Math.round(root.region.width);
    var h = Math.round(root.region.height);
    // Grabador: la geometría global se la pasa tal cual a Record, que la
    // redondea a pares (h264 es 4:2:0) y se la pasa a wf-recorder con su `-g`.
    // Sin acotar, y no por descuido: la zona la dibuja el usuario encima de la
    // pantalla, así que sale de dentro por construcción. Lo que sí puede salirse
    // es una VENTANA, y eso se acota en pickLaunch.
    // Se devuelve a "shot" ANTES de lanzar: si Record hiciera nada (porque no
    // está instalado, por ejemplo) el overlay no debe quedar marcado como
    // grabador, o el siguiente Mod+Shift+S heredaría el modo equivocado.
    if (root.target === "rec") {
      root.target = "shot";
      root.mode = "rect";
      Record.startRegion(gx, gy, w, h, false);
      return;
    }
    var reg = gx + "," + gy + " " + w + "x" + h;
    // La carpeta y la copia al portapapeles van como argumentos APARTE (no
    // cosidos dentro de `reg`): la carpeta puede contener espacios, y meterla
    // en la misma cadena haría que el script la leyera partida. El script los
    // acepta como argumentos finales OPCIONALES para no romper su llamada a
    // mano; del menú siempre llegan los dos.
    Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/screenshot-region.sh"), reg, root.shotDir, root.clipFlag]);
  }

  // ── Ventana (picker con clic) / pantalla completa ──────────────────────────
  function capture(m: string): void {
    if (m === "rect") {
      root.setMode("rect");   // se captura arrastrando
      return;
    }
    root.mode = m;
    if (m === "window") {
      root.beginPick();
      return;
    }
    root.menuOpen = false;
    launchTimer.restart();
  }

  Timer {
    id: launchTimer
    interval: 200              // margen para que el compositor recorra el cierre
    onTriggered: root.launchNiri()
  }

  function launchNiri(): void {
    // Modo pantalla: script grim propio (monitor enfocado + la copia que pida
    // el ajuste + banner), en lugar de `niri msg action screenshot-screen`, que
    // manda su aviso en inglés ("Screenshot captured") y no unifica el estilo
    // con el resto.
    Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/screenshot-screen.sh"), root.shotDir, root.clipFlag]);
  }

  // ── Picker de ventanas (modo picking) ──────────────────────────────────────
  // El overlay cubre la pantalla completa; cada output tiene su propia ventana
  // del island, así que el mousemove de la que tiene el cursor llega aquí en
  // coordenadas locales + el offset del output → globales (espacio compositor).
  function beginPick(): void {
    root.mode = "window";
    root.menuOpen = false;
    root.openWindows = [];
    root.hoveredWinId = -1;
    root.hoveredTitle = "";
    root.hoveredWinRect = Qt.rect(0, 0, 0, 0);
    root.picking = true;
    winPoller.restart();                  // arranca el polling de geometría
    if (!winProc.running)
      winProc.start();           // primer poll ya, sin esperar al tick
  }

  function cancelPick(): void {
    root.picking = false;
    winPoller.stop();
    winProc.stop();
    root.openWindows = [];
    root.hoveredWinId = -1;
    root.hoveredTitle = "";
    root.hoveredWinRect = Qt.rect(0, 0, 0, 0);
    // Cancelar devuelve el menú (igual que un clic diminuto en modo rect):
    // Esc o clic en el fondo dejan el selector listo para reintentar. En modo
    // grabador no: aquí no hay "reintentar" sino volver al panel de donde se
    // salió, que es lo que hace close() (y por eso se le delega en vez de
    // repetir su mitad).
    if (root.target === "rec") {
      root.close();
      return;
    }
    root.menuOpen = true;
  }

  // Posición del cursor en GLOBAL (local + offset del output) y re-destacado.
  function updateCursor(p: point, ox: int, oy: int): void {
    root._lastGx = p.x + ox;
    root._lastGy = p.y + oy;
    root.applyHover(root._lastGx, root._lastGy);
  }

  // Re-destacado con la geometría vigente de openWindows: la ventana bajo el
  // cursor (hasta entonces solo se reevaluaba al MOVER el ratón, pero el swipe
  // horizontal de 3 dedos desplaza la vista del workspace dejando el cursor
  // quieto, y la ventana que hay debajo cambia). El polling llama a esta
  // función con la última posición conocida del cursor tras cada refresh de
  // geometría; el rect se refresca siempre (la ventana puede haberse movido)
  // y el id/título solo cuando cambia el destinatario.
  function applyHover(gx: int, gy: int): void {
    if (!root.picking)
      return;
    var hit = -1;
    for (var i = 0; i < root.openWindows.length; i++) {
      var w = root.openWindows[i];
      if (gx >= w.x && gx <= w.x + w.w && gy >= w.y && gy <= w.y + w.h) {
        hit = w.id;
        break;
      }
    }
    if (hit >= 0) {
      var wi = root.openWindows[i];
      root.hoveredWinRect = Qt.rect(wi.x, wi.y, wi.w, wi.h);
      if (hit !== root.hoveredWinId) {
        root.hoveredWinId = hit;
        root.hoveredTitle = wi.title;
      }
    } else if (root.hoveredWinId >= 0) {
      root.hoveredWinId = -1;
      root.hoveredTitle = "";
      root.hoveredWinRect = Qt.rect(0, 0, 0, 0);
    }
  }

  // ── Vigilancia de la ventana que se está grabando ──────────────────────────
  // Arranca al lanzar la grabación en modo ventana y se apaga sola (ver el
  // onTriggered de winPoller). Se queda aquí y no en Record porque el rectángulo
  // global de una ventana lo sabe calcular este servicio y solo este.
  function watchWindow(id: int, gx: int, gy: int, w: int, h: int): void {
    root._watchId = id;
    root._watchX = gx;
    root._watchY = gy;
    root._watchW = w;
    root._watchH = h;
    root._watchSaid = false;
    if (!winPoller.running) {
      winPoller.restart();
      if (!winProc.running)
        winProc.start();     // poll ya, sin esperar al tick
    }
  }

  // Tras cada refresco de geometría: ¿la ventana vigilada sigue donde se
  // eligió? Si no, lo que sale en el vídeo ya no es lo que se eligió, y eso se
  // dice una vez (lo dice Record).
  function checkWatched(): void {
    if (root._watchId < 0 || root._watchSaid)
      return
    // Con la lista vacía no se sabe si la ventana se fue o si el poll no pudo
    // leer nada de niri. Un aviso falso es peor que no avisar, así que con la
    // lista vacía no se concluye nada.
    if (root.openWindows.length === 0)
      return
    for (var i = 0; i < root.openWindows.length; i++) {
      var w = root.openWindows[i];
      if (w.id !== root._watchId)
        continue
      // Tolerancia de 4 px: la posición se deduce del layout más un snap de la
      // vista y eso redondea, así que el margen va holgado; lo que de verdad
      // mueve una ventana son columnas enteras, y lo que la redimensiona,
      // decenas de píxeles. Con el layout quieto no hay ni un píxel de deriva
      // (medido en 83 pasadas del poll), así que el margen no hace falta más.
      if (Math.abs(w.x - root._watchX) > 4 || Math.abs(w.y - root._watchY) > 4
          || Math.abs(w.w - root._watchW) > 4 || Math.abs(w.h - root._watchH) > 4) {
        root._watchSaid = true;
        Record.noteWindowMoved();
      }
      return
    }
    // Está en niri pero no sale en la lista del workspace activo: se fue a
    // otro escritorio, la cerraron o pasó a flotante. El área grabada ya no es
    // la ventana en ninguno de los tres casos.
    root._watchSaid = true;
    Record.noteWindowMoved();
  }

  // Clic: si hay ventana bajo el cursor se captura; si no, se cancela.
  function clickPick(p: point, ox: int, oy: int): void {
    root.updateCursor(p, ox, oy);
    if (root.hoveredWinId < 0) {
      root.cancelPick();
      return;
    }
    var id = root.hoveredWinId;
    var title = root.hoveredTitle;
    // El rectángulo se COPIA ahora y no se lee en el temporizador de más
    // abajo. Antes no hacía falta (el script recibía el id y sacaba la
    // geometría él mismo), pero para el grabador hay que pasar los píxeles
    // exactos a wf-recorder, y `hoveredWinRect` es un dato vivo: entre el
    // clic y el lanzamiento el polling puede haberlo refrescado con otra
    // ventana, si el usuario movió el cursor por el borde. Guardarlo en el
    // clic es lo que garantiza que se grabe la ventana que se vio, no la
    // que hubiera un cuarto de segundo después.
    // La copia es con `Qt.rect(...)` y no con una asignación tal cual porque
    // un `rect` en QML es un tipo de valor COMPARTIDO: `_pickRect = r` dejaría
    // las dos propiedades apuntando a la misma caja, y cualquier retoque de
    // `hoveredWinRect` (que el polling refresca) cambiaría también la
    // geometría congelada del lanzamiento.
    var r = root.hoveredWinRect;
    root.picking = false;
    winPoller.stop();
    winProc.stop();
    root.hoveredWinId = -1;
    root._pickId = id;
    root._pickTitle = title;
    root._pickRect = Qt.rect(r.x, r.y, r.width, r.height);
    pickLaunch.restart();                 // margen para que el overlay desaparezca
  }

  Timer {
    id: winPoller
    interval: 120
    repeat: true
    onTriggered: {
      // El polledor tiene dos motivos para existir: el picker abierto y la
      // ventana que se está grabando. Sin ninguno se para, para no estar
      // preguntándole a niri cada 120 ms por nada. Y el segundo motivo se
      // apaga solo en cuanto la grabación deja de estar en marcha, que es lo
      // que cubre el lanzamiento fallido sin que nadie tenga que llamar a
      // nada para limpiar.
      if (!root.picking && !(root._watchId >= 0
          && (Record.recording || Record.paused || Record.active))) {
        root._watchId = -1;
        winPoller.stop();
        return
      }
      if (!winProc.running)
        winProc.start();
    }
  }

  // Polling de geometría: `niri msg --json windows` (JSON compacto de UNA
  // línea), el offset lógico del output enfocado y el workspace activo
  // (workspaces[].is_focused, que NUNCA depende del foco de teclado de una
  // ventana). Cada salto de línea del stream = un onRead de SplitParser (sin
  // el \n): posición fija 0 = windows, 2 = focused-output, 4 = workspaces
  // (el 1 y el 3 son los `echo _NIRI_LINESEP_`). Los `echo` garantizan las 5
  // líneas aunque un comando falle (2>/dev/null = línea vacía).
  // Proceso encapsulado (StdioProcess): acumula stdout y avisa al terminar.
  StdioProcess {
    id: winProc
    command: ["sh", "-c", "niri msg --json windows 2>/dev/null; echo _NIRI_LINESEP_; " + "niri msg --json focused-output 2>/dev/null; echo _NIRI_LINESEP_; " + "niri msg --json workspaces 2>/dev/null; echo _NIRI_LINESEP_; " + "niri msg --json outputs 2>/dev/null"]
    onFinished: (out) => {
      if (!root.picking && root._watchId < 0)
        return;
      var lines = String(out).split("\n");
      if (lines.length < 1)
        return;
      // Por posición, no por contenido: el marcador/nombre de una ventana
      // jamás puede confundir el reparto. Cada comando emite UNA línea
      // (aunque falle: 2>/dev/null y el echo siguiente separan), así que
      // el stream siempre es [win, SEP, out, SEP, ws, SEP, outputs] →
      // índices 0/2/4/6.
      var winJson = lines[0];
      var outJson = lines.length > 2 ? lines[2] : "";
      var wsJson = lines.length > 4 ? lines[4] : "";
      var outputsJson = lines.length > 6 ? lines[6] : "";
      var outX = 0;
      var outY = 0;
      var viewW = 0;
      if (outJson.trim() !== "") {
        try {
          var fo = JSON.parse(outJson);
          if (fo && fo.logical) {
            outX = Math.round(fo.logical.x || 0);
            outY = Math.round(fo.logical.y || 0);
            viewW = Math.round(fo.logical.width || 0);
          }
        } catch (err) { /* sin offset: asumir 0,0 */ }
      }
      // Los límites de los outputs, que son los del rectángulo grabable
      // (ver pickLaunch). Antes de computeWindows para tenerlos a mano.
      root.parseOutputs(outputsJson);
      root.computeWindows(winJson, outX, outY, root.activeWorkspaceFromJson(wsJson), viewW, root.activeWindowIdFromJson(wsJson));
      // La geometría ya está al día, que es justo lo que necesita la
      // vigilancia de la ventana que se está grabando.
      root.checkWatched();
    }
  }

  // ── Dónde se puede dibujar: los rectángulos lógicos de los outputs ─────────
  // `niri msg --json outputs` NO devuelve una lista sino un MAPA: una clave por
  // conector ("eDP-1", "DP-2"…) y dentro los datos de ese output, con `logical`
  // para las coordenadas y el tamaño en los que se dibuja. Un output apagado
  // viene sin `logical` y no se dibuja, así que se salta. Con la lista vacía NO
  // se acota nada: no saber dónde está la pantalla es motivo para no tocar el
  // rectángulo, no para recortarlo a lo que sea.
  function parseOutputs(json: string): void {
    var map;
    try {
      map = JSON.parse(json);
    } catch (err) {
      return;
    }
    if (map === null || typeof map !== "object")
      return;
    var rects = [];
    for (var name in map) {
      var l = map[name] ? map[name].logical : null;
      if (!l)
        continue;
      var ow = Math.round(l.width || 0);
      var oh = Math.round(l.height || 0);
      if (ow <= 0 || oh <= 0)
        continue;
      rects.push({x: Math.round(l.x || 0), y: Math.round(l.y || 0), w: ow, h: oh});
    }
    // Lo que llega de niri reemplaza la lista entera; un fallo al leer (no
    // parsea, o ningún output con tamaño) deja la anterior, que a lo sumo
    // estará algo vieja pero no vacía.
    if (rects.length > 0)
      root._outRects = rects;
  }

  // Acota el rectángulo al output donde cae. POR QUÉ hace falta: si el `-g` no
  // cabe en el output, wf-recorder no falla ni recorta —graba la PANTALLA
  // ENTERA— y solo lo dice por stderr: «Bad geometry: 965,58, capturing whole
  // output instead.» seguido de «selected region 0,0 1920x1080» (medido con
  // `-g 965,58 1900x1012` en un eDP-1 de 1920x1080, que es justo el caso de una
  // ventana más ancha que la pantalla: sale un vídeo de 1920x1080). Ese stderr
  // lo guarda Record para el panel, y durante la grabación el panel está
  // cerrado, así que el aviso no lo lee nadie y el vídeo no es lo que se pidió.
  //
  // Acotando, lo que sale es la parte de la ventana que se ve, que es lo único
  // grabable, y `clipped` avisa de que está recortada (lo dice Record). Devuelve
  // un {x, y, w, h, clipped}. Sin `_outRects` (aún sin poll, o niri no
  // respondió) devuelve el rectángulo tal cual y `clipped` a false: no saber
  // dónde está la pantalla es motivo para no tocar nada, no para recortarlo a lo
  // que sea.
  //
  // Si se sabe dónde están las pantallas y el rectángulo no se solapa con NINGUNA
  // (ventana fuera de la pantalla entera), el recorte sale vacío y es Record quien
  // lo explica en el panel (ver startRegion). Acotarlo a la pantalla más cercana
  // grabaría un trozo que no es de la ventana, y dejarlo sin acotar dejaría pasar
  // justo el fallo que esto arregla.
  function clampToOutput(gx: int, gy: int, w: int, h: int): var {
    if (root._outRects.length === 0)
      return {x: gx, y: gy, w: w, h: h, clipped: false}
    var out = root.outputFor(gx, gy, w, h);
    if (!out)
      return {x: gx, y: gy, w: 0, h: 0, clipped: true}
    var x1 = Math.max(gx, out.x);
    var y1 = Math.max(gy, out.y);
    var x2 = Math.min(gx + w, out.x + out.w);
    var y2 = Math.min(gy + h, out.y + out.h);
    if (x2 - x1 >= w && y2 - y1 >= h)
      return {x: gx, y: gy, w: w, h: h, clipped: false}
    return {x: x1, y: y1, w: Math.max(0, x2 - x1), h: Math.max(0, y2 - y1),
      clipped: true}
  }

  // El output donde cae el rectángulo, o null si no se solapa con ninguno. Si se
  // solapara con varios (ventana a caballo entre dos monitores) gana el de más
  // solape: es el que más de la ventana deja a la vista, y el recorte tiene que
  // caber en UNA pantalla, porque un `-g` que no cabe entero en una pantalla lo
  // que hace wf-recorder es grabar esa pantalla entera (medido, ver
  // clampToOutput).
  function outputFor(gx: int, gy: int, w: int, h: int): var {
    var best = null;
    var bestArea = 0;
    var rects = root._outRects;
    for (var i = 0; i < rects.length; i++) {
      var o = rects[i];
      var x1 = Math.max(gx, o.x);
      var y1 = Math.max(gy, o.y);
      var x2 = Math.min(gx + w, o.x + o.w);
      var y2 = Math.min(gy + h, o.y + o.h);
      var area = (x2 - x1) * (y2 - y1);
      if (area > bestArea) {
        bestArea = area;
        best = o;
      }
    }
    return best;
  }

  // ── Geometría: JSON de niri → rectángulos globales del workspace activo ────
  // niri coloca las ventanas en columnas: pos_in_scrolling_layout = [col,row]
  // (1-based), tile_size = tamaño lógico. Las columnas se suceden con el gap
  // de layout.kdl; dentro de cada columna las filas se apilan igual. Los
  // rectángulos se suman al offset del output para trabajar en globales.
  // (Válido para el layout clásico de niri: split de columnas apiladas;
  // ventanas flotantes y splits anidados se omiten en este picker.)
  // `activeWs`: id del workspace activo tomado de `niri msg --json workspaces`
  // (workspaces[].is_focused). Si no llega (respaldo), se infiere del foco de
  // teclado de la ventana (`is_focused`), igual que en la v1 del picker.
  // Vista desplazada: niri NO expone el offset de la vista por IPC (tile_pos_
  // in_workspace_view solo se puebla para ventanas flotantes, que aquí se
  // omiten), pero tras el swipe (3 dedos) o el foco, el estado EN REPOSO es
  // determinístico: la vista hace "snap" dejando la columna ACTIVA alineada
  // con su padding y on-screen_x(i) = colX(i) - viewPos, con
  // viewPos = colX(activa) - pad y pad = clamp((viewW - colW(activa))/2, 0,
  // gap). Así el destaque sigue a la vista aunque esté desplazada (p. ej.
  // Chrome expandida a pantalla). Aproximación de ajuste a la izquierda
  // (los right-snaps de columnas estrechas quedan fuera del caso de uso).
  // viewWArg = ancho lógico del output enfocado (`niri msg --json
  // focused-output`); activeWinIdArg = ventana activa del workspace activo
  // (`active_window_id` de workspaces: la única fuente fiable durante el
  // picking, ver activeWindowIdFromJson).
  function computeWindows(json: string, outX: int, outY: int, activeWs: int, viewWArg: double, activeWinIdArg: int): void {
    var arr;
    try {
      arr = JSON.parse(json);
    } catch (err) {
      return;
    }
    if (arr == null || !Array.isArray(arr))
      return;

    // Respaldo si no hay workspace activo directo: el de la ventana
    // enfocada (si hay foco de teclado en alguna del workspace visible).
    if (activeWs < 0) {
      for (var f = 0; f < arr.length; f++) {
        var wf = arr[f];
        if (wf.is_focused === true && wf.workspace_id !== undefined && wf.workspace_id !== null) {
          activeWs = wf.workspace_id;
          break;
        }
      }
    }
    if (activeWs < 0) {
      root.openWindows = [];
      return;
    }

    // Windows del workspace activo con layout (tiled; sin flotantes).
    var cols = [];
    for (var b = 0; b < arr.length; b++) {
      var w = arr[b];
      if (w.workspace_id !== activeWs)
        continue;
      if (w.is_floating === true)
        // flotante: NO tiene columna (pos_in_scrolling_layout = null) y
        // caería en la columna 1 tapando ventanas tiled. Omitida (v1).
        continue;
      if (w.layout == null)
        // sin geometría fiable
        continue;
      var pos = w.layout.pos_in_scrolling_layout || [1, 1];
      var size = w.layout.tile_size || [100, 100];
      var col = Math.round(pos[0]);
      var row = Math.round(pos[1]);
      if (cols[col] === undefined)
        cols[col] = [];
      cols[col].push({
        row: row,
        wid: size[0],
        hei: size[1],
        id: w.id,
        title: w.title || ""
      });
    }

    // Columnas ordenadas y posiciones NATURALES (base 0, gap entre columnas).
    var colKeys = Object.keys(cols).map(k => parseInt(k, 10)).sort((x, y) => x - y);
    var colX = [];
    var colW = [];
    var colRows = [];
    var cursor = 0;
    for (var c = 0; c < colKeys.length; c++) {
      var list = cols[colKeys[c]];
      list.sort((a, b) => a.row - b.row);

      // Ancho de columna = el mayor ancho de tile de sus ventanas.
      var cw = 0;
      for (var ww = 0; ww < list.length; ww++)
        cw = Math.max(cw, list[ww].wid);

      colX.push(cursor);
      colW.push(cw);
      colRows.push(list);
      cursor += cw + root.winGap;
    }

    // Modelo de vista = snaps de reposo de niri (scrolling.rs:
    // `snapping_points` en view_offset_gesture_end). niri NO deja la
    // columna activa siempre alineada a la izquierda con su padding:
    // publica el left-snap de la columna 1, el right-snap de la última y
    // los left/right snaps de las columnas intermedias SOLO si quedan
    // estrictamente entre ambos, y la vista se asienta en el snap más
    // cercano al punto proyectado del gesto (scrolling.rs:3435). El picker
    // no ve ese proyectado, así que replica la lista y elige el snap
    // publicado de la columna activa; si esa columna publica dos snaps
    // (posible solo en intermedias), el más cercano a la última vista
    // conocida (`_lastViewPos`): la elección de "menos movimiento" que en
    // la práctica hace niri.
    // Para el layout del usuario (1900/945/945, viewW 1920) los snaps son
    // -10 (chrome), 945 (terminal a la derecha) y 1900 (terminal a la
    // izquierda, Thunar a la derecha) — este último es el que se ve al
    // llegar al final con el swipe, NO colX(activa)-pad (2855, que niri
    // nunca usa como reposo). Por eso el clic bajo el cursor apuntaba a
    // Thunar aunque el ratón estuviera sobre la terminal.
    // on-screen_x(i) = colX(i) - viewPos (columns_with_render_positions).
    //
    // Columna activa = la de la VENTANA ACTIVA del workspace (active_window_id,
    // derivado en vivo de active_column_idx: es lo que mueve el snap del
    // swipe). windows[].is_focused NO sirve durante el picking: el island
    // (capa Exclusive) retiene el foco de teclado y niri no marca ninguna
    // ventana como focusable (se usa solo como respaldo fuera del picking).
    var activeCol = null;
    var activeWinId = activeWinIdArg;
    if (activeWinId < 0) {
      for (var s = 0; s < arr.length; s++) {
        var af = arr[s];
        if (af.is_focused === true && af.workspace_id === activeWs && af.is_floating !== true) {
          activeWinId = af.id;
          break;
        }
      }
    }
    if (activeWinId >= 0) {
      for (var s2 = 0; s2 < arr.length; s2++) {
        var aw = arr[s2];
        if (aw.id !== activeWinId || aw.workspace_id !== activeWs)
          continue;
        if (aw.layout && aw.layout.pos_in_scrolling_layout) {
          var aCol = Math.round(aw.layout.pos_in_scrolling_layout[0]);
          for (var kk = 0; kk < colKeys.length; kk++) {
            if (colKeys[kk] === aCol) {
              activeCol = kk;
              break;
            }
          }
        }
        break;
      }
    }
    var viewW = viewWArg > 0 ? viewWArg : 1920;
    var viewPos = -root.winLeftX; // sin activa: columna 1 con su gap
    if (activeCol !== null) {
      // Replica de snapping_points (scrolling.rs, sin centrado y sin
      // struts: working_area = vista completa, left/right_strut = 0):
      //   leftmost  = left snap de la col 1   = colX[0]      - pad[0]
      //   rightmost = right snap de la última = colX[ult] + colW[ult] + pad[ult] - viewW
      // Cada columna aporta su left (colX - pad) y right
      // (colX + colW + pad - viewW) SOLO si están estrictamente entre
      // leftmost y rightmost; la primera y la última entran siempre.
      var nc = colKeys.length;
      var padS = [];
      for (var sc = 0; sc < nc; sc++) {
        var pS = (viewW - colW[sc]) / 2;
        if (pS < 0)
          pS = 0;
        if (pS > root.winGap)
          pS = root.winGap;
        padS.push(pS);
      }
      var leftmost = colX[0] - padS[0];
      var rightmost = colX[nc - 1] + colW[nc - 1] + padS[nc - 1] - viewW;
      var snapsPos = [leftmost];
      var snapsCol = [0];
      for (var sc2 = 0; sc2 < nc; sc2++) {
        var L2 = colX[sc2] - padS[sc2];
        if (leftmost < L2 && L2 < rightmost) {
          snapsPos.push(L2);
          snapsCol.push(sc2);
        }
        var R2 = colX[sc2] + colW[sc2] + padS[sc2] - viewW;
        if (leftmost < R2 && R2 < rightmost) {
          snapsPos.push(R2);
          snapsCol.push(sc2);
        }
      }
      snapsPos.push(rightmost);
      snapsCol.push(nc - 1);
      // Snap(s) publicado(s) de la columna activa; con dos, continuidad.
      var bestPos = null;
      var bestDist = Infinity;
      var prev = root._lastViewPos;
      for (var sc3 = 0; sc3 < snapsPos.length; sc3++) {
        if (snapsCol[sc3] !== activeCol)
          continue;
        var d3 = Math.abs(snapsPos[sc3] - prev);
        if (d3 < bestDist) {
          bestDist = d3;
          bestPos = snapsPos[sc3];
        }
      }
      if (bestPos !== null)
        viewPos = bestPos;
      else
        viewPos = colX[activeCol] - padS[activeCol]; // sin snap propio: izquierda
    }
    root._lastViewPos = viewPos;

    // Resultados en orden de render de niri (columna activa, luego las de
    // su izquierda, luego las de su derecha): el primer acierto del
    // hit-test coincide con window_under() de niri (qué ventana está
    // realmente bajo el cursor, incluso con columnas solapadas).
    var order = [];
    if (activeCol !== null) {
      order.push(activeCol);
      for (var li = activeCol - 1; li >= 0; li--)
        order.push(li);
      for (var ri = activeCol + 1; ri < colKeys.length; ri++)
        order.push(ri);
    } else {
      for (var oi = 0; oi < colKeys.length; oi++)
        order.push(oi);
    }

    var result = [];
    for (var oo = 0; oo < order.length; oo++) {
      var ci = order[oo];
      var rows = colRows[ci];
      var yCursor = root.winTopY;
      for (var rI = 0; rI < rows.length; rI++) {
        var it = rows[rI];
        result.push({
          id: it.id,
          title: it.title,
          x: Math.round(colX[ci] - viewPos) + outX,
          y: yCursor + outY,
          w: it.wid,
          h: it.hei
        });
        yCursor += it.hei + root.winGap;
      }
    }

    root.openWindows = result;
    // Re-destacar con la geometría recién calculada y la última posición
    // del cursor: si el swipe (3 dedos) desplazó la vista del workspace (o
    // cambió el layout) la ventana bajo el cursor quieto puede ser otra;
    // applyHover la resuelve y refresca el rect (y limpia si desapareció).
    root.applyHover(root._lastGx, root._lastGy);
  }

  // Captura de la ventana elegida (screenshot-window-id.sh: anillo + PNG +
  // portapapeles + banner). Se lanza con margen para ocultar el overlay.
  Timer {
    id: pickLaunch
    interval: 250
    onTriggered: {
      // Los tres valores se copian a variables locales ANTES de limpiar
      // los internos: el script de captura usa el id, y leer `root._pickId`
      // después de ponerlo a -1 mandaría un "-1" y el script no encontraría
      // ninguna ventana.
      var id = root._pickId;
      var title = root._pickTitle || "";
      // El rectángulo, en cambio, se copian sus NÚMEROS y no el rectángulo:
      // en QML `rect` es un tipo de valor COMPARTIDO, no copiado (medido:
      // `var r = unaPropiedadRect` y luego `propiedadRect = Qt.rect(0,0,0,0)`
      // deja a `r` en 0,0 0x0). Con `var r = root._pickRect` el grabador se
      // llevaba siempre un 0x0, `_geomStr` lo pasaba a «0,0 2x2» y
      // wf-recorder moría con el 255 al no poder codificar eso. Los `int` sí
      // se copian, que es justo lo que hace falta aquí.
      var rx = root._pickRect.x;
      var ry = root._pickRect.y;
      var rw = root._pickRect.width;
      var rh = root._pickRect.height;
      var rec = root.target === "rec";
      // Acotado a la pantalla antes de grabarla: el motivo, larguísimo, está
      // en clampToOutput. La vigilancia en cambio recibe el rectángulo SIN
      // acotar, porque lo que se compara es la ventana de niri contra la que
      // se eligió, no el recorte.
      var c = root.clampToOutput(rx, ry, rw, rh);
      root._pickId = -1;
      root._pickTitle = "";
      root._pickRect = Qt.rect(0, 0, 0, 0);
      // Grabador: la geometría global congelada, acotada a la pantalla. Se
      // vuelve a "shot" antes de llamar, por el mismo motivo que en
      // launchRegion.
      if (rec) {
        root.target = "shot";
        Record.startWindow(c.x, c.y, c.w, c.h, c.clipped, id);
        // Vigilancia, y solo si de verdad hay una ventana detrás: sin id
        // no hay con qué compararla y no se puede avisar de nada. Tampoco
        // cuando Record ha cogido el camino nativo: niri graba la ventana y
        // la SIGUE, así que «se ha movido» no rompe el vídeo y avisar sería
        // mentira (ver Record.startWindow y noteWindowMoved).
        if (id >= 0 && !Record._native)
          root.watchWindow(id, rx, ry, rw, rh);
        return;
      }
      Quickshell.execDetached(["sh", Quickshell.shellPath("scripts/screenshot-window-id.sh"), String(id), title, root.shotDir, root.clipFlag]);
    }
  }
}
