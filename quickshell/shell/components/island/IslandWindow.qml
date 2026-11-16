import QtQuick
import Quickshell
import Quickshell.Wayland

import qs.components.island
import qs.services

// Ventana del island por pantalla.
//  - La banda reserva el espacio del pill en el compositor (exclusiveZone):
//    las ventanas no se superponen con él.
//  - Con la AUTO-OCULTACIÓN (`Settings.islandAutoHide`) la banda NO se
//    reserva: el pill se esconde hacia arriba y vuelve al pasar el ratón por su
//    franja. Como el hueco queda libre, las ventanas usan todo el alto y el
//    pill, al salir, se superpone a lo que haya debajo.
//  - La ventana es más alta que la banda reservada para que, al expandirse,
//    el island crezca hacia abajo (estilo macOS) sobre las ventanas.
//  - Al Lanzar el LAUNCHER se suelta la banda (exclusiveZone 0): el vuelo de
//    las mitades y el panel ocurren sobre la pantalla completa, con las
//    ventanas usando todo el alto (más realista); al cerrar se recupera con
//    un pequeño retardo para no pisar la animación inversa (dropZone abajo).
//  - El `mask` limita la zona clicable a la silueta del island: el resto de la
//    ventana (transparente) deja pasar los clics a las ventanas de debajo.
Scope {
  id: root

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: window
      required property var modelData
      screen: modelData

      color: "transparent"

      anchors {
        top: true
        left: true
        right: true
      }

      // La ventana cubre la pantalla completa: el island vive arriba (pill,
      // OSD, menús, selector de fondos) y el lanzador baja al centro inferior.
      // El resto de la zona es transparente y, gracias al `mask`, solo la
      // silueta del island recibe clics (ver abajo).
      implicitHeight: modelData.height

      // Banda reservada: solo el estado colapsado (pill, "su hueco"). El
      // rebasar de la ventana por debajo es overlay momentáneo: el island
      // expandido sale por encima de las ventanas, sin empujarlas.
      //
      // AL ABRIR EL LAUNCHER se suelta la banda (zone→0): el island vuela
      // al borde inferior y el panel crece sobre la pantalla completa, con
      // las ventanas usando todo el alto (más realista). Como niri reordena
      // al instante cada cambio de exclusiveZone, `zone` se ANIMA por pasos
      // pequeños (openZone/closeZone): las ventanas se estiran/encogen con
      // easing en vez de a saltos. Al cerrar, un pequeño retardo y una
      // animación más lenta hacen que el encogido acompañe al pill de vuelta.
      //
      // La banda se suelta también con `occluded` (más abajo), por el mismo
      // motivo: una ventana a pantalla completa no respeta la zona, pero al
      // salir de ella las ventanas de abajo tienen que recuperar su sitio.
      // ── Estilo EXTENDIDO ──────────────────────────────────────────────────
      // `shellStyle` escoge entre la píldora flotante de siempre ("island") y
      // una barra a todo el ancho ("extended"). La barra NO es otra ventana ni
      // otro motor: se dibuja dentro de esta misma capa, por detrás del island,
      // y el island sigue siendo el que lleva la hora (centrada y sin cápsula)
      // y las burbujas (en los extremos). Al abrir una superficie que hace
      // morph, la barra se retira y el island recupera su forma de siempre.
      readonly property bool wide: Settings.wideBar
      readonly property bool convex: Settings.convexBar
  readonly property bool compact: Settings.shellStyle === "compact"
      // Margen superior EFECTIVO: en notch la píldora se pega al borde superior
      // (y = 0) y el ajuste `islandTopMargin` no se aplica; en isla se usa el
      // ajuste de siempre. Toda la geometría vertical (franjas, shift de
      // ocultado, posición de la isla) sale por aquí para no repetir la ternaria
      // en cada sitio: con la isla clásica el margen ES el ajuste y con notch no.
      // Es la misma fuente que la del resto de la geometría de la barra
      // extendida (BarMetrics.top), que tampoco aplica el ajuste en notch.
      readonly property real topMargin: BarMetrics.top
      // Popovers, modales y toasts solo se dibujan en la salida ACTIVA. Todas
      // las pantallas tienen barra, pero la capa flotante no se duplica.
      readonly property bool onActiveOutput: BarLayout.activeOutput === modelData.name
      // Las medidas salen de BarMetrics: la misma fuente que ExtendedBar,
      // ExtendedSurfaces y PanelCatcher. Si cada uno las calculara a mano, la
      // silueta dibujada y la clicable acabarían separándose.
      readonly property int barSideMargin: BarMetrics.sideMargin
      readonly property real barX: BarMetrics.barX(window.width)
      readonly property real barY: BarMetrics.barY()
      readonly property real barWidth: BarMetrics.barWidth(window.width)
      readonly property real barHeight: BarMetrics.height

      readonly property int pillZone: window.autoHide
        ? 0
        : window.topMargin
          + (window.wide ? window.barHeight : Settings.surfaceSizes.collapsed.height)
          + Settings.islandBottomMargin
      property int zone: pillZone
      exclusionMode: ExclusionMode.Normal
      exclusiveZone: window.zone
      NumberAnimation {
        id: zoneAnim
        target: window
        property: "zone"
        easing.type: Easing.OutCubic
      }
      Connections {
        target: Launcher
        function onMenuActiveChanged(): void {
          // En extendido el lanzador es un modal centrado: la barra no se
          // mueve y la banda reservada se queda como está.
          if (window.wide) return
          if (Launcher.menuActive || window.occluded) {
            restoreZone.stop()
            window.openZone()
          } else {
            restoreZone.restart()
          }
        }
      }
      // La banda reservada también se suelta al ocultarse. Una ventana a
      // pantalla completa no la respeta, pero al salir de ella las ventanas
      // de abajo tienen que recuperar su sitio YA, sin esperar a que la
      // shell termine de entrar (si no, se ve cómo se encogen con la shell
      // todavía en el aire).
      onOccludedChanged: {
        if (window.occluded) {
          restoreZone.stop()
          window.openZone()
        } else {
          window.closeZone()
        }
      }
      // La banda depende también de la auto-ocultación (`pillZone` es 0 con el
      // ajuste puesto): al encenderla o apagarla hay que re-aplicarla. `zone`
      // deja de ser un binding en cuanto lo anima `zoneAnim`, así que no se
      // entera solo del cambio.
      onPillZoneChanged: {
        if (window.occluded || (!window.wide && Launcher.menuActive))
          window.openZone()
        else window.closeZone()
      }
      // Soltar la banda: rápido (260 ms), sincronizado con el vuelo del
      // island hacia el borde inferior.
      function openZone(): void {
        zoneAnim.stop()
        zoneAnim.duration = 260
        zoneAnim.from = window.zone
        zoneAnim.to = 0
        zoneAnim.start()
      }
      Timer {
        id: restoreZone
        interval: 200   // deja que el panel empiece a recogerse
        onTriggered: window.closeZone()
      }
      // Recuperarla más lento (340 ms): el encogido de las ventanas acompaña
      // al pill subiendo de vuelta. Si se reabre a mitad, openZone() corta
      // la animación y parte del valor actual (suave en ambos sentidos).
      function closeZone(): void {
        zoneAnim.stop()
        zoneAnim.duration = 340
        zoneAnim.from = window.zone
        zoneAnim.to = window.pillZone
        zoneAnim.start()
      }

      // ── Pantalla completa: niri corta la capa de golpe ──────────────────
      // Cuando una ventana entra a pantalla completa, niri DESMONTA la capa
      // del island en el mismo fotograma: no avisa y no hay ningún "va a
      // pasar" al que uno pueda agarrarse. Verificado con capturas: al entrar,
      // el fotograma siguiente al cambio ya es idéntico byte a byte a la
      // pantalla completa sin shell, por muy larga que se haga la animación
      // de salida.
      //
      // O sea: la SALIDA (deslizarse hacia arriba) no se puede ver nunca
      // mientras el motivo sea la pantalla completa, porque no es la shell
      // la que se retira, es el compositor. La ENTRADA sí se ve, y es la que
      // se ha animado: al salir de pantalla completa la shell baja desde
      // arriba en vez de aparecer de golpe en su sitio.
      //
      // Auto-ocultarse por su cuenta (lo que hace falta para que se viera
      // también la subida) es otro invento: niri la taparía igual. Si algún
      // día se quiere, tiene que ser por un motivo que niri NO sepa (por
      // ejemplo un auto-ocultado por inactividad), no por pantalla completa.
      //
      // No se oculta con el lanzador abierto (es una pantalla completa de la
      // shell: el usuario está interactuando, y el island está en el borde
      // INFERIOR, así que subirlo hacia arriba sería un viaje absurdo), ni
      // en modo captura (el selector vive en esta misma capa).
      readonly property bool covered: Fullscreen.covers(modelData.name)
        && !island.launcher
        && !Screenshot.menuOpen
        && !Screenshot.selecting
        && !Screenshot.picking

      // Con auto-ocultación, la isla SE SUBE A LA CAPA OVERLAY mientras una
      // ventana cubre la pantalla, en vez de esconderse. Hace falta porque el
      // criterio de `covers` es geométrico y no distingue «pantalla completa» de
      // «maximizada hasta los bordes» (`maximize-window-to-edges`, Mod+F): en
      // las dos niri deja la capa Top por debajo, y con la isla en Top el borde
      // superior queda sin pill. Overlay queda por encima de las dos, y la franja
      // de revelado sigue recibiendo el puntero. Sin auto-ocultación la isla no
      // se ve sobre la ventana, así que se conserva el comportamiento de siempre.
      // Vale también para la barra extendida: su franja de revelado es la barra
      // entera, y la barra sube por encima de la ventana igual que la isla.
      readonly property bool coverPeek: covered && Settings.islandOverCover
      readonly property bool raisedOverCover: coverPeek
      // Auto-ocultación efectiva. Con una ventana que cubre la pantalla y la
      // opción de superponerse puesta, la isla se comporta como con «Ocultar
      // sola» (escondida, y sale al acercar el ratón al borde) aunque esa opción
      // esté apagada. Sin cobertura, es solo la opción de siempre.
      readonly property bool autoHide: Settings.islandAutoHide || window.coverPeek

      readonly property bool occluded: covered && !raisedOverCover

      // La burbuja de estado (wi‑fi + batería) y la burbuja de medios
      // (música/vídeo) se ocultan SOLO con el lanzador de aplicaciones
      // (que traslada el island al borde inferior y no deja sitio útil
      // arriba). En todos los demás estados del island (OSD, banner de
      // notificación, vista hoy, menús, selector de fondos…) se quedan
      // ahí, deslizándose junto al pill mientras crece: el x de cada
      // burbuja ancla su borde al del island (derecha con +8, izquierda
      // con −8) y lo sigue en vivo, sin saltar a ninguna esquina.
      // La fila es de dos: estado a la derecha y medios a la izquierda del
      // pill, cada una anclando su borde al island. El indicador de espacios
      // ya no es una burbuja: vive dentro del propio pill como un aviso
      // transitorio al cambiar de workspace (ver Island.qml). El grabador y el
      // temporizador tampoco aportan burbuja (su cuenta es una cara del pill),
      // así que no hay más que recolocar cuando una nace o muere.
      // En la barra extendida las dos burbujas NO existen: su sitio lo ocupan
      // los módulos de la barra (BarStatus) y el panel de medios de
      // ExtendedSurfaces. Se apagan enteras en vez de dejarlas escondidas para
      // que no capturen clics ni puedan abrir un panel por su cuenta.
      readonly property bool bubbleVisible: !window.wide && !island.launcher

      // Visibilidad de cada burbuja según SU ajuste (Settings.island*Bubbles):
      //   "auto"   la de estado, con red o batería; la de medios, con reproductor
      //   "always" siempre
      //   "hover"  solo con el ratón sobre el pill o sobre la propia burbuja
      // El panel abierto manda por encima del modo —`bubble.expanded` va en el
      // `visible` de abajo—: si la burbuja está desplegada se queda aunque el
      // ratón se haya ido, que si no el panel se cerraría solo al ir a pulsarlo.
      //
      // En "hover" el pulso CRUDO no basta, y es el detalle que hacía el amago
      // de recogerse: entre el pill y la burbuja ya desplegada quedan ~8 px de
      // aire que no cubre ni la máscara de entrada del pill ni la de la burbuja
      // (ver `mask`), así que al ir hacia ella —que es justo lo que se hace
      // para pulsarla— el pulso cae a falso durante un fotograma y `reveal`
      // arranca hacia 0 antes de volver a 1: se ve un tirón aunque no llegue a
      // cerrarse. Por eso el "sí" del hover se RETIENE (`*Latch`) unos ms tras
      // perderlo: la franja de 8 px se cruza sin que `reveal` se entere, y solo
      // se recoge de verdad cuando el puntero abandona del todo. La retención
      // nace en falso y solo la enciende el hover real (nunca un modo distinto).
      // `hotHover` entra aquí porque la franja está por encima del pill (ver
      // `hotZone`): en los primeros 20 px el hover lo tiene ella, no la isla.
      // Sin esto, pasar el ratón por el borde superior no descubriría las
      // burbujas en modo «hover».
      readonly property bool statusHovered: island.pointerOver || hotHover.hovered
        || bubble.hovered || (wideBar.item ? wideBar.item.hovered : false)
      readonly property bool mediaHovered: island.pointerOver || hotHover.hovered
        || mediaBubble.hovered || (wideBar.item ? wideBar.item.hovered : false)
      property bool statusLatch: false
      property bool mediaLatch: false
      Timer {
        id: statusLeave
        // Lo justo para cruzar 8 px de aire a velocidad normal; más largo se
        // notaría como pereza al retirar el ratón de verdad.
        interval: 300
        onTriggered: window.statusLatch = false
      }
      Timer {
        id: mediaLeave
        interval: 300
        onTriggered: window.mediaLatch = false
      }
      onStatusHoveredChanged: {
        if (statusHovered) { statusLeave.stop(); window.statusLatch = true }
        else statusLeave.restart()
      }
      onMediaHoveredChanged: {
        if (mediaHovered) { mediaLeave.stop(); window.mediaLatch = true }
        else mediaLeave.restart()
      }
      readonly property bool statusShown: {
        if (Settings.islandStatusBubbles === "always") return true
        if (Settings.islandStatusBubbles === "hover") return statusHovered || statusLatch
        return Battery.present || Network.networkActive
      }
      readonly property bool mediaShown: {
        if (Settings.islandMediaBubbles === "always") return true
        if (Settings.islandMediaBubbles === "hover") return mediaHovered || mediaLatch
        return Media.available
      }

      // Solo el island (y la burbuja cuando es visible) reciben clics; la franja
      // transparente alrededor deja pasar los eventos a las ventanas de debajo.
      // Cuando la burbuja se oculta (morph del island) el hijo replica el pill
      // (unión idéntica) y no queda ninguna zona invisible capturando clics.
      // La burbuja expandida (panel de ajustes / reproductor) es su propia
      // silueta clicable.
      //
      // MODO CAPTURA: la región de entrada se extiende a TODA la ventana. Esta
      // ventana ya cubre la pantalla completa (incluida la franja del pill), así
      // que con la máscara completa el arrastre de la selección funciona sobre
      // cualquier punto. Fuera del modo vuelve a la silueta normal (item: island
      // = no-op). No se toca la zona exclusiva (las apps no se mueven: WYSIWYG
      // exacto entre lo que ves al seleccionar y la imagen capturada).
      //
      // MODO PICKING (ventana con clic): el PICKER es de la shell (sin el grab
      // de niri): necesita el mousemove sobre TODA la pantalla para destacar la
      // ventana bajo el cursor, así que también extiende la máscara. Un clic
      // sobre una ventana la captura (screenshot-window-id.sh); sobre el fondo,
      // cancela. La geometría de las ventanas la da `niri msg --json windows`.
      //
      // ── Máscara de entrada ────────────────────────────────────────────────
      // Todas las referencias son FIJAS: cada pieza tiene su propio ítem
      // (`pillHit`, `barHit`, `statusHit`, `mediaHit`, `surfaceHit`,
      // `toastHit`, `dimHit`, `captureHit`) y lo único que cambia es su
      // GEOMETRÍA (0×0 cuando la pieza no está). Alternar el `item` de una
      // Region según el estilo o el estado dejaba la máscara vacía hasta el
      // siguiente cambio de geometría: Quickshell no re-notifica a niri cuando
      // cambia la REFERENCIA (ver también el bloque de `occluded`).
      //
      // La máscara es la UNIÓN de lo clicable. Lo que no está en ella pasa al
      // escritorio. En los modales el `dimHit` cubre la ventana entera para que
      // el atenuado (y la barra debajo) cierren al pulsar; en los popovers solo
      // entran la barra, la tarjeta y los toasts, y el resto lo captura
      // PanelCatcher para el «clic fuera».
      mask: Region {
        width: 0
        height: 0
        // La franja de la auto-ocultación entra SIEMPRE en la máscara: con el
        // pill escondido es la única que recibe el ratón, y apagada es un pelo
        // por encima del pill, dentro de la banda reservada (no hay ventana
        // detrás a la que robar el clic).
        Region {
          item: hotZone
        }
        Region {
          item: dragZone
        }
        // Isla (pill, OSD, banner y sus morphs) en el estilo isla. En la barra
        // extendida su geometría es 0×0 porque la isla está apagada.
        Region {
          item: pillHit
        }
        // Barra extendida persistente.
        Region {
          item: barHit
        }
        // Burbujas satélite de la isla. Su geometría vale 0×0 cuando no están.
        Region {
          item: statusHit
        }
        Region {
          item: mediaHit
        }
        // Capa extendida: tarjeta de la superficie abierta, toasts y atenuado
        // del modal. Solo tienen geometría en la salida activa.
        Region {
          item: surfaceHit
        }
        Region {
          item: toastHit
        }
        Region {
          item: dimHit
        }
        // Modo captura: toda la ventana (arrastre y picking).
        Region {
          item: captureHit
        }
      }

      // ── Blur del cristal ──────────────────────────────────────────────────
      // niri implementa ext-background-effect-v1 desde 26.04, así que la
      // ventana puede pedir blur SÓLO donde está la isla. La capa ocupa la
      // pantalla entera (para poder morphar y capturar clics), y pedir blur
      // para toda la superficie difuminaría el escritorio completo: por eso
      // la región se compone de las mismas siluetas que la máscara.
      //
      // El protocolo sólo entiende rectángulos: Quickshell aproxima las
      // esquinas redondeadas con rectángulos pequeños, así que cada silueta se
      // pide con su radio y el blur sigue el filo sin asomar por las esquinas.
      // Las burbujas son círculos exactos y se piden como elipse.
      // Con la auto-ocultación, el blur solo se pide mientras la isla está a la
      // vista: escondida, sus piezas siguen con la geometría de antes y el cristal
      // quedaba flotando en medio de la pantalla sin el pill.
      // Y solo cuando la capa ya está en su sitio (`autoOffset` a 0): si el
      // desenfoque se pide en cuanto cambia `autoHideShown`, aparece antes que
      // la píldora, porque la región se calcula con la geometría oculta.
      // El desenfoque ya no lo pone el compositor: lo lleva cada pieza dentro
      // (ver Island, `wallPane`), así que se transforma con ella.
      BackgroundEffect.blurRegion: Settings.glass && Settings.glassBlur && window.autoHideShown && (pillHit.width > 0 || barHit.width > 0) ? glassBlur : null


      Region {
        id: glassBlur
        width: 0
        height: 0

        // Píldora, barra y tarjetas: rectángulos con las esquinas REDONDEADAS
        // (`radius` de Region). Antes se pedía una cruz interior porque el
        // protocolo no tenía esquinas; Quickshell las aproxima con rectángulos,
        // así que el blur llega hasta el filo curvo y no deja esquinas sin
        // difuminar, que se leían como cuadros oscuros.
        Region { item: pillHit; radius: glassBlur.pillRadius }
        Region { item: barHit; radius: glassBlur.barRadius }

        // Burbujas: círculo exacto.
        // Disco en reposo = elipse exacta; panel expandido = rectángulo con su
        // radio. Antes era siempre elipse, y el panel expandido se difuminaba
        // en forma de óvalo dentro de su propia silueta.
        // Burbujas: disco exacto en reposo; panel expandido, rectángulo con su radio.
        Region { item: statusDisc; shape: RegionShape.Ellipse }
        Region { item: statusPanel; radius: statusPanel.r }
        Region { item: mediaDisc; shape: RegionShape.Ellipse }
        Region { item: mediaPanel; radius: mediaPanel.r }

        // Tarjetas de la capa extendida y toasts.
        Region { item: surfaceHit; radius: glassBlur.cardRadius }
        Region { item: toastHit; radius: glassBlur.cardRadius }

        // Radio efectivo de cada silueta, acotado a media altura para que una
        // píldora baja o una tarjeta estrecha no generen anchos negativos.
        // El radio de la píldora es el de la cápsula ACTUAL: en reposo es
        // `islandRadius`, pero expandida (selector de fondos, ajustes rápidos…)
        // pasa a `islandNotifRadius`. Con el radio fijo, el blur se salía por
        // las esquinas de la silueta.
        readonly property real pillRadius: Math.min(island.capsuleRadius,
          pillHit.height / 2)
        readonly property real barRadius: Math.min(Settings.islandRadius,
          barHit.height / 2)
        // Mismo radio que el dibujo de las tarjetas (ExtendedSurfaces).
        readonly property real cardRadius: Math.min(BarMetrics.cardRadius,
          Math.min(surfaceHit.width, surfaceHit.height) / 2)
      }

      // Capa explícita Top (default de Quickshell, aquí documentado): los overlays
      // de captura y los catchers viven en WlrLayer.Overlay, por encima.
      WlrLayershell.layer: window.raisedOverCover ? WlrLayer.Overlay : WlrLayer.Top

      // Foco de teclado SOLO mientras el selector de fondos, el lanzador de
      // aplicaciones, el panel de ajustes o el MODO CAPTURA estén activos:
      // keyboardFocus = Exclusive concede el teclado en cuanto se abren (niri
      // prioriza las capas exclusive automáticamente, sin necesidad de clic);
      // cerrados = None lo devuelve al resto de ventanas. No se usa
      // `focusable` porque ese solo llega a OnDemand (el teclado se daría con
      // el primer clic dentro del panel).
      WlrLayershell.keyboardFocus: Power.menuActive || Wallpapers.menuActive || Launcher.menuActive || Clipboard.menuActive || Emoji.menuActive || Calculator.menuActive || Panel.expanded || Today.active || Media.expanded || Chrono.configOpen || Chrono.expanded || Record.menuOpen || Record.expanded || Screenshot.menuOpen || Screenshot.selecting || Screenshot.picking || SystemUsage.isOpen || Keybinds.isOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      // ── Auto-ocultar la píldora ──────────────────────────────────────────
      // Con `islandAutoHide` puesta, el pill se esconde hacia arriba y vuelve
      // al acercar el ratón a su franja (`hotZone`). La franja es lo único que
      // sigue escuchando cuando está escondido —y por eso entra en la
      // `mask`—: va del borde de arriba a unos píxeles DENTRO del pill, para
      // que el paso de la franja al pill ya desplegado no tenga hueco muerto
      // (el mismo mal de los 8 px de las burbujas, ver `statusHovered`).
      //
      // El pill NO se esconde mientras está «en uso» (`pillBusy`): una
      // superficie abierta, el OSD, el banner, un toast de la barra o la captura
      // mandan sobre el ajuste. Si no, se escondería con el panel abierto y no
      // se podría ni pulsar. Las burbujas también cuentan (con su retención),
      // que son el camino natural hacia ellas mientras el pill está a la vista.
      //
      // OJO — `Surfaces.active` cae al INSTANTE al llamar a `close()`, pero el
      // morph de vuelta tarda (el lanzador vuela ~1,1 s). Si solo se mirara la
      // superficie abierta, la pill empezaría a esconderse nada más cerrar y se
      // llevaría por delante media animación (las mitades subían y se perdían
      // por arriba sin llegar a reunirse). Por eso hay dos condiciones más:
      readonly property bool pillBusy: Surfaces.active !== "" || island.osd
        || BarLayout.toastKind !== ""
      //  - `islandAtRest` mira la GEOMETRÍA: mientras la pill tenga forma de
      //    superficie, o le queden mitades o panel por recoger, no se esconde.
      //    Así no hay que adivinar cuánto dura cada morph. El lanzador es justo
      //    el caso que lo necesita: sus mitades siguen volando cuando el island
      //    ya vuelve a medir 150×36.
      readonly property bool islandAtRest: !island.panelOpen && !island.descend
        && island.splitOffset < 0.01 && island.splitOpacity < 0.01
        && Math.abs(island.width - island.pillWidth) < 0.5
        && Math.abs(island.height - Settings.surfaceSizes.collapsed.height) < 0.5
      //    `pillHold` cubre lo que la geometría NO ve: la contracción de una
      //    BURBUJA (panel de ajustes / medios), que vive fuera del island. Un
      //    margen corto desde que se cierra la superficie basta.
      property bool pillHold: false
      onPillBusyChanged: {
        if (pillBusy) {
          holdTimer.stop()
          pillHold = true
        } else {
          holdTimer.restart()
        }
      }
      Timer {
        id: holdTimer
        // Margen tras el cierre: cubre la contracción de la burbuja (~340 ms).
        interval: 460
        onTriggered: window.pillHold = false
      }
      // La barra extendida es PERSISTENTE: solo la retiran la captura y el
      // bloqueo (la pantalla completa la aparta la capa entera, ver `occluded`,
      // y la auto-ocultación la desliza con `autoOffset`). Abrir un popover, un
      // modal o un toast NO la apaga; es el punto de anclaje de todos ellos.
      readonly property bool barShown: window.wide
        && !Screenshot.menuOpen && !Screenshot.selecting && !Screenshot.picking
        && !Lock.locked
      // Un arrastre de contenido (archivo, texto) que entra por arriba también
      // revela la isla: mientras dura, el puntero no llega a la franja de hover.
      property bool dragShown: false

      readonly property bool autoHideShown: !window.autoHide
        || pillBusy
        || dragShown
        || !window.islandAtRest
        || pillHold
        || hotHover.hovered
        || (wideBar.item ? wideBar.item.hovered : false)
        || statusHovered || statusLatch
        || mediaHovered || mediaLatch
      // Lo que sube la capa para que el pill salga ENTERO por arriba (alto del
      // pill + su margen + un pelo de aire).
      readonly property real autoHideSpan: window.topMargin
        + (window.wide ? window.barHeight : Settings.surfaceSizes.collapsed.height) + 2

      // Franja que revela el pill (o la barra entera en estilo extendido). No
      // cuelga de `shellLayer`: tiene que quedarse arriba, quieta, a esperar el
      // ratón mientras la capa se esconde.
      Rectangle {
        id: hotZone
        x: window.wide ? window.barX : island.x
        width: window.wide ? window.barWidth : island.width
        y: window.wide ? window.barY : 0
        // Hasta unos píxeles DENTRO del pill: solapa su borde superior y así no
        // queda franja muerta entre lo que revela y la propia píldora. En
        // extendido la franja cruza todo el ancho de la barra, pero se queda
        // baja: con la barra escondida, una franja del alto entero robaría los
        // clics de las ventanas que pasan por debajo.
        // Mínimo 20 px: con 9 px el borde superior de la pantalla quedaba justo en
        // el límite y, al pegar el ratón arriba, la franja no siempre lo recogía.
        // 20 px cubren además el asa entera del indicador.
        height: window.wide ? window.barHeight : Math.max(20, window.topMargin + 6)
        color: "transparent"
        visible: window.autoHide
        // ORDEN: la franja va por encima de la isla solo mientras hace falta
        // —escondida y durante el revelado— y vuelve a su sitio con la isla ya
        // asentada. No es un capricho: al revelarse, la píldora sube y se mete
        // debajo del puntero; si la franja queda debajo, Qt le pasa el hover a
        // la isla en mitad del recorrido y al asentarse se queda sin hover
        // ninguno hasta mover el ratón (la isla se escondía sola con el ratón
        // pegado arriba). En extendido no se toca: la barra tiene sus propios
        // hovers. Como la franja es un Item normal, los clics la atraviesan.
        z: window.wide || (window.autoHideShown && window.islandAtRest) ? 0 : 5
        HoverHandler { id: hotHover }

        // Indicador de la isla escondida: una agarradera corta y centrada sobre
        // el pill, pegada al borde de arriba. Se lee como el borde de la propia
        // píldora asomando: cápsula de 4 px con un filo de luz, sin halo ni
        // adornos. QUIETA: no respira mientras la isla está escondida (una
        // marca que late todo el rato llama más la atención que la isla).
        // La animación es la del gesto de abrir: al revelarse, la agarradera
        // se estira hacia arriba y se desvanece, como si se tirara de ella; al
        // esconderse la isla, vuelve a caer en su sitio.
        Item {
          id: revealHint
          x: island.x + island.width / 2 - width / 2 - hotZone.x
          y: 0
          width: 100
          height: 12

          // La subida va con el revelado (el pill tarda 240 ms en asentarse) y
          // la vuelta con el ocultado. Solo se mueve en estilo isla: en la
          // barra extendida no hay agarradera.
          property real lift: window.autoHideShown ? -10 : 0
          Behavior on lift {
            NumberAnimation {
              duration: window.autoHideShown ? 220 : 280
              easing.type: Easing.OutCubic
            }
          }
          // Tapada por una ventana (y sin superponerse, ver `raisedOverCover`)
          // la agarradera también se calla: la capa se aparta, pero esta marca
          // vive en la ventana y, sin esto, se quedaría dibujada encima.
          opacity: window.autoHideShown || window.wide || window.occluded ? 0 : 1
          visible: opacity > 0.01
          Behavior on opacity {
            NumberAnimation {
              duration: window.autoHideShown ? 220 : 280
              easing.type: Easing.OutCubic
            }
          }

          // La agarradera: una cápsula corta y gruesa, apoyada cerca del borde.
          Rectangle {
            id: grip
            anchors.horizontalCenter: parent.horizontalCenter
            y: 2 + revealHint.lift
            width: 88
            height: 4
            radius: 2
            color: Settings.accent
            opacity: 0.85

            // Filo de luz de 1 px: da volumen de cristal sin dibujar un halo.
            Rectangle {
              anchors.top: parent.top
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - 8
              height: 1
              radius: 0.5
              color: Qt.rgba(1, 1, 1, 0.32)
            }
          }
        }
      }

      // Zona de arrastre: ocupa la banda superior hasta el pill, y de ella solo
      // avisa de la entrada del arrastre (DropArea). No recoge clics.
      DropArea {
        id: dragZone
        x: hotZone.x
        y: 0
        width: hotZone.width
        height: window.topMargin + Settings.surfaceSizes.collapsed.height + 12
        visible: window.autoHide && !window.wide
        onEntered: (drag) => window.dragShown = true
        onExited: window.dragShown = false
        onDropped: window.dragShown = false
      }

      // ── CAPA DE LA SHELL (lo que se desliza al ocultarse) ───────────────
      // Agrupa el island y sus DOS burbujas satélite (estado y medios)
      // para poder mover la CAPA ENTERA de una sola vez
      // cuando una ventana se pone a pantalla completa (ver `occluded`):
      // entra desde arriba al salir de ella. Un contenedor en vez de animar
      // cuatro `y` sueltos porque las burbujas se anclan al island (su `x` va
      // en función de `island.x`/`island.width`) y su `y` lo sigue: si cada
      // una se desplazara por su cuenta habría que duplicar la lógica en las
      // cuatro y se desincronizarían al cambiar el alto del island.
      Item {
        id: shellLayer
        width: window.width
        height: window.height

        // Cuánto sube y cuánto se apaga. Se animan con NumberAnimation
        // explícitos (no con `Behavior`) porque salida y entrada NO
        // quieren el mismo easing: al esconderse conviene acelerar (se
        // va deprisa, se nota que se marcha) y al llegar, frenar (aterriza
        // en su sitio en vez de estrellarse).
        property real shift: 0
        property real fade: 1

        // Desplazamiento de la AUTO-OCULTACIÓN (0 = a la vista, −span =
        // escondido). Va SUMADO a `y` y aparte de `shift` para no pelearse con
        // las animaciones del ocultado por pantalla completa, que escriben
        // `shift`: cada uno tiene su propiedad y su animación.
        property real autoOffset: window.autoHideShown ? 0 : -window.autoHideSpan
        Behavior on autoOffset {
          // Salida LIMPIA y sin rebote: la píldora sube y frena justo en su
          // sitio. El rebote anterior hacía que la «puerta» del morph se
          // abriera antes de asentarse y la transición salía a trompicones.
          NumberAnimation {
            duration: window.autoHideShown ? 240 : 180
            easing.type: window.autoHideShown ? Easing.OutCubic : Easing.InCubic
          }
        }

        // `autoOffset` se anima SIEMPRE (Behavior), también al abrir una
        // superficie con la pill escondida: esta entra deslizándose y el morph
        // espera a que termine (la puerta `root.door` de Island.qml, que llevan
        // TODOS los estados de superficie/OSD/banner). Antes se saltaba el
        // offset de golpe para que el morph no pisara el revelado, pero eso
        // dejaba el «aparece» sin verse. Ahora la pill emerge entera y luego
        // ocurre la transformación.
        y: shift + autoOffset

        opacity: fade

        // 72 px es lo justo para que el pill (que vive en
        // `islandTopMargin`) desaparezca del todo con margen; con el
        // panel abierto o un menú, el resto se lo lleva el fundido.
        //
        // La ENTRADA es la que se ve de verdad (300 ms, sale acelerando
        // hacia su sitio desde arriba y frena). La salida está aquí
        // porque es el estado al que hay que volver, no porque se vea:
        // ver `occluded` para por qué niri la imposibilita.
        readonly property real hideShift: -(window.topMargin
          + Math.max(72, window.wide ? window.barHeight : 0) + 8)

        NumberAnimation {
          id: shiftOut
          target: shellLayer
          property: "shift"
          to: shellLayer.hideShift
          duration: 250
          easing.type: Easing.InCubic
        }
        NumberAnimation {
          id: shiftIn
          target: shellLayer
          property: "shift"
          to: 0
          duration: 300
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          id: fadeOut
          target: shellLayer
          property: "fade"
          to: 0
          duration: 250
          easing.type: Easing.InQuad
        }
        NumberAnimation {
          id: fadeIn
          target: shellLayer
          property: "fade"
          to: 1
          duration: 260
          easing.type: Easing.OutCubic
        }

        // Cortar la animación contraria en cada cambio es lo que deja
        // limpio el caso de alternar rápido (entrar y salir de pantalla
        // completa dos veces seguidas): sin el `stop()` la animación
        // vieja seguiría escribiendo `shift`/`fade` y la nueva pelearía
        // con ella.
        //
        // OJO: `hide()` casi nunca llega a verse (ver `occluded`: niri
        // desmonta la capa antes). Se queda igualmente porque es el
        // estado correcto al que hay que volver, y porque en el arranque
        // con fullscreen puesto el `Component.onCompleted` de abajo lo
        // aplica sin animar.
        function hide(): void {
          shiftIn.stop()
          fadeIn.stop()
          shiftOut.start()
          fadeOut.start()
        }
        function show(): void {
          shiftOut.stop()
          fadeOut.stop()
          shiftIn.start()
          fadeIn.start()
        }

        // `occluded` vive en la VENTANA, no en shellLayer, así que el
        // aviso de cambio llega por Connections. Un onOccludedChanged
        // aquí sería "Cannot assign to non-existent property": shellLayer
        // no tiene esa propiedad, y el error tumbaba la config entera.
        //
        // La animación de SALIDA dura exactamente 250 ms (igual que
        // window-open en niri) para que termine justo cuando la ventana
        // acaba de expandirse. Sin sincronizar, la shell desaparecía al
        // instante y quedaba un hueco mientras la ventana seguía creciendo.
        Connections {
          target: window
          function onOccludedChanged(): void {
            window.occluded ? shellLayer.hide() : shellLayer.show()
          }
        }

        // Si la shell arranca ya con un fullscreen puesto, este
        // `onOccludedChanged` no salta (no hubo cambio) y la shell
        // aparecería un frame en su sitio antes de esconderse. Se arranca
        // directamente en el estado final: fuera de la pantalla y sin pintar.
        Component.onCompleted: if (window.occluded) {
          shellLayer.shift = shellLayer.hideShift
          shellLayer.fade = 0
        }

        // ── Referencia de la barra extendida (solo para la máscara) ────────
        // Item FIJO que la Region de `mask` usa como `item`: su geometría se
        // enciende con `barShown` y se queda en 0×0 cuando la barra no está.
        Item {
          id: barHit
          x: window.barX
          y: window.barY
          width: window.barShown ? window.barWidth : 0
          height: window.barShown ? window.barHeight : 0
        }

        // ── Fondo de la barra ancha (extendida o convexa) ─────────────────
        // Va ANTES del island para quedar por detrás. El island se vuelve
        // `flat` mientras la barra está puesta, así que la hora flota sobre
        // este fondo y no dentro de una segunda cápsula.
        Loader {
          id: wideBar
          x: window.barX
          y: window.barY
          width: window.barWidth
          height: window.barHeight
          active: window.wide
          sourceComponent: window.convex ? convexBarComp : extendedBarComp
        }

        Component {
          id: extendedBarComp
          ExtendedBar {
            shown: window.barShown
            outputName: modelData.name
          }
        }

        Component {
          id: convexBarComp
          ConvexBar {
            shown: window.barShown
            outputName: modelData.name
          }
        }

        // ── Island (pill / OSD / selector / lanzador) ─────────────────────
        Island {
          id: island
          // En la barra extendida la isla se queda montada pero INERTE: la
          // barra y ExtendedSurfaces son quienes llevan la hora y todas las
          // superficies. `barMode` apaga sus banderas y aquí se oculta y se
          // desactiva para que no pinte, no reciba clics ni pueda tomar foco.
          visible: !window.wide
          enabled: !window.wide
          // En compacta, mientras el panel o el reproductor están abiertos, el
          // pill se apaga: la burbuja expandida ocupa su sitio.
          opacity: window.compact && (Panel.expanded || Media.expanded) ? 0 : 1
          Behavior on opacity { NumberAnimation { duration: 130 } }
          barMode: window.wide
          // La apertura del lanzador usa este offset de puerta (ver Island.qml).
          autoHideOffset: shellLayer.autoOffset
          // Sin cápsula mientras la barra extendida pone el fondo.
          flat: window.barShown
          // El aviso de espacios filtra por output: cada pantalla enseña los
          // suyos (ver Workspaces.forOutput).
          outputName: modelData.name
          // `islandPositionX` es una CENTENAJE de lo que sobra, así que con el
          // panel más ancho que la pantalla (launcher de 760 en un portátil de
          // 1280) el margen sale negativo y el island se salía por un lado.
          //
          // Se acota a la pantalla: primero se desplaza al centro, y si aun así
          // no cabe (paneles más anchos que la pantalla, que en la práctica no
          // pasa porque los ajustes por defecto son de portátil), se alinea a la
          // izquierda. Nunca se recorta el contenido, que es lo que degraded
          // visible; se recorta la posición.
          // En estilo extendido la hora va SIEMPRE centrada en la barra: la
          // posición horizontal del ajuste es cosa de la isla flotante y, con
          // la barra puesta, descentrarla la acercaría al tray/los medios del
          // extremo derecho. Los morphs también nacen del centro.
          x: window.wide
            ? Math.max(0, Math.min(
                Math.round((window.width - width) / 2),
                window.width - width))
            : Math.max(0, Math.min(
                Math.round((window.width - width) * (Settings.islandPositionX / 100)),
                window.width - width))
          // Pill/OSD/menús arriba: y = margen superior; en modo notch la píldora
          // se pega al borde superior y el margen superior NO se aplica (y = 0).
          // Lanzador: la animación activa `island.descend` y la y cae abajo del
          // todo (borde inferior al margen); durante la expansión la píldora crece
          // hacia arriba porque la y sigue exactamente a la altura (sin Behavior →
          // `yAnimated=false`), dejando el borde inferior fijo. El `Math.min` es el
          // mismo tope que en la `x`, y por el mismo motivo: en un portátil bajo
          // (768 px) un launcher de 560 deja 208 px de hueco, y sin acotar el borde
          // inferior se salía de la pantalla. El Behavior solo suaviza el descenso
          // y la vuelta arriba.
          // Con la barra extendida el pill se centra DENTRO de ella (la barra
          // nunca es más baja que el pill, ver `barHeight`). Sin barra, la y de
          // siempre. El Behavior se activa también al entrar/salir del estilo
          // extendido para que el cambio de sitio no sea un salto; el lanzador
          // sigue mandando con `yAnimated=false` para crecer desde el borde
          // inferior.
          y: island.descend
            ? Math.max(window.topMargin, window.height - height - Settings.islandBottomMargin)
            : (window.barShown
                ? window.topMargin + Math.max(0, (window.barHeight - height) / 2)
                : window.topMargin)
          Behavior on y {
            enabled: island.yAnimated || window.barShown
            NumberAnimation {
              duration: 240
              easing.type: Easing.OutCubic
            }
          }
        }

        // ── Burbuja de estado satélite (estilo "status circle" del Duo) ────
        // En la isla: círculo compacto a la derecha del pill, con la batería
        // como anillo alrededor del icono de red. En la barra extendida su
        // estado colapsado NO se usa (lo sustituyen los módulos de BarStatus):
        // queda solo como alojamiento del panel desplegado. Al hacer clic se
        // transforma EN SITU en el panel de ajustes rápidos (morph como el pill
        // central): botones redondos que alternan con clic izquierdo y abren sus
        // ajustes con clic derecho. Se oculta cuando el island deja el estado
        // pill (cualquier morph); al volver se muestra ya recogida.
        StatusBubble {
          id: bubble
          // En la barra extendida esta burbuja no se usa (ver `bubbleVisible`):
          // el estado vive en los módulos de BarStatus y el panel lo pinta
          // ExtendedSurfaces. En la isla, igual que siempre.
          //
          // Posición de reposo: a la derecha del pill; si el panel expandido no
          // cabe se desplaza a la izquierda manteniendo 8px de margen a cada lado.
          readonly property real endX: Math.min(island.x + island.width + 8,
            Math.max(window.topMargin, window.width - bubble.width - 8))
          // Posición de nacimiento: medio solapada con el borde derecho del
          // pill, que es de donde sale al aparecer.
          readonly property real startX: island.x + island.width - 18
          // 0 = recogida dentro del pill, 1 = desplegada fuera. Al aparecer
          // (sobre todo en el modo "Con el ratón") recorre startX→endX mientras
          // se funde y crece: se ve salir del propio pill.
          property real reveal: (window.bubbleVisible
            && (bubble.expanded || (!window.compact && window.statusShown))) ? 1 : 0
          Behavior on reveal {
            NumberAnimation { duration: 340; easing.type: Easing.OutQuint }
          }
          // En compacta el panel no sale de un lado del pill: ocupa su sitio,
          // centrado sobre él, y el pill se apaga debajo (ver `opacity` del island).
          x: window.compact
            ? Math.max(8, Math.min(window.width - width - 8, island.x + (island.width - width) / 2))
            : startX + (endX - startX) * reveal
          y: island.y
          visible: reveal > 0.002
          enabled: window.bubbleVisible
          opacity: reveal
          // Crece desde el borde pegado al pill (izquierda): el "pop" va de
          // dentro hacia fuera.
          scale: 0.8 + 0.2 * reveal
          transformOrigin: window.compact ? Item.Center : Item.Left
        }

        // ── Burbuja de medios (música/vídeo, MPRIS) ─────────────────────────
        // Espejo izquierdo de la burbuja de estado: miniatura + anillo de
        // progreso alrededor (como la batería, para el tiempo de la pista). Al
        // hacer clic se transforma EN SITU en el panel del reproductor (morph
        // como el pill): portada pixelada de fondo + controles. Solo se muestra
        // si hay un reproductor MPRIS activo (Media.available), también mientras
        // esté expandida (para mostrar el aviso "sin reproductor").
        MediaBubble {
          id: mediaBubble
          // En la barra extendida esta burbuja tampoco se usa: el módulo
          // BarMedia ocupa su sitio y el panel lo pinta ExtendedSurfaces.
          //
          // Anclada a la IZQUIERDA del pill, con 8 px de separación. La fila es
          // de dos ahora que el indicador de espacios vive dentro del pill, así
          // que no hay nada delante a lo que desplazar el borde.
          //
          // `x` es una binding pura y NO lleva `Behavior`. Es deliberado: el
          // destino YA se está moviendo —el ancho de la burbuja se reparte
          // frame a frame durante los 380 ms de su morph—, así que un
          // `Behavior` encima no suavizaría nada, solo PERSIGUE: la burbuja
          // iría unos px por detrás y llegaría al resto de golpe. Sin Behavior,
          // `x` es función exacta del ancho en cada frame y los bordes se
          // mantienen separados 8 px en todo momento.
          // El `Math.max` es el guard de siempre, para que si el island se
          // acerca al borde la de medios no se salga por el otro lado.
          readonly property real endX: Math.max(window.topMargin,
            island.x - 8 - mediaBubble.width)
          readonly property real startX: island.x - 18
          // 0 = recogida dentro del pill, 1 = desplegada fuera. Ver StatusBubble:
          // sale deslizándose desde el pill, fundiéndose y creciendo.
          property real reveal: (window.bubbleVisible
            && (mediaBubble.expanded || (!window.compact && window.mediaShown))) ? 1 : 0
          Behavior on reveal {
            NumberAnimation { duration: 340; easing.type: Easing.OutQuint }
          }
          // x sigue sin `Behavior`: con `reveal` a 1 es exactamente `endX`, así
          // que durante el morph el borde sigue al ancho frame a frame.
          // En compacta el panel no sale de un lado del pill: ocupa su sitio,
          // centrado sobre él, y el pill se apaga debajo (ver `opacity` del island).
          x: window.compact
            ? Math.max(8, Math.min(window.width - width - 8, island.x + (island.width - width) / 2))
            : startX + (endX - startX) * reveal
          y: island.y
          visible: reveal > 0.002
          enabled: window.bubbleVisible
          opacity: reveal
          // Crece desde el borde pegado al pill (derecha).
          scale: 0.8 + 0.2 * reveal
          transformOrigin: window.compact ? Item.Center : Item.Right
        }

        // ── Siluetas de entrada (referencias FIJAS de la máscara) ──────────
        // Se declaran aparte de los visuales para que la Region apunte siempre
        // al mismo ítem; lo que se enciende y se apaga es la geometría (0×0).
        // `pillHit` va dentro de `shellLayer` para que siga el desplazamiento
        // de la auto-ocultación y de la salida por pantalla completa, igual que
        // hacía el antiguo `item: island`.
        Item {
          id: pillHit
          x: island.x
          y: island.y
          width: window.wide ? 0 : island.width
          height: window.wide ? 0 : island.height
        }
        Item {
          id: statusHit
          x: bubble.x
          y: bubble.y
          width: (window.wide || !bubble.visible) ? 0 : bubble.width
          height: (window.wide || !bubble.visible) ? 0 : bubble.height
          readonly property real cornerRadius: bubble.silhouetteRadius

        }
        // Mismo hueco que `statusHit`, partido en dos: el disco en reposo (elipse
        // exacta) y el panel expandido (cruz interior con su radio). Una sola
        // región con `shape` cambiante difuminaba el panel como un óvalo.
        Item {
          id: statusDisc
          readonly property bool active: statusHit.cornerRadius >= Math.min(statusHit.width, statusHit.height) / 2 - 0.5
          x: statusHit.x
          y: statusHit.y
          width: active ? statusHit.width : 0
          height: active ? statusHit.height : 0
        }
        Item {
          id: statusPanel
          readonly property bool active: !statusDisc.active
          readonly property real r: Math.min(statusHit.cornerRadius, statusHit.width / 2, statusHit.height / 2)
          x: statusHit.x
          y: statusHit.y
          width: active ? statusHit.width : 0
          height: active ? statusHit.height : 0
        }
        Item {
          id: mediaHit
          x: mediaBubble.x
          y: mediaBubble.y
          width: (window.wide || !mediaBubble.visible) ? 0 : mediaBubble.width
          height: (window.wide || !mediaBubble.visible) ? 0 : mediaBubble.height
          readonly property real cornerRadius: mediaBubble.silhouetteRadius

        }
        // Mismo hueco que `mediaHit`, partido en dos: el disco en reposo (elipse
        // exacta) y el panel expandido (cruz interior con su radio). Una sola
        // región con `shape` cambiante difuminaba el panel como un óvalo.
        Item {
          id: mediaDisc
          readonly property bool active: mediaHit.cornerRadius >= Math.min(mediaHit.width, mediaHit.height) / 2 - 0.5
          x: mediaHit.x
          y: mediaHit.y
          width: active ? mediaHit.width : 0
          height: active ? mediaHit.height : 0
        }
        Item {
          id: mediaPanel
          readonly property bool active: !mediaDisc.active
          readonly property real r: Math.min(mediaHit.cornerRadius, mediaHit.width / 2, mediaHit.height / 2)
          x: mediaHit.x
          y: mediaHit.y
          width: active ? mediaHit.width : 0
          height: active ? mediaHit.height : 0
        }

        // Ni el grabador ni el temporizador tienen burbuja: la cuenta de los
        // dos es una CARA del pill central (Island.qml/faceBox, la que cambia
        // la rueda) y sus dos paneles nacen del pill, así que no hay nada que
        // colocar en la fila ni que encadenar. La fila, entonces, es de dos:
        // estado a la derecha y medios a la izquierda. El indicador de espacios
        // de trabajo —que era la tercera— vive ahora dentro del propio pill
        // (Island.qml), como un aviso transitorio al cambiar de workspace.
      }   // fin shellLayer

      // ── Siluetas de entrada de la capa extendida ──────────────────────────
      // Igual que en la isla: ítems FIJOS cuya geometría se enciende o se
      // apaga. No se dibujan; solo existen para que `mask` tenga una referencia
      // estable. Las medidas salen de BarLayout, la misma tabla que usa
      // ExtendedSurfaces para pintar las tarjetas y PanelCatcher para
      // recortarlas: lo clicable y lo dibujado no pueden separarse.
      Item {
        id: surfaceHit
        readonly property bool live: window.wide && window.onActiveOutput
          && BarLayout.surfaceOpen
        readonly property var geo: live
          ? BarLayout.geometry(BarLayout.active, window.width, window.height)
          : null
        x: geo ? geo.x : 0
        y: geo ? geo.y : 0
        width: geo ? geo.width : 0
        height: geo ? geo.height : 0
      }
      Item {
        id: toastHit
        readonly property bool live: window.wide && window.onActiveOutput
          && BarLayout.toastKind !== ""
        readonly property var geo: live
          ? BarLayout.toastGeometry(BarLayout.toastKind, window.width, window.height)
          : null
        x: geo ? geo.x : 0
        y: geo ? geo.y : 0
        width: geo ? geo.width : 0
        height: geo ? geo.height : 0
      }
      // En un modal el atenuado cubre TODA la ventana: un clic en cualquier
      // punto (incluida la barra, que queda debajo) cierra la superficie.
      Item {
        id: dimHit
        readonly property bool live: window.wide && window.onActiveOutput
          && BarLayout.modalOpen
        width: live ? window.width : 0
        height: live ? window.height : 0
      }
      // Modo captura: toda la ventana para arrastrar y para el picking.
      Item {
        id: captureHit
        readonly property bool live: Screenshot.menuOpen || Screenshot.selecting
          || Screenshot.picking
        width: live ? window.width : 0
        height: live ? window.height : 0
      }

      // ── Capa extendida: popovers, modales y toasts ────────────────────────
      // Va por encima de la barra y de la isla (que en extendido está apagada).
      // El contenido de cada superficie se crea solo cuando está puesta, así
      // que en el estilo isla este ítem no instancia nada.
      ExtendedSurfaces {
        id: extendedSurfaces
        anchors.fill: parent
        visible: window.wide
        outputName: modelData.name
      }

      // Cuando el island deja el estado pill (morph → OSD/notif/menús/lanzador)
      // las burbujas se recogen y vuelven a su forma de píldora.
      onBubbleVisibleChanged: {
        // En extendido las burbujas ya están apagadas por diseño: no hay que
        // recoger nada (hacerlo cerraría el panel que ahora pinta
        // ExtendedSurfaces, porque `bubble.collapse()` llama a Panel.close()).
        if (!window.wide && !window.bubbleVisible) {
          bubble.collapse();
          mediaBubble.collapse();
        }
      }

      // ── MODO CAPTURA (Mod+Shift+S) ──────────────────────────────────────────
      // VIVE DENTRO de la ventana del island (antiguo ScreenshotOverlay): su
      // superficie ya cubre la pantalla completa, así que el dim y el arrastre
      // llegan hasta la franja del pill sin tocar la zona exclusiva (las apps
      // no se mueven: lo que ves al seleccionar es exactamente lo que grim
      // captura). La entrada se abre a toda la ventana vía la mask de arriba;
      // aquí se dibuja el dim, el rectángulo de selección y el menú inferior.
      // Estilo Win+Shift+S: llega con Rectángulo activo, arrastras, el menú se
      // oculta al empezar y al soltar se guarda solo (sin el UI de niri).

      // Al abrir el menú, entrega el foco QML a la tarjeta para las teclas.
      Connections {
        target: Screenshot
        function onMenuOpenChanged(): void {
          if (Screenshot.menuOpen)
            menu.forceActiveFocus();
        }
      }

      // Guard de foco (igual que el launcher/fondos/energía): la
      // (re)activación de la ventana al conceder el teclado pisa el
      // `forceActiveFocus` de apertura; mientras el menú esté abierto se
      // re-afirma en cuanto se pierde.
      Timer {
        interval: 60
        repeat: true
        running: Screenshot.menuOpen && !Screenshot.selecting
        onTriggered: {
          if (Screenshot.menuOpen && !Screenshot.selecting && !menu.activeFocus)
            menu.forceActiveFocus();
        }
      }

      // Oscurecido de la pantalla (toda la ventana, incluida la franja del pill).
      // En modo picking (ventana con clic) es mucho más suave para que se vean
      // las ventanas con claridad mientras eliges.
      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.03, 0.04, 0.07, 0.45)
        visible: Screenshot.menuOpen || Screenshot.selecting || Screenshot.picking
        opacity: (Screenshot.menuOpen || Screenshot.selecting) ? 1 : (Screenshot.picking ? 0.38 : 0)
        Behavior on opacity {
          NumberAnimation {
            duration: 140
          }
        }
      }

      // Selección de rectángulo (modo rect, arrastre con el ratón).
      Rectangle {
        visible: Screenshot.selecting
        x: Screenshot.selRect.x
        y: Screenshot.selRect.y
        width: Screenshot.selRect.width
        height: Screenshot.selRect.height
        radius: 2
        color: Qt.alpha(Settings.accent, 0.10)
        border.color: Settings.accent
        border.width: 1.5
      }

      // Etiqueta con el tamaño de la selección, encima del rectángulo.
      Rectangle {
        visible: Screenshot.selecting
        radius: 7
        color: Qt.rgba(0.03, 0.04, 0.07, 0.85)
        border.color: Qt.alpha(Settings.foreground, 0.15)
        border.width: 1
        width: sizeLabel.implicitWidth + 16
        height: 20
        x: Math.max(2, Screenshot.selRect.x + Screenshot.selRect.width - width - 6)
        y: Math.max(2, Screenshot.selRect.y - height - 6)

        Text {
          id: sizeLabel
          anchors.centerIn: parent
          text: Math.round(Screenshot.selRect.width) + " × " + Math.round(Screenshot.selRect.height)
          font.pixelSize: 11
          font.weight: Font.DemiBold
          color: Settings.foreground
          textFormat: Text.PlainText
        }
      }

      // ── Destaque en vivo de la ventana bajo el cursor (modo picking) ───────
      Item {
        id: pickHilite
        // Solo se dibuja en el output que contiene la ventana bajo el cursor.
        readonly property bool onThisOutput: x + width > 0 && x < parent.width && y + height > 0 && y < parent.height
        visible: Screenshot.picking && Screenshot.hoveredWinId >= 0 && pickHilite.onThisOutput
        x: Screenshot.hoveredWinRect.x - modelData.x
        y: Screenshot.hoveredWinRect.y - modelData.y
        width: Screenshot.hoveredWinRect.width
        height: Screenshot.hoveredWinRect.height

        // Borde accent fino + halo suave exterior (efecto "foco" tipo macOS).
        Rectangle {
          anchors.fill: parent
          radius: 12
          color: Qt.alpha(Settings.accent, 0.05)
          border.color: Settings.accent
          border.width: 2.5
        }
        // Halo suave EXTERIOR (rect ligeramente mayor que la ventana;
        // z:-1 para que quede bajo el borde accent nítido).
        Rectangle {
          x: -6
          y: -6
          width: parent.width + 12
          height: parent.height + 12
          radius: 18
          color: "transparent"
          border.color: Qt.alpha(Settings.accent, 0.30)
          border.width: 6
          opacity: 0.7
          z: -1
        }

        // Chip con el título de la ventana (arriba, o dentro si no cabe).
        Item {
          id: chip
          anchors.horizontalCenter: parent.horizontalCenter
          // 12 px de aire: el marco tiene un halo de 6 px hacia fuera, y a 6
          // el chip lo tocaba.
          y: pickHilite.y > 36 ? -height - 12 : 12
          width: Math.max(60, Math.min(pickHilite.width - 24, 320))
          height: 24
          visible: titleChip.text !== ""
          Rectangle {
            anchors.fill: parent
            radius: 12
            color: Qt.rgba(0.03, 0.04, 0.07, 0.92)
            border.color: Qt.alpha(Settings.accent, 0.6)
            border.width: 1
          }
          Text {
            id: titleChip
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: Text.AlignVCenter
            text: Screenshot.hoveredTitle
            // Texto literal: el título de una ventana puede traer «<…>» o «&»
            // (p. ej. «R&D <i>docs</i>»), y con AutoText Qt lo tomaba por HTML y
            // se comía las etiquetas o cambiaba el ancho del chip.
            textFormat: Text.PlainText
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Settings.foreground
            elide: Text.ElideRight
            maximumLineCount: 1
          }
        }

        // Pista inferior: cómo capturar / cancelar. Debajo de la ventana
        // si cabe en el output; si no (ventanas casi a pantalla completa),
        // pegada por dentro del borde inferior para no quedar recortada.
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          y: (pickHilite.y + pickHilite.height + 26 <= modelData.height) ? pickHilite.height + 6 : pickHilite.height - 26
          width: hintTxt.implicitWidth + 14
          height: 20
          radius: 10
          color: Qt.rgba(0.03, 0.04, 0.07, 0.92)
          border.color: Qt.alpha(Settings.foreground, 0.15)
          border.width: 1
          Text {
            id: hintTxt
            anchors.centerIn: parent
            // En modo grabador la acción no es capturar sino grabar, y
            // la diferencia se dice con una palabra: es la misma
            // mecánica pero el usuario acaba de salir de un panel que
            // pone "Elegir", no de uno que pone "Captura".
            text: Screenshot.target === "rec" ? "Clic para grabar · Esc cancela"
              : "Clic para capturar · Esc cancela"
            font.pixelSize: 10
            color: Qt.alpha(Settings.foreground, 0.85)
          }
        }
      }

      // Pista SOLO del grabador en modo rectángulo. En captura normal la
      // tarjeta inferior ya dice qué hace cada botón, así que no hace
      // falta una pista; aquí la tarjeta está oculta (el modo ya venía
      // elegido del panel del grabador) y sin esto el overlay sería un dim
      // con una cruz y ninguna explicación de qué va a pasar al soltar.
      // Se dibuja mientras se espera, no durante el arrastre: con el dedo o
      // el ratón abajo estorba, y el rectángulo que se está formando ya se
      // ve solo.
      Rectangle {
        id: recHint
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        visible: Screenshot.target === "rec"
          && Screenshot.menuOpen
          && !Screenshot.selecting
          && Screenshot.mode === "rect"
        width: recHintTxt.implicitWidth + 16
        height: 24
        radius: 12
        color: Qt.rgba(0.03, 0.04, 0.07, 0.92)
        border.color: Qt.alpha(Settings.foreground, 0.15)
        border.width: 1

        Text {
          id: recHintTxt
          anchors.centerIn: parent
          text: Lang.tr("shot.dragHint")
          font.pixelSize: 11
          color: Qt.alpha(Settings.foreground, 0.9)
        }
      }

      // Área de arrastre (pantalla completa): en modo rect, pulsar aquí inicia
      // la selección y oculta el menú; en ventana el clic captura la ventana
      // destacada (o cancela si se pulsa en el fondo); en pantalla, cancela.
      MouseArea {
        id: dragArea
        anchors.fill: parent
        visible: Screenshot.menuOpen || Screenshot.selecting || Screenshot.picking
        enabled: Screenshot.menuOpen || Screenshot.selecting || Screenshot.picking
        focus: Screenshot.selecting || Screenshot.picking
        hoverEnabled: true

        // Esc durante el arrastre: cancela la selección y vuelve el menú.
        // Esc durante picking: cancela la elección y también vuelve el menú.
        Keys.onEscapePressed: {
          if (Screenshot.picking)
            Screenshot.cancelPick();
          else
            Screenshot.cancelSelection();
        }
        cursorShape: (Screenshot.mode === "rect" && (Screenshot.menuOpen || Screenshot.selecting)) ? Qt.CrossCursor : Qt.ArrowCursor

        onPressed: mouse => {
          if (Screenshot.picking) {
            Screenshot.clickPick(Qt.point(mouse.x, mouse.y), modelData.x, modelData.y);
            return;
          }
          if (Screenshot.mode === "rect") {
            Screenshot.beginSelection(Qt.point(mouse.x, mouse.y), modelData.x, modelData.y);
          } else {
            Screenshot.close();
          }
        }
        onPositionChanged: mouse => {
          if (Screenshot.picking) {
            Screenshot.updateCursor(Qt.point(mouse.x, mouse.y), modelData.x, modelData.y);
          } else if (Screenshot.selecting) {
            Screenshot.updateSelection(Qt.point(mouse.x, mouse.y));
          }
        }
        onReleased: mouse => {
          if (Screenshot.selecting) {
            Screenshot.endSelection(Qt.point(mouse.x, mouse.y));
          }
        }
      }

      // Pista de picking: al pasar el cursor sobre una ventana, el borde accent
      // + chip la destacan; un clic la captura. El anillo de foco de niri la
      // confirma en amarillo justo antes de la captura (screenshot-window-id.sh).

      // ── Menú inferior COMPACTO: elige la forma de captura (solo iconos) ─────
      Item {
        id: menu
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        width: 3 * 48 + 2 * 8 + 2 * 10   // 3 botones (3×48) + huecos (2×8) + márgenes (2×10)
        height: 48 + 2 * 10

        // Se oculta en cuanto empiezas a arrastrar una selección.
        visible: Screenshot.menuOpen && !Screenshot.selecting
        opacity: Screenshot.selecting ? 0 : 1
        Behavior on opacity {
          NumberAnimation {
            duration: 120
          }
        }

        Rectangle {
          id: card
          anchors.fill: parent
          radius: 18
          // EN MODO GRABADOR LA TARJETA NO SE DIBUJA, pero el Item
          // `menu` que la contiene SIGUE existiendo y con foco. No es
          // descuido: el overlay se reutiliza tal cual para elegir la
          // zona o la ventana que se va a grabar, y en ese caso el
          // menu de "rectángulo / ventana / pantalla completa" no
          // corresponde —el modo ya lo eligió el panel del grabador— y
          // ofrecerlo dejaría cambiar a un modo que luego no se grabaría.
          // Lo que se ve es el dim, la cruz y la pista de abajo.
          //
          // Y el `menu` se mantiene visible a propósito, no por el
          // dibujo sino porque es el que tiene el `focus` y los `Keys`
          // de Escape. Un Item invisible no puede tomar el foco, así que
          // ocultar el `menu` entero dejaría al overlay sin receptor de
          // teclado: Escape dejaría de cerrar. Al ser invisible la
          // tarjeta, además, su `MouseArea` protector deja de existir y
          // el arrastre pasa a toda la pantalla, que es justo lo que
          // hace falta para dibujar el rectángulo.
          visible: Screenshot.target === "shot"
          color: Qt.rgba(0.086, 0.094, 0.125, 0.97)
          border.color: Qt.alpha(Settings.foreground, 0.09)
          border.width: 1

          // Protege la tarjeta: los clics sobre su cuerpo no llegan al arrastre.
          MouseArea {
            anchors.fill: parent
          }

          Row {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            Repeater {
              model: [
                {
                  id: "rect",
                  name: "Rectángulo"
                },
                {
                  id: "window",
                  name: "Ventana"
                },
                {
                  id: "screen",
                  name: "Pantalla completa"
                }
              ]

              delegate: Item {
                required property var modelData

                readonly property bool sel: Screenshot.mode === modelData.id
                readonly property bool hovered: btnArea.containsMouse
                readonly property color icColor: sel ? Settings.accent : (hovered ? Settings.foreground : Qt.alpha(Settings.muted, 0.8))

                width: 48
                height: 48

                // Fondo del botón: selección (accent), hover o reposo.
                Rectangle {
                  anchors.fill: parent
                  radius: 13
                  color: sel ? Qt.alpha(Settings.accent, 0.18) : (hovered ? Qt.alpha(Settings.foreground, 0.10) : Qt.alpha(Settings.foreground, 0.03))
                  border.color: sel ? Qt.alpha(Settings.accent, 0.6) : Qt.alpha(Settings.foreground, hovered ? 0.25 : 0.08)
                  border.width: 1
                  Behavior on color {
                    ColorAnimation {
                      duration: 130
                    }
                  }
                  Behavior on border.color {
                    ColorAnimation {
                      duration: 130
                    }
                  }
                }

                // ── Icono dibujado a mano según la forma ───────────────────
                Item {
                  id: iconCanvas
                  anchors.centerIn: parent
                  width: 26
                  height: 24
                  readonly property color ico: parent.icColor

                  // Rectángulo: marco de recorte con esquinas tipo "crop".
                  Item {
                    visible: modelData.id === "rect"
                    anchors.fill: parent
                    Rectangle {
                      x: 4
                      y: 5
                      width: 18
                      height: 12
                      radius: 3
                      color: "transparent"
                      border.color: parent.parent.ico
                      border.width: 1.5
                    }
                    Rectangle {
                      x: 3
                      y: 2
                      width: 6
                      height: 2
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 3
                      y: 2
                      width: 2
                      height: 6
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 17
                      y: 2
                      width: 6
                      height: 2
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 21
                      y: 2
                      width: 2
                      height: 6
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 3
                      y: 18
                      width: 6
                      height: 2
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 3
                      y: 14
                      width: 2
                      height: 6
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 17
                      y: 18
                      width: 6
                      height: 2
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 21
                      y: 14
                      width: 2
                      height: 6
                      color: parent.parent.ico
                    }
                  }

                  // Ventana: marco con barra de título.
                  Item {
                    visible: modelData.id === "window"
                    anchors.fill: parent
                    Rectangle {
                      x: 4
                      y: 5
                      width: 18
                      height: 12
                      radius: 2.5
                      color: "transparent"
                      border.color: parent.parent.ico
                      border.width: 1.5
                    }
                    Rectangle {
                      x: 4.5
                      y: 6
                      width: 17
                      height: 3.5
                      radius: 1.5
                      color: parent.parent.ico
                    }
                  }

                  // Pantalla completa: monitor con pie.
                  Item {
                    visible: modelData.id === "screen"
                    anchors.fill: parent
                    Rectangle {
                      x: 4
                      y: 5
                      width: 18
                      height: 12
                      radius: 2
                      color: "transparent"
                      border.color: parent.parent.ico
                      border.width: 1.5
                    }
                    Rectangle {
                      x: 11
                      y: 17
                      width: 4
                      height: 3
                      color: parent.parent.ico
                    }
                    Rectangle {
                      x: 6
                      y: 19.5
                      width: 14
                      height: 2
                      radius: 1
                      color: parent.parent.ico
                    }
                  }
                }

                MouseArea {
                  id: btnArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (modelData.id === "rect")
                      Screenshot.setMode("rect");
                    else
                      Screenshot.capture(modelData.id);
                  }
                }
              }
            }
          }
        }

        // Foco de teclado del menú (la ventana concede el teclado con
        // WlrKeyboardFocus.Exclusive; aquí se reciben las teclas).
        focus: Screenshot.menuOpen && !Screenshot.selecting
        Keys.onPressed: e => {
          if (e.key === Qt.Key_Escape) {
            e.accepted = true;
            Screenshot.close();
          } else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) {
            e.accepted = true;
            var order = ["rect", "window", "screen"];
            var i = order.indexOf(Screenshot.mode);
            var d = e.key === Qt.Key_Left ? -1 : 1;
            var j = (i + d + order.length) % order.length;
            Screenshot.setMode(order[j]);
          } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
            e.accepted = true;
            if (Screenshot.mode !== "rect")
              Screenshot.capture(Screenshot.mode);
          } else if (e.key === Qt.Key_1) {
            e.accepted = true;
            Screenshot.setMode("rect");
          } else if (e.key === Qt.Key_2) {
            e.accepted = true;
            Screenshot.setMode("window");
          } else if (e.key === Qt.Key_3) {
            e.accepted = true;
            Screenshot.setMode("screen");
          }
        }
      }
      // Esc en modo captura, sin QQuickShortcut: el destructor de ese elemento
      // segfaulta en el teardown de Qt 6.11 (QShortcutMap al cerrar la shell).
      // Se maneja con Keys del menú (con foco) y del dragArea (con foco durante
      // el arrastre). Nota: la ventana no admite Keys attach (no es un Item);
      // por eso el dragArea lleva su propio manejador.
    }
  }
}
