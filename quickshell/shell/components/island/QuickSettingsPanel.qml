import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Bluetooth
import Quickshell.Io
import qs.services

// Contenido del panel de ajustes que la burbuja revela al expandirse.
// Material You / Android 16-17, SIN FONDO:
//  - Nada de tarjeta gris detrás del contenido. Cada control lleva su propia
//    superficie y flota directamente sobre la burbuja, así que el peso visual
//    lo dan los propios botones (la escala de superficies vive en
//    `panel.surface` / `panel.surfaceHover`).
//  - Vista principal ("toggles"): cabecera + cuadrícula 2×2 estable de
//    RoundToggle (Wi‑Fi, Bluetooth, Rendimiento y Luz nocturna); el cable solo
//    aparece como fila completa cuando está conectado, seguido de VPN y de los
//    sliders de brillo y volumen como DOS FILAS INDEPENDIENTES
//    (cada una con su píldora propia y su ›; brillo abre la hoja de Pantalla
//    y volumen la de Sonido). La fila de brillo se oculta si no hay backlight.
//    Barra compartida con el OSD.
//  - RoundToggle compacto y vertical (burbuja + etiqueta + estado); clic
//    izquierdo alterna y el clic derecho abre la hoja de gestión.
//  - Vistas "wifi"/"bluetooth"/"power"/"brillo"/"sonido"/"night"/"vpn": hoja
//    con PanelHeader + héroe (icono, estado e interruptor) + el contenido
//    directamente sobre la burbuja (cada fila con su propia superficie, sin
//    marco que las agrupe). Wi‑Fi y Bluetooth conservan listas y lógica
//    completas (redes con contraseña, emparejado).
//  - Los PanelHeader DEBEN anclarse al ancho del padre (el Item no tiene
//    ancho implícito): sin anchors se colapsan a 0 px.
// Las dimensiones, la visibilidad y el cierre los gestiona el dueño (la
// burbuja) vía `host`: setView() para navegar y collapse() para recoger.
Item {
  id: panel

  property var host: null
  property string view: "toggles"    // "toggles" | "wifi" | "wired" | "red" | "bluetooth" | "power" | "brillo" | "sonido" | "vpn" | "sistema"

  // De dónde se abrió la hoja de ajustes IPv4 ("red"), para que su ‹ vuelva al
  // sitio correcto: la lista de Wi‑Fi o la hoja de la red cableada.
  property string redOrigin: "wifi"
  // Perfil CONCRETO a editar en la hoja IPv4 (""  = la conexión del origen). Lo
  // fija el botón de ajustes de una red GUARDADA en la lista de Wi‑Fi: así se
  // edita SU IP sin necesidad de estar conectado a ella.
  property string redProfile: ""

  // ── Tamaños de la vista "toggles" CALCULADOS, nunca a mano ────────────────
  // La altura total sale del contenido real de `togglesCol` (la cuadrícula de
  // tiles y las dos filas de slider): si cualquier pieza cambia de tamaño, la
  // burbuja se re-dimensiona SOLA (se empuja a Panel.setTogglesHeight) y nada
  // sobresale del redondeo.
  // El pad inferior es más generoso que antes (8 → 20): sin la card que
  // antes enmarcaba la cuadrícula, la última píldora es la que marca el
  // borde, y el redondeo de 28 de la burbuja se la comía por abajo.
  readonly property int viewBottomPad: 20          // aire bajo la última píldora (frente al radio 28)
  readonly property int togglesHeight: Math.ceil(togglesCol.y + togglesCol.implicitHeight + panel.viewBottomPad)
  onTogglesHeightChanged: Panel.setTogglesHeight(panel.togglesHeight)
  Component.onCompleted: Panel.setTogglesHeight(panel.togglesHeight)

  // Escaneo Bluetooth a demanda: al abrir la hoja NO se escanea (la radio
  // queda libre). La lista muestra lo que quede en caché de BlueZ; si termina,
  // BlueZ poda los no vinculados a los pocos segundos. "Buscar" hace un
  // barrido de ~12 s y se detiene solo. Al salir/cerrar, se corta cualquier
  // barrido en curso.
  onViewChanged: {
    Audio.watchApps(panel.view === "sonido")
    if (panel.view === "brillo") Monitors.refresh()
    if (panel.view === "sonido") Audio.refreshDevices()
    // Las hojas de red (Wi‑Fi, cableada e IPv4) leen al abrirse la conexión que
    // les toca —Wi‑Fi, cable, o la del origen del editor— y su IPv4, no al
    // arrancar: es un dato que no cambia solo y que solo se mira cuando hay algo
    // que pintar (igual que los perfiles de la VPN).
    if (panel.view === "wifi") Network.refreshNetDetails("wifi", "")
    else if (panel.view === "wired") Network.refreshNetDetails("ethernet", "")
    else if (panel.view === "red")
      Network.refreshNetDetails(panel.redOrigin === "wired" ? "ethernet" : "wifi",
        panel.redProfile)
    // La VPN relee su estado (servidor, protocolo, carga) al abrir la hoja, no al
    // arrancar: son dos procesos de red que no pintan nada hasta que hay algo que
    // enseñar. El `connected`, en cambio, NO se lee aquí —lo trae Network con
    // cada evento de nmcli— así que el tile nunca va retrasado.
    if (panel.view === "vpn") {
      Vpn.refresh()
      // Los perfiles son otra cosa: cambian cuando los importas o borras a mano,
      // no solos. Se piden aquí y no en un reloj, y si ya hay un tunnel de perfil
      // levantado se repiten los nombres aunque el panel abra y cierre sin tocar
      // nada.
      Network.refreshVpnProfiles()
    }
    if (panel.view !== "bluetooth") btScan.stop()
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA PRINCIPAL: mosaico de controles + los dos sliders
  //  SIN tarjeta de fondo: cada tile y cada fila de slider lleva su propia
  //  superficie y flota directamente sobre la burbuja. Es el cambio de fondo
  //  del rediseño — el gris venía de la card que los envolvía a todos, así que
  //  quitar la card es lo que deja que los botones destaquen solos.
  //  Todo vive en `togglesCol`; la altura que necesita la vista se calcula de
  //  lo que realmente ocupa (`togglesHeight` en el panel) y se empuja a Panel →
  //  la burbuja se re-dimensiona SOLA si algo cambia y NADA sobresale del
  //  redondeo (el pad inferior deja aire bajo la última píldora).
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "toggles"

    Column {
      id: togglesCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.topMargin: 14
      spacing: 14

      // Título de la vista principal: la burbuja se abre directamente en los
      // controles, sin hoja ni cabecera externa, así que le damos un ancla
      // visual pequeña antes del mosaico.
      Item {
        width: parent.width
        height: 22
        Text {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("panel.quick.title")
          font.pixelSize: 15
          font.weight: Font.DemiBold
          color: Settings.foreground
          textFormat: Text.PlainText
        }
      }

      // Cuadrícula 2×2 estable: las cuatro opciones no dependen de si hay cable
      // conectado. Cada tile es su propia píldora tonal; Ethernet tiene su fila
      // aparte debajo y ya no deja una casilla huérfana cuando aparece.
      Grid {
        id: tileGrid
        width: parent.width
        columns: 2
        columnSpacing: 10
        rowSpacing: 10

        // Wi‑Fi es siempre visible: el clic izquierdo alterna la radio y el
        // derecho abre su hoja de ajustes.
        RoundToggle {
          width: (tileGrid.width - 10) / 2
          height: 76
          kind: "wifi"
          active: Network.radioOn
          connected: Network.connected && Network.ssid !== ""
          label: Lang.tr("tile.wifi")
          status: {
            if (!Network.radioOn) return Lang.tr("tile.off")
            if (Network.connected && Network.ssid !== "") return Network.ssid
            return Lang.tr("tile.disconnected")
          }
          onToggled: Network.toggleWifi()
          onSettingsRequested: panel.host.setView("wifi")
        }

        RoundToggle {
          width: (tileGrid.width - 10) / 2
          height: 76
          kind: "bluetooth"
          active: panel.bluetoothEnabled
          available: panel.bluetoothPresent
          connected: panel.anyBluetoothConnected
          label: Lang.tr("tile.bt")
          status: panel.bluetoothStatusText
          onToggled: panel.toggleBluetooth()
          onSettingsRequested: panel.host.setView("bluetooth")
        }

        RoundToggle {
          width: (tileGrid.width - 10) / 2
          height: 76
          kind: "power"
          active: PowerProfile.active !== ""
          tint: panel.powerTint
          label: Lang.tr("tile.perf")
          status: PowerProfile.active !== ""
            ? PowerProfile.activeModel.name
            : "—"
          onToggled: PowerProfile.cycle(1)
          onSettingsRequested: panel.host.setView("power")
        }

        RoundToggle {
          width: (tileGrid.width - 10) / 2
          height: 76
          kind: "night"
          active: NightLight.enabled
          label: Lang.tr("tile.night")
          status: {
            if (!NightLight.enabled) return Lang.tr("tile.off")
            var p = NightLight.intensity
            if (Math.abs(p - 43) < 5) return Lang.tr("night.preset.soft")
            if (Math.abs(p - 63) < 5) return Lang.tr("night.preset.medium")
            if (Math.abs(p - 86) < 5) return Lang.tr("night.preset.strong")
            return Math.round(p) + " %"
          }
          onToggled: NightLight.toggle()
          onSettingsRequested: panel.host.setView("night")
        }
      }

      // Modo juego: desactiva animaciones y notificaciones para máximo rendimiento.
      RoundToggle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: 64
        kind: "power"
        active: Settings.gamingMode
        tint: Settings.gamingMode ? Theme.danger : Settings.accent
        label: "Modo juego"
        status: Settings.gamingMode ? "Activado" : "Desactivado"
        onToggled: {
            var nv = !Settings.gamingMode
            Settings.set("gamingMode", nv)
            Quickshell.execDetached(["sh", "-c", "~/.config/quickshell/shell/scripts/toggle_gaming_mode.sh " + (nv ? "on" : "off")])
        }
      }

      // Ethernet aparece como una fila completa solo con el cable enchufado.
      // No es una casilla intermitente dentro del mosaico: así el 2×2 queda
      // siempre equilibrado y el estado cableado tiene sitio para explicarse.
      RoundToggle {
        visible: Network.ethernet
        anchors.left: parent.left
        anchors.right: parent.right
        height: 64
        kind: "ethernet"
        active: Network.ethernet
        textRightMargin: 34
        label: Lang.tr("tile.ethernet")
        status: Lang.tr("net.wired.on")
        onToggled: panel.host.setView("wired")
        onSettingsRequested: panel.host.setView("wired")
      }

      // ── VPN · fila COMPLETA ───────────────────────────────────────────────
      // Va suelta debajo de las conexiones y no como una quinta ficha: con dos
      // columnas dejaría medio renglón huérfano, y el ancho entero ayuda a leer
      // su estado cuando hay túnel ("NL-FREE#82").
      // El alto es el de una fila de píldora (62), no el de una ficha de la
      // cuadrícula (74): así los tres bloques de abajo —VPN, brillo, volumen— se
      // leen como tres filas del mismo peso y la rejilla de arriba sigue siendo
      // lo único que es "cuadrícula".
      // `textRightMargin: 34` aparta el rótulo del badge › de la esquina: a ancho
      // completo el texto, a 12 de margen, se iría por debajo del chevron.
      RoundToggle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: 64
        kind: "vpn"
        available: Vpn.cliAvailable
        active: Vpn.connected
        tint: panel.vpnTint
        textRightMargin: 34
        label: "VPN"
        // El rótulo sale de `Vpn.shortLabel` (no de aquí) para que el tile y la
        // hoja no puedan decir cosas distintas: sin cliente, con túnel, o
        // conectando, cada estado tiene su texto en el servicio.
        status: !Vpn.cliAvailable ? "Sin cliente" : (Vpn.busy ? Vpn.busyLabel : Vpn.shortLabel)
        onToggled: Vpn.toggle()
        onSettingsRequested: panel.host.setView("vpn")
      }

      // ── Sliders (brillo y volumen) como DOS filas independientes ──────────
      // Cada fila es SU píldora: superficie propia, tenue en reposo y más
      // clara en hover, con su propia hoja — brillo → Pantalla, volumen →
      // Sonido. El chevron › de la derecha es DECORATIVO (la hoja se abre con
      // el clic derecho, como los tiles). La barra compartida (LevelBar con
      // el OSD) se arrastra con el izquierdo como siempre; el ICONO va
      // dentro de su propio círculo, separado del borde.
      // El ancho es `parent.width` sin más: `togglesCol` no lleva padding.
      Column {
        width: parent.width
        spacing: 10

        // ── Fila 1 · Brillo (clic derecho → hoja de Pantalla) ─────────────
        // Se oculta si no hay backlight (`maxBrightness == 0`): en una máquina
        // sin panel ni monitores con ddcci no hay nada que regular y un slider
        // muerto solo estorba. Un backlight real nunca tiene máximo 0, así que
        // 0 significa "no detectado".
        Item {
          id: rowBrillo
          visible: Brightness.maxBrightness > 0
          width: parent.width
          height: 64

          // Superficie contenedora del slider (Android 16: el slider vive en
          // su propia "píldora"): se ilumina en hover como pista de que la
          // fila abre una hoja con el clic derecho. Sin la card detrás, el
          // reposo tiene que sostenerse solo → algo más presente que el
          // 0.05 que se usaba sobre el gris.
          Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.alpha(Settings.foreground, rowBrilloHover.containsMouse ? 0.12 : 0.07)
            Behavior on color { ColorAnimation { duration: 130 } }
          }

          LevelSlider {
            id: brightnessSlider
            anchors.left: parent.left
            anchors.leftMargin: 16      // el icono NO roza el borde
            anchors.right: parent.right
            anchors.rightMargin: 68     // sitio para el › decorativo
            anchors.verticalCenter: parent.verticalCenter
            value: Brightness.level
            iconGlyph: panel.brightnessGlyph
            interactive: Brightness.maxBrightness > 0
            onChanged: (v) => {
              Brightness.setLevel(v)
              // Si el usuario arrastra, se sale del modo "brillo mínimo".
              if (panel._minBrightness) panel._minBrightness = false
            }
            onSettingsRequested: panel.host.setView("brillo")
            // Clic en el icono: alterna entre brillo MÍNIMO y el nivel
            // anterior (un clic baja, otro restaura).
            onIconClicked: {
              if (panel._minBrightness) {
                Brightness.setLevel(panel._brightnessPrev)
                panel._minBrightness = false
              } else {
                panel._brightnessPrev = Brightness.level
                Brightness.setLevel(Brightness.minimum)
                panel._minBrightness = true
              }
            }
          }

          // Hover de TODA la fila: pinta la píldora y abre la hoja con el
          // botón derecho (el izquierdo pasa de largo hacia la barra para
          // arrastrar, porque aquí solo se acepta el derecho).
          MouseArea {
            id: rowBrilloHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.host.setView("brillo")
          }

          // › DECORATIVO: pura pista de que la fila abre una hoja (clic
          // derecho). No es clicable ni reacciona al hover.
          Item {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.rightMargin: 16
            width: 36

            Rectangle {
              anchors.centerIn: parent
              width: 24
              height: 24
              radius: 12
              color: Qt.alpha(Settings.foreground, 0.06)
            }

            Text {
              anchors.centerIn: parent
              text: "›"
              font.pixelSize: 14
              color: Qt.alpha(Settings.muted, 0.75)
              textFormat: Text.PlainText
            }
          }
        }

        // ── Fila 2 · Volumen (clic derecho → hoja de Sonido) ────────────────
        Item {
          id: rowVolumen
          width: parent.width
          height: 64

          Rectangle {
            anchors.fill: parent
            radius: 20
            color: Qt.alpha(Settings.foreground, rowVolumenHover.containsMouse ? 0.12 : 0.07)
            Behavior on color { ColorAnimation { duration: 130 } }
          }

          LevelSlider {
            id: volumeSlider
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.rightMargin: 68
            anchors.verticalCenter: parent.verticalCenter
            value: Audio.volumePct
            iconGlyph: panel.volumeGlyph
            iconColor: Audio.muted ? Settings.muted : Settings.foreground
            onChanged: (v) => Audio.setVolume(v)
            onSettingsRequested: panel.host.setView("sonido")
            // Clic en el icono: silenciar / reactivar el volumen.
            onIconClicked: Audio.setMuted(!Audio.muted)
          }

          MouseArea {
            id: rowVolumenHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: panel.host.setView("sonido")
          }

          // › decorativo (ver nota de la fila de brillo).
          Item {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            anchors.rightMargin: 16
            width: 36

            Rectangle {
              anchors.centerIn: parent
              width: 24
              height: 24
              radius: 12
              color: Qt.alpha(Settings.foreground, 0.06)
            }

            Text {
              anchors.centerIn: parent
              text: "›"
              font.pixelSize: 14
              color: Qt.alpha(Settings.muted, 0.75)
              textFormat: Text.PlainText
            }
          }
        }
      }
      // ══════════════════════════════════════════════════════════════════════
      //  BATERÍA — una lectura, no un mando
      // ══════════════════════════════════════════════════════════════════════
      //
      // Va abajo, fuera de la rejilla, y NO es una ficha más: las fichas de
      // arriba se tocan (encienden, apagan o abren una hoja) y por eso llevan
      // píldora, hover y chevron; la batería no se toca. Meterla en la rejilla
      // sería prometer un clic que no pasa.
      //
      // El rediseño le da jerarquía de DATO sin vestirla de control: tapa de
      // icono (como los sliders y las cabeceras de las hojas), el número grande
      // y una barra de nivel que es la lectura continua. El color lo manda
      // `Theme.batteryColor` (el mismo del arco de la isla), así que número,
      // barra y arco no pueden contradecirse. El detalle del aspecto vive en
      // BatteryIndicator.qml.
      //
      // `visible` la oculta si no hay batería (`Battery.present` falso en un
      // sobremesa): un "0 %" colgado ahí abajo sería mentira.
      BatteryIndicator {
        width: parent.width
        visible: Battery.present
      }
   }

  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Wi‑Fi (hoja de la ficha Wi‑Fi)
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "wifi"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Wi‑Fi"
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    // Columna superior: héroe + datos + «Avanzado». La lista de redes se ancla
    // DEBAJO (ver el contenedor de la lista), así que no hay márgenes mágicos:
    // cuando aparece o desaparece una fila —los datos solo con conexión, el
    // «Avanzado» solo con Wi‑Fi conectado— la lista se recoloca sola.
    Column {
      id: wifiTop
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      spacing: 14

      SheetHero {
        glyph: Glyphs.wifiHigh
        glyphFont: Theme.fontPhosphor
        on: Network.radioOn
        title: "Wi‑Fi"
        subtitle: {
          if (!Network.radioOn) return Lang.tr("wifi.sheet.off")
          if (Network.connected && Network.ssid !== "") return Lang.trf("wifi.sheet.connected", { s: Network.ssid })
          if (Network.connected) return Lang.tr("wifi.sheet.on")
          return Lang.tr("wifi.sheet.disconnected")
        }
        showSwitch: true
        switchChecked: Network.radioOn
        onToggled: Network.toggleWifi()
      }


    }

    // ── Lista de redes (SIN card: el contenedor solo ancla) ──────────────────
    // Antes esta Rectangle era la tarjeta gris que enmarcaba la lista. Ahora es
    // un Item transparente que conserva los anclajes: las filas se dibujan
    // directamente sobre la burbuja (superficie solo al hover + separador),
    // que es como Android lista sobre el fondo del shade.
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: wifiTop.bottom
      anchors.bottom: parent.bottom
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      anchors.topMargin: 8
      anchors.bottomMargin: 14

      // Cabecera: etiqueta + acción de escaneo.
      Item {
        id: wifiCardHead
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 40
        visible: Network.radioOn

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 14
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("wifi.title")
          font.pixelSize: 12
          font.weight: Font.DemiBold
          color: Qt.alpha(Settings.muted, 0.95)
          textFormat: Text.PlainText
        }

        TextButton {
          anchors.right: parent.right
          anchors.rightMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          text: Lang.tr("wifi.search")
          color: Settings.accent
          visible: Network.radioOn
          onClicked: Network.rescan()
        }
      }

      ListView {
        id: wifiList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 40
        anchors.bottomMargin: 4
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        clip: true
        spacing: 0
        boundsBehavior: Flickable.StopAtBounds
        visible: Network.radioOn
        model: Network.networks

        // ── Pie: redes GUARDADAS que no están a la vista ────────────────────
        // Se pinta al final de la lista (se desplaza con ella) y abre el IPv4
        // del perfil guardado SIN conectarse —lo mismo que el engranaje de las
        // redes visibles—. Clic en la fila y engranaje hacen lo mismo: aquí no
        // se "conecta", porque la red no está en el escaneo y forzarlo solo
        // daría un error a medias. Altura escrita a mano (cabecera + 54/fila) en
        // vez de `childrenRect`, que se metería en bucle con un hijo oculto.
        footer: Column {
          id: wifiSaved
          width: wifiList.width
          readonly property bool any: panel.wifiSavedRows.length > 0
          height: any ? 30 + panel.wifiSavedRows.length * 54 : 0
          visible: any
          spacing: 0

          Item {
            width: parent.width
            height: 30

            Text {
              anchors.left: parent.left
              anchors.leftMargin: 14
              anchors.verticalCenter: parent.verticalCenter
              text: Lang.tr("wifi.saved.title")
              font.pixelSize: 12
              font.weight: Font.DemiBold
              color: Qt.alpha(Settings.muted, 0.95)
              textFormat: Text.PlainText
            }

            Text {
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.verticalCenter: parent.verticalCenter
              text: String(panel.wifiSavedRows.length)
              font.pixelSize: 11
              color: Qt.alpha(Settings.muted, 0.75)
              textFormat: Text.PlainText
            }
          }

          Repeater {
            model: panel.wifiSavedRows
            delegate: Item {
              id: savedRow
              required property var modelData
              required property int index
              readonly property string ssid: String(modelData)
              // Ancho de las acciones de la derecha (olvidar + engranaje), para
              // que el texto ceda ESE sitio sin referenciarse por id a un
              // elemento declarado más abajo (un id adelantado da ReferenceError
              // al cargar, que es el mismo problema que ya tuvo `gearBtn`).
              //   26 (olvidar) + 4 (hueco) + 26 (engranaje) + 10 (margen derecho)
              readonly property int actionsW: 66
              // Olvidar borra el perfil de NetworkManager Y CON ÉL la contraseña
              // almacenada: es irreversible, así que pide confirmación. El primer
              // clic arma (el icono pasa a ✓ y la frase de la fila cambia), el
              // segundo borra. Se desarma solo a los pocos segundos, así que no
              // queda nada pillado si te vas sin confirmar.
              property bool confirming: false

              Timer {
                id: confirmTimer
                interval: 4000
                onTriggered: savedRow.confirming = false
              }

              // Misma altura que una fila de la lista de arriba: la sección no
              // debe tener un ritmo distinto del resto.
              width: wifiSaved.width
              height: 54

              Rectangle {
                anchors.fill: parent
                radius: 14
                color: savedArea.containsMouse ? panel.surfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
              }

              Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: panel.divider
                visible: savedRow.index !== panel.wifiSavedRows.length - 1
              }

              Column {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: savedRow.actionsW
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3

                Text {
                  width: parent.width
                  text: savedRow.ssid
                  font.pixelSize: 14
                  color: Settings.foreground
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }

                Text {
                  width: parent.width
                  text: savedRow.confirming
                    ? Lang.tr("wifi.saved.confirm") : Lang.tr("wifi.saved.sub")
                  font.pixelSize: 11
                  color: savedRow.confirming
                    ? Settings.accent : Qt.alpha(Settings.muted, 0.9)
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
              }

              // Va DESPUÉS de `savedArea`, así que el clic es suyo (los dos
              // abren lo mismo, pero el engranaje es la pista de dónde están
              // los ajustes de esa red). Pinchar la fila además DESARMA un
              // olvidar pendiente: si vas a otra cosa, no lo dejas armado.
              MouseArea {
                id: savedArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  savedRow.confirming = false
                  savedRow.openIpv4()
                }
              }

              // Acciones de la fila: olvidar + ajustes. El olvidar va a la
              // IZQUIERDA del engranaje para que no quede pegado al borde.
              Row {
                id: savedActions
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Item {
                  id: savedForget
                  width: 26
                  height: 26

                  Rectangle {
                    anchors.fill: parent
                    radius: 13
                    color: savedRow.confirming
                      ? Qt.alpha(Settings.accent, Theme.selectBg)
                      : (forgetArea.containsMouse
                        ? Qt.alpha(Settings.foreground, 0.12) : "transparent")
                    border.color: savedRow.confirming
                      ? Qt.alpha(Settings.accent, Theme.selectBorder) : "transparent"
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 120 } }
                  }

                  // Armando: ✓ en Phosphor (la paleta de glifos de Phosphor ya
                  // se usa en la hoja); en reposo, la papelera md-delete.
                  Text {
                    anchors.centerIn: parent
                    text: savedRow.confirming ? Glyphs.check : Glyphs.mdDelete
                    font.family: savedRow.confirming
                      ? Theme.fontPhosphor : Theme.fontSymbols
                    font.pixelSize: 14
                    color: savedRow.confirming
                      ? Settings.accent
                      : (forgetArea.containsMouse
                        ? Qt.alpha(Settings.foreground, 0.95) : Qt.alpha(Settings.muted, 0.85))
                    Behavior on color { ColorAnimation { duration: 120 } }
                    textFormat: Text.PlainText
                  }

                  MouseArea {
                    id: forgetArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: savedRow.doForget()
                  }
                }

                Item {
                  id: savedGear
                  width: 26
                  height: 26

                  Rectangle {
                    anchors.fill: parent
                    radius: 13
                    color: savedGearArea.containsMouse
                      ? Qt.alpha(Settings.foreground, 0.12) : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }
                  }

                  Text {
                    anchors.centerIn: parent
                    text: Glyphs.mdSettings
                    font.family: Theme.fontSymbols
                    font.pixelSize: 14
                    color: savedGearArea.containsMouse
                      ? Settings.foreground : Qt.alpha(Settings.muted, 0.9)
                    textFormat: Text.PlainText
                  }

                  MouseArea {
                    id: savedGearArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: savedRow.openIpv4()
                  }
                }
              }

              // Ajustes IPv4 de ESTE perfil guardado (sin conectarse a él: el
              // editor lee el perfil y, al no estar activo, «Aplicar» solo
              // guarda; ver `Network.applyNeedsUp`).
              function openIpv4(): void {
                panel.redOrigin = "wifi"
                panel.redProfile = savedRow.ssid
                panel.host.setView("red")
              }

              // Olvidar en DOS pasos (ver `confirming` arriba): el primer clic
              // arma, el segundo borra el perfil de NetworkManager. Borrar es
              // irreversible —con el perfil va la contraseña guardada—, así que
              // no puede pasar por un solo clic accidental: tampoco si el ratón
              // se queda encima, que no dispara nada.
              function doForget(): void {
                if (!savedRow.confirming) {
                  savedRow.confirming = true
                  confirmTimer.restart()
                  return
                }
                confirmTimer.stop()
                savedRow.confirming = false
                Network.forget(savedRow.ssid)
              }
            }
          }
        }

        delegate: Item {
          id: row
          required property string ssid
          required property int signal
          required property bool secured
          required property bool inUse
          required property int bars
          required property int index

          // ¿Ya guardada (tiene contraseña almacenada en NetworkManager)?
          // Binding directo sobre `savedWifiProfiles` para que se reevalúe cuando
          // llega la lista de perfiles guardados (si no, la fila se queda con el
          // valor de la primera pasada y pide la contraseña aunque ya esté guardada).
          property bool saved: Network.savedWifiProfiles.indexOf(ssid) >= 0
          // Fila desplegada pidiendo la contraseña de una red nueva protegida.
          property bool expanded: false
          property bool showPass: false

          // Ancho del botón de ajustes (engranaje) de ESTA red: solo si está
          // guardada y no está desplegada pidiendo contraseña. Se calcula UNA vez
          // y lo consultan tanto el texto (que cede justo ese sitio) como el
          // propio botón, así no hay dos sitios que puedan discrepar.
          readonly property int gearW: saved && !expanded ? 30 : 0

          width: wifiList.width
          height: row.expanded ? (row.failed ? 146 : 116) : 60

          // ── Estado de feedback de esta fila ─────────────────────────────────
          property bool failed: Network.lastErrorSsid === ssid && Network.lastError !== ""

          function toggleConnect(): void {
            if (row.expanded) {
              row.expanded = false
              return
            }
            if (row.inUse) {
              Network.disconnect()
              return
            }
            if (row.failed) {
              row.unfoldPassword()
              return
            }
            if (!row.secured) {
              Network.connectTo(row.ssid)
              return
            }
            if (row.saved) {
              Network.connectTo(row.ssid)
              return
            }
            row.unfoldPassword()
          }

          function unfoldPassword(): void {
            row.expanded = true
            row.showPass = false
            passField.text = ""
            passField.forceActiveFocus()
          }

          function connectWithPassword(): void {
            var pw = passField.text
            if (pw === "") return
            Network.connectTo(row.ssid, pw)
          }

          Connections {
            target: Network
            function onLastErrorSsidChanged(): void {
              if (Network.lastErrorSsid === row.ssid && !row.inUse && !row.expanded) {
                row.unfoldPassword()
              }
            }
          }

          Component.onCompleted: {
            if (row.failed && !row.inUse && !row.expanded) row.expanded = true
          }

          onInUseChanged: if (row.inUse) row.expanded = false

          // Fondo de fila + hover. Sin la card que antes enmarcaba la lista,
          // la fila solo se pinta al pasar el ratón (o al desplegarse para
          // pedir contraseña); en reposo manda el separador.
          Rectangle {
            anchors.fill: parent
            radius: 14
            color: row.expanded
              ? panel.surface
              : (netArea.containsMouse ? panel.surfaceHover : "transparent")
            Behavior on color { ColorAnimation { duration: 120 } }
          }

          // Separador entre filas (se oculta al desplegar y en la última).
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 59
            height: 1
            color: panel.divider
            visible: !row.expanded && row.index !== wifiList.count - 1
          }

          // ── Zona superior (60 px): señal + nombre + acción ─────────────────
          Item {
            anchors.fill: parent
            anchors.topMargin: 0
            height: 60

            MouseArea {
              id: netArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: row.toggleConnect()
            }

            // Caja con barras de señal.
            Rectangle {
              id: sigBox
              anchors.left: parent.left
              anchors.leftMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              width: 36
              height: 36
              radius: 18
              color: row.inUse
                ? Qt.alpha(Settings.accent, 0.15)
                : Qt.alpha(Settings.foreground, 0.06)
              Behavior on color { ColorAnimation { duration: 160 } }

              Item {
                anchors.centerIn: parent
                width: 17
                height: 17
                Repeater {
                  model: 4
                  delegate: Rectangle {
                    width: 3
                    height: [5, 9, 13, 17][index]
                    radius: 1.5
                    color: index < row.bars
                      ? Settings.accent
                      : Qt.alpha(Settings.muted, 0.35)
                    x: index * 5
                    y: 17 - height
                  }
                }
              }
            }

            Column {
              id: infoCol
              anchors.left: sigBox.right
              anchors.leftMargin: 12
              anchors.right: actionBtn.left
              anchors.rightMargin: 8 + row.gearW
              anchors.verticalCenter: parent.verticalCenter
              spacing: 3

              Text {
                text: row.ssid
                font.pixelSize: 14
                font.weight: row.inUse ? Font.DemiBold : Font.Normal
                color: Settings.foreground
                elide: Text.ElideRight
                width: parent.width
                textFormat: Text.PlainText
              }

              Row {
                spacing: 5
                Text {
                  visible: row.secured
                  text: String.fromCodePoint(0xE2FA) // ph-lock (Phosphor-Bold)
                  font.family: Theme.fontPhosphor
                  font.pixelSize: 10
                  color: Qt.alpha(Settings.muted, 0.9)
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                }
                Text {
                  text: (row.secured ? "Protegida" : "Abierta") + " · " + row.signal + "%"
                  font.pixelSize: 11
                  color: Settings.muted
                  textFormat: Text.PlainText
                }
              }
            }

            // Ajustes de ESTA red (solo si ya está GUARDADA): abre su IPv4 sin
            // necesidad de conectarse a ella. Va pegado a la acción de conectar,
            // y con ancho 0 cuando no hay engranaje el nombre no pierde sitio.
            // Va DESPUÉS de `netArea`, así que se queda el clic para sí.
            Item {
              id: gearBtn
              anchors.right: actionBtn.left
              anchors.verticalCenter: parent.verticalCenter
              width: row.gearW
              height: 30
              clip: true

              Rectangle {
                anchors.centerIn: parent
                width: 26
                height: 26
                radius: 13
                color: gearArea.containsMouse ? Qt.alpha(Settings.foreground, 0.12) : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                  anchors.centerIn: parent
                  text: Glyphs.mdSettings
                  font.family: Theme.fontSymbols
                  font.pixelSize: 14
                  color: gearArea.containsMouse ? Settings.foreground : Qt.alpha(Settings.muted, 0.9)
                  textFormat: Text.PlainText
                }
              }

              MouseArea {
                id: gearArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  panel.redOrigin = "wifi"
                  panel.redProfile = row.ssid
                  panel.host.setView("red")
                }
              }
            }

            Item {
              id: actionBtn
              anchors.right: parent.right
              anchors.rightMargin: 12
              anchors.verticalCenter: parent.verticalCenter
              width: 96
              height: 28

              Rectangle {
                anchors.fill: parent
                radius: 14
                visible: row.inUse
                color: Qt.alpha(Settings.accent, netArea.containsMouse ? 0.22 : 0.16)
                border.color: Qt.alpha(Settings.accent, 0.4)
                border.width: 1
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                  anchors.centerIn: parent
                  text: row.inUse ? "Desconectar" : "Conectado"
                  color: Settings.accent
                  font.pixelSize: 11
                  font.weight: Font.DemiBold
                  textFormat: Text.PlainText
                }
              }

              TextButton {
                id: connectBtn
                anchors.centerIn: parent
                visible: !row.inUse
                text: row.expanded ? "Cancelar" : "Conectar"
                color: Qt.alpha(Settings.muted, 0.9)
                onClicked: row.toggleConnect()
              }
            }
          }

          // ── Zona de contraseña (visible al desplegar una red protegida) ────
          Item {
            id: passZone
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 64
            height: row.failed ? 78 : 48
            visible: row.expanded
            enabled: row.expanded

            Rectangle {
              id: passBox
              anchors.left: parent.left
              anchors.leftMargin: 58
              anchors.top: parent.top
              anchors.topMargin: 8
              width: 200
              height: 32
              radius: 16
              color: Qt.alpha(Settings.foreground, passField.activeFocus ? 0.09 : 0.05)
              border.color: Qt.alpha(Settings.accent, passField.activeFocus ? 0.55 : 0.18)
              border.width: 1
              Behavior on border.color { ColorAnimation { duration: 120 } }

              TextInput {
                id: passField
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: eyeIcon.left
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                echoMode: row.showPass ? TextInput.Normal : TextInput.Password
                passwordCharacter: "\u2022"
                color: Settings.foreground
                selectionColor: Qt.alpha(Settings.accent, 0.4)
                selectedTextColor: Settings.foreground
                font.pixelSize: 12
                clip: true
                Keys.onReturnPressed: row.connectWithPassword()
              }

              Text {
                id: eyeIcon
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: row.showPass
                  ? String.fromCodePoint(0xE224) // ph-eye-slash
                  : String.fromCodePoint(0xE220) // ph-eye
                font.family: Theme.fontPhosphor
                font.pixelSize: 13
                color: row.showPass ? Settings.accent : Qt.alpha(Settings.muted, 0.9)
                textFormat: Text.PlainText

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: row.showPass = !row.showPass
                }
              }
            }

            TextButton {
              anchors.left: passBox.right
              anchors.leftMargin: 10
              anchors.top: passBox.top
              height: 32
              text: Lang.tr("wifi.connect")
              onClicked: row.connectWithPassword()
            }

            Text {
              id: errorLabel
              anchors.left: passBox.left
              anchors.right: parent.right
              anchors.rightMargin: 12
              anchors.top: passBox.bottom
              anchors.topMargin: 6
              visible: row.failed
              text: row.failed ? Network.lastError : ""
              font.pixelSize: 10
              color: "#e06666"
              elide: Text.ElideRight
              textFormat: Text.PlainText
            }
          }
        }
      }

      // Aviso cuando el radio está apagado (la lista está oculta).
      Text {
        visible: !Network.radioOn
        anchors.centerIn: parent
        text: Lang.tr("wifi.needRadio")
        font.pixelSize: 12
        color: Settings.muted
        textFormat: Text.PlainText
      }

      // Aviso cuando no hay redes visibles.
      Text {
        visible: Network.radioOn && Network.networks.count === 0
        anchors.centerIn: parent
        text: Lang.tr("wifi.none")
        font.pixelSize: 12
        color: Settings.muted
        textFormat: Text.PlainText
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Red cableada (hoja de la ficha «Cable»)
  //  - Héroe: icono de cable + nombre de la conexión. NO lleva interruptor: el
  //    cable no se "apaga" como una radio; lo que se maneja es su IP.
  //  - Datos actuales: interfaz, método, dirección EN VIVO, puerta de enlace y DNS.
  //  - Un enlace: "Avanzado ›" (IP estática/DHCP) de ESTA conexión cableada,
  //    aunque sea el Wi‑Fi el que lleve el tráfico. El Wi‑Fi tiene su propia
  //    ficha en el panel, así que ya no hace falta un atajo aquí.
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "wired"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: Lang.tr("net.wired.title")
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    Flickable {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.bottomMargin: 16
      clip: true
      contentHeight: wiredCol.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: wiredCol
        width: parent.width
        spacing: 14

        SheetHero {
          glyph: Glyphs.ethernet
          glyphFont: Theme.fontSymbols
          on: Network.ethernet
          title: Network.activeConnection !== ""
            ? Network.activeConnection
            : (Network.ethernet ? Lang.tr("net.wired.on") : Lang.tr("net.wired.off"))
          subtitle: Network.activeConnection !== "" && Network.ethernet
            ? Lang.tr("net.wired.on") : ""
        }

        SheetGroup {
          label: Lang.tr("net.sec.data")
          Repeater {
            model: panel.netInfoRows
            delegate: SheetRow {
              required property var modelData
              required property int index
              label: modelData.label
              value: modelData.value
              divider: index < panel.netInfoRows.length - 1
            }
          }
        }

        SheetGroup {
          label: Lang.tr("net.sec.settings")
          SheetRow {
            glyph: panel.advancedGlyph
            label: Lang.tr("net.advanced")
            chevron: true
            divider: false
            onActivated: {
              panel.redOrigin = "wired"
              panel.redProfile = ""
              panel.host.setView("red")
            }
          }
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Ajustes IPv4 (IP estática / DHCP) de la conexión DEL ORIGEN
  //  - Conmutador de método en dos píldoras: Automático (DHCP) / Manual.
  //  - En Manual aparecen los campos (dirección/prefijo, puerta de enlace y DNS),
  //    rellenos con lo GUARDADO en el perfil al terminar la lectura.
  //  - "Aplicar" guarda el perfil y REACTIVA la conexión (nmcli con up): el
  //    cambio de IP no se aplica a una conexión ya activa sin reiniciarla, y eso
  //    en Wi‑Fi es un reconecte breve.
  //  - `redOrigin` ("wifi"/"wired") decide QUÉ conexión se edita: se abre desde
  //    el «Avanzado» de cada hoja y cada una apunta a la suya (ver `editTarget`
  //    en Network.qml).
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    id: ipv4View
    anchors.fill: parent
    visible: panel.view === "red"

    // Método elegido en la UI (la píldora). Se sincroniza con lo guardado al
    // terminar la lectura y lo cambia el usuario al pulsar la otra píldora.
    property bool manual: false
    property string localError: ""

    Connections {
      target: Network
      function onIpv4LoadedChanged(): void {
        if (!Network.ipv4Loaded) return
        ipv4View.manual = Network.ipv4Manual
        ipv4View.localError = ""
        fieldAddr.inputText = Network.ipv4Address
        fieldGw.inputText = Network.ipv4Gateway
        fieldDns.inputText = Network.ipv4Dns
      }
    }

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: Lang.tr("ipv4.title")
      showClose: true
      onBack: () => panel.host.setView(panel.redOrigin)
      onClose: panel.host.collapse()
    }

    Flickable {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.bottomMargin: 16
      clip: true
      contentHeight: ipv4Col.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: ipv4Col
        width: parent.width
        spacing: 12

        // Qué conexión se está editando (nombre + interfaz). Un perfil GUARDADO
        // al que no estás conectado no tiene interfaz: se dice tal cual, en vez
        // de un paréntesis vacío.
        Text {
          width: parent.width
          text: {
            if (Network.activeConnection === "") return Lang.tr("net.noactive")
            if (Network.activeConnectionDevice === "")
              return Lang.trf("ipv4.forConnOff", { c: Network.activeConnection })
            return Lang.trf("ipv4.forConn",
              { c: Network.activeConnection, d: Network.activeConnectionDevice })
          }
          font.pixelSize: 12
          color: Settings.muted
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        // Conmutador de método.
        Row {
          width: parent.width
          spacing: 8
          Repeater {
            model: [
              { manual: false, label: Lang.tr("ipv4.auto"), hint: Lang.tr("ipv4.autoHint") },
              { manual: true, label: Lang.tr("ipv4.manual"), hint: Lang.tr("ipv4.manualHint") }
            ]
            delegate: Item {
              id: methodOpt
              required property var modelData
              readonly property bool selected: ipv4View.manual === modelData.manual
              width: (parent.width - 8) / 2
              height: 54

              Rectangle {
                anchors.fill: parent
                radius: 18
                color: methodOpt.selected
                  ? Qt.alpha(Settings.accent, Theme.selectBg) : panel.surface
                border.color: methodOpt.selected
                  ? Qt.alpha(Settings.accent, Theme.selectBorder) : "transparent"
                border.width: 1
                Behavior on color { ColorAnimation { duration: 130 } }
              }

              Column {
                anchors.centerIn: parent
                spacing: 2
                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: methodOpt.modelData.label
                  font.pixelSize: 12
                  font.weight: Font.DemiBold
                  color: methodOpt.selected ? Settings.accent : Settings.foreground
                  textFormat: Text.PlainText
                }
                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: methodOpt.modelData.hint
                  font.pixelSize: 10
                  color: Settings.muted
                  textFormat: Text.PlainText
                }
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ipv4View.manual = methodOpt.modelData.manual
              }
            }
          }
        }

        // Campos (solo en Manual). Se ocultan por completo en Automático.
        Column {
          width: parent.width
          spacing: 10
          visible: ipv4View.manual

          NetField {
            id: fieldAddr
            width: parent.width
            label: Lang.tr("ipv4.address")
            placeholder: "192.168.1.50/24"
          }
          NetField {
            id: fieldGw
            width: parent.width
            label: Lang.tr("ipv4.gateway")
            placeholder: "192.168.1.1"
          }
          NetField {
            id: fieldDns
            width: parent.width
            label: Lang.tr("ipv4.dns")
            placeholder: "1.1.1.1, 8.8.8.8"
          }
        }

        // Nota explicativa. Con la conexión ACTIVA el cambio la reinicia; en un
        // perfil guardado que no está conectado solo se guarda, y se aplicará al
        // conectarse — decirlo evita pensar que «Aplicar» no hizo nada.
        Text {
          width: parent.width
          text: Network.applyNeedsUp ? Lang.tr("ipv4.note") : Lang.tr("ipv4.noteOff")
          font.pixelSize: 10
          color: Qt.alpha(Settings.muted, 0.85)
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        // Error de la última aplicación (o validación local).
        Text {
          width: parent.width
          visible: ipv4View.localError !== "" || Network.netError !== ""
          text: ipv4View.localError !== "" ? ipv4View.localError : Network.netError
          font.pixelSize: 11
          color: "#e06666"
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        // Aplicar.
        Item {
          width: parent.width
          height: 32

          TextButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Network.netBusy ? Lang.tr("ipv4.applying") : Lang.tr("ipv4.apply")
            color: Settings.accent
            opacity: enabled ? 1 : 0.5
            enabled: !Network.netBusy && Network.activeConnection !== ""
            onClicked: {
              ipv4View.localError = ""
              if (ipv4View.manual && fieldAddr.inputText.trim() === "") {
                ipv4View.localError = Lang.tr("ipv4.needAddress")
                return
              }
              if (ipv4View.manual)
                Network.applyIpv4(true, fieldAddr.inputText.trim(),
                  fieldGw.inputText.trim(), fieldDns.inputText.trim())
              else
                Network.applyIpv4(false, "", "", "")
            }
          }
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Bluetooth (hoja del clic derecho en el tile)
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "bluetooth"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Bluetooth"
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    SheetHero {
      anchors.top: parent.top
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      glyph: panel.anyBluetoothConnected ? Glyphs.bluetoothConnected : Glyphs.bluetooth
      glyphFont: Theme.fontPhosphor
      on: panel.bluetoothEnabled
      title: "Bluetooth"
      subtitle: panel.bluetoothPresent
        ? (panel.bluetoothEnabled
            ? (panel.anyBluetoothConnected ? "Conectado" : "Activado")
            : "Apagado")
        : "Sin adaptador Bluetooth"
      showSwitch: true
      switchChecked: panel.bluetoothEnabled
      switchEnabled: panel.bluetoothPresent
      onToggled: panel.toggleBluetooth()
    }

    // ── Lista de dispositivos (SIN card, como la de redes) ──────────────────
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      anchors.topMargin: 136
      anchors.bottomMargin: 14

      // Cabecera: etiqueta + escaneo temporal.
      Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 40
        visible: panel.bluetoothEnabled

        Text {
          anchors.left: parent.left
          anchors.leftMargin: 14
          anchors.verticalCenter: parent.verticalCenter
          text: panel.btStatusText
          font.pixelSize: 12
          font.weight: Font.DemiBold
          color: Qt.alpha(Settings.muted, 0.95)
          textFormat: Text.PlainText
        }

        TextButton {
          anchors.right: parent.right
          anchors.rightMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          text: btScan.scanning ? "Detener" : "Buscar"
          onClicked: btScan.scanning ? btScan.stop() : btScan.start()
        }
      }

      ListView {
        id: btList
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 40
        anchors.bottomMargin: 4
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        clip: true
        visible: panel.bluetoothEnabled
        spacing: 0
        boundsBehavior: Flickable.StopAtBounds
        model: Bluetooth.devices

        delegate: Item {
          id: device
          required property var modelData
          required property int index
          width: btList.width
          height: 60

          // Fondo de fila + hover (mismo criterio que la lista de redes).
          Rectangle {
            anchors.fill: parent
            radius: 14
            color: devArea.containsMouse ? panel.surfaceHover : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
          }

          // Separador (se oculta en la última).
          Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 59
            height: 1
            color: panel.divider
            visible: index !== btList.count - 1
          }

          MouseArea {
            id: devArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: BtState.primaryAction(modelData)
          }

          Rectangle {
            id: devBox
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36
            radius: 18
            color: modelData && modelData.connected
              ? Qt.alpha(Settings.accent, 0.15)
              : Qt.alpha(Settings.foreground, 0.06)
            Behavior on color { ColorAnimation { duration: 160 } }

            BluetoothGlyph {
              anchors.centerIn: parent
              width: 20
              height: 20
              connected: modelData ? modelData.connected : false
            }
          }

          Column {
            id: devCol
            anchors.left: devBox.right
            anchors.leftMargin: 12
            anchors.right: actionsRow.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Text {
              text: modelData ? (modelData.name || modelData.deviceName || modelData.address) : ""
              font.pixelSize: 14
              font.weight: modelData && modelData.connected ? Font.DemiBold : Font.Normal
              color: Settings.foreground
              elide: Text.ElideRight
              width: parent.width
              textFormat: Text.PlainText
            }
            Text {
              text: panel.deviceStateText(modelData)
              font.pixelSize: 11
              color: Settings.muted
              textFormat: Text.PlainText
            }
          }

          Row {
            id: actionsRow
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            TextButton {
              text: Lang.tr("net.forget")
              color: Qt.alpha(Settings.muted, 0.85)
              visible: modelData && modelData.paired
              onClicked: {
                if (modelData) modelData.forget()
              }
            }
            TextButton {
              text: panel.deviceButtonText(modelData)
              color: modelData && modelData.connected ? Settings.accent : Qt.alpha(Settings.muted, 0.85)
              onClicked: {
                if (modelData) panel.devicePrimaryAction(modelData)
              }
            }
          }
        }
      }

      // Aviso cuando el adaptador está apagado (la card sigue visible).
      Text {
        visible: !panel.bluetoothEnabled
        anchors.centerIn: parent
        text: Lang.tr("bt.needOn")
        font.pixelSize: 12
        color: Settings.muted
        textFormat: Text.PlainText
      }

      // Lista vacía: guía en vivo (el escaneo es continuo mientras la hoja
      // está abierta, así que esto ayuda solo cuando aún no hay nada).
      Item {
        anchors.fill: btList
        visible: btList.count === 0 && panel.bluetoothEnabled

        Column {
          anchors.centerIn: parent
          spacing: 6
          width: parent.width - 40

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: btScan.scanning ? Lang.tr("bt.scanDevices") : Lang.tr("bt.pressSearch")
            font.pixelSize: 12
            color: Settings.muted
            textFormat: Text.PlainText
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Lang.tr("bt.pairHint")
            font.pixelSize: 11
            color: Qt.alpha(Settings.muted, 0.8)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
          }
        }
      }
    }

    // Sin adaptador Bluetooth: aviso (cuando está apagado pero presente, el
    // héroe de arriba ya muestra el estado y el interruptor para activarlo).
    Item {
      anchors.centerIn: parent
      width: parent.width
      visible: !panel.bluetoothPresent

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        text: Lang.tr("bt.noAdapter")
        font.pixelSize: 12
        color: Settings.muted
        textFormat: Text.PlainText
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Pantalla (hoja del clic derecho en el slider de brillo)
  //  - Cabecera con el brillo actual y grupo «Brillo» con su deslizador.
  //  - Un grupo por monitor con sus presets de zoom (aumento, en runtime).
  //  - «Luz nocturna ›» abre SU hoja: no se repite el bloque aquí.
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "brillo"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Pantalla"
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    Flickable {
      id: screenSheet
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.bottomMargin: 14
      clip: true
      contentHeight: screenCol.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: screenCol
        width: parent.width
        spacing: 14

        SheetHero {
          glyph: panel.monitorGlyph
          glyphFont: Theme.fontSymbols
          title: "Pantalla"
          subtitle: Math.round(Brightness.level) + " %"
        }

        SheetGroup {
          label: Lang.tr("screen.brightness")
          visible: Brightness.maxBrightness > 0

          Item {
            width: parent.width
            height: 60

            LevelSlider {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: 16
              anchors.rightMargin: 16
              value: Math.round(Brightness.level)
              iconGlyph: panel.brightnessGlyph
              interactive: Brightness.maxBrightness > 0
              onChanged: (v) => Brightness.setLevel(v)
            }
          }
        }

        // Un grupo por monitor: su nombre como rótulo y el zoom debajo.
        Repeater {
          model: Monitors.outputs
          delegate: SheetGroup {
            id: monGroup
            required property var modelData
            label: modelData.label

            Item {
              width: parent.width
              height: 60

              Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 8

                Repeater {
                  model: Monitors.scalePresets
                  delegate: Item {
                    id: scalePill
                    required property var modelData
                    readonly property bool near:
                      Math.abs(monGroup.modelData.scale - modelData) < 0.01
                    width: (parent.width - 24) / 4
                    height: 38

                    Rectangle {
                      anchors.fill: parent
                      radius: 19
                      color: scalePill.near
                        ? Qt.alpha(Settings.accent, Theme.selectBg)
                        : Qt.alpha(Settings.foreground, 0.08)
                    }

                    Text {
                      anchors.centerIn: parent
                      text: panel.fmtScale(scalePill.modelData)
                      font.pixelSize: 12
                      font.weight: Font.DemiBold
                      color: scalePill.near ? Settings.accent : Settings.foreground
                      textFormat: Text.PlainText
                    }

                    MouseArea {
                      anchors.fill: parent
                      onClicked: Monitors.setScale(monGroup.modelData.name, scalePill.modelData)
                    }
                  }
                }
              }
            }
          }
        }

        SheetGroup {
          SheetRow {
            label: Lang.tr("night.title")
            value: NightLight.enabled
              ? Math.round(NightLight.intensity) + " %"
              : Lang.tr("tile.off")
            chevron: true
            divider: false
            onActivated: panel.host.setView("night")
          }
        }
      }
    }
  }


  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Luz nocturna (hoja del clic derecho en su tile)
  //  - Card única: interruptor + slider de intensidad + presets.
  //  (La misma card vive también en la hoja Pantalla.)
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "night"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Luz nocturna"
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    Column {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      spacing: 14

      SheetHero {
        iconSource: "moon-stars.svg"
        on: NightLight.enabled
        tint: Settings.accent
        title: Lang.tr("night.title")
        subtitle: NightLight.enabled ? Math.round(NightLight.intensity) + " %" : Lang.tr("tile.off")
        showSwitch: true
        switchChecked: NightLight.enabled
        onToggled: NightLight.toggle()
      }

      SheetGroup {
        label: Lang.tr("night.intensity")

        Item {
          width: parent.width
          height: 120

          // Barra de la rampa real del compositor.
          LevelBar {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 16
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            value: Math.round(NightLight.intensity)
            onChanged: (v) => NightLight.setIntensity(v)
          }

          Row {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            width: parent.width - 32
            spacing: 8
            Repeater {
              model: NightLight.presets
              delegate: Item {
                required property var modelData
                readonly property bool near:
                  Math.abs(NightLight.intensity - modelData.value) < 5
                width: (parent.width - 16) / 3
                height: 38
                Rectangle {
                  anchors.fill: parent
                  radius: 19
                  color: parent.near
                    ? Qt.alpha(Settings.accent, Theme.selectBg)
                    : Qt.alpha(Settings.foreground, 0.08)
                }
                Text {
                  anchors.centerIn: parent
                  text: modelData.name
                  font.pixelSize: 12
                  font.weight: Font.DemiBold
                  color: parent.near ? Settings.accent : Settings.foreground
                  textFormat: Text.PlainText
                }
                MouseArea {
                  anchors.fill: parent
                  onClicked: NightLight.setIntensity(modelData.value)
                }
              }
            }
          }
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Sonido (hoja del clic derecho en el slider de volumen)
  //  - Tarjetas separadas para salida, entrada y mezclador por aplicación.
  //  - Cada nivel aparece una sola vez; el selector del dispositivo queda debajo.
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "sonido"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Sonido"
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    // Con muchos dispositivos las cards superan la altura de la hoja: columna
    // desplazable (scroll solo si el contenido no cabe).
    Flickable {
      id: soundSheet
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      clip: true
      contentHeight: soundCol.height
      boundsBehavior: Flickable.StopAtBounds

      Item {
        id: soundCol
        width: parent.width
        height: soundAppsCard.height + soundOutputCard.height
          + soundInputCard.height + 24

        // Mezclador primero: al abrir Sonido se ven las apps activas sin tener
        // que desplazar la hoja por las listas de dispositivos. El abierto/
        // cerrado de las tres tarjetas es un AJUSTE (Settings.soundAppsExpanded
        // y compañía): se guarda en settings.json y se edita desde el panel de
        // control, así que la hoja reabre como se dejó.
        SoundAppsCard {
          id: soundAppsCard
          x: 0
          y: 0
          width: parent.width
          surface: panel.surface
          surfaceFaint: panel.surfaceFaint
          divider: panel.divider
          expanded: Settings.soundAppsExpanded
          onToggleRequested: Settings.set("soundAppsExpanded", !Settings.soundAppsExpanded)
        }

        SoundEndpointCard {
          id: soundOutputCard
          x: 0
          y: soundAppsCard.height + 12
          width: parent.width
          title: Lang.tr("snd.output")
          activeLabel: panel.activeSinkLabel
          levelLabel: Audio.muted ? Lang.tr("snd.muted") : Audio.volumePct + "%"
          headerGlyph: {
            var bt = false
            for (var i = 0; i < Audio.sinks.length; i++) {
              if (Audio.sinks[i].name === Audio.defaultSinkName) {
                bt = Audio.sinks[i].name.indexOf("bluez") >= 0
                break
              }
            }
            return bt ? panel.speakerBtGlyph : panel.speakerGlyph
          }
          sliderGlyph: panel.volumeGlyph
          value: Audio.volumePct
          muted: Audio.muted
          devices: Audio.sinks
          defaultName: Audio.defaultSinkName
          expanded: Settings.soundOutputExpanded
          onToggleRequested: Settings.set("soundOutputExpanded", !Settings.soundOutputExpanded)
          onLevelChanged: (v) => Audio.setVolume(v)
          onMuteToggled: Audio.setMuted(!Audio.muted)
          onDeviceSelected: (name) => Audio.setDefaultSink(name)
        }

        SoundEndpointCard {
          id: soundInputCard
          x: 0
          y: soundOutputCard.y + soundOutputCard.height + 12
          width: parent.width
          title: Lang.tr("snd.input")
          activeLabel: panel.activeSourceLabel
          levelLabel: Audio.sourceMuted ? Lang.tr("snd.muted") : Audio.sourceVolumePct + "%"
          headerGlyph: panel.micGlyph
          sliderGlyph: panel.micGlyph
          value: Audio.sourceVolumePct
          muted: Audio.sourceMuted
          input: true
          devices: Audio.sources
          defaultName: Audio.defaultSourceName
          expanded: Settings.soundInputExpanded
          onToggleRequested: Settings.set("soundInputExpanded", !Settings.soundInputExpanded)
          onLevelChanged: (v) => Audio.setSourceVolume(v)
          onMuteToggled: Audio.setSourceMuted(!Audio.sourceMuted)
          onDeviceSelected: (name) => Audio.setDefaultSource(name)
        }

      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: Rendimiento (hoja del clic derecho en el tile)
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "power"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "Rendimiento"
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    SheetHero {
      anchors.top: parent.top
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      glyph: Glyphs.lightning
      glyphFont: Theme.fontPhosphor
      on: PowerProfile.active !== ""
      tint: panel.powerTint
      title: "Rendimiento"
      subtitle: PowerProfile.active !== "" ? PowerProfile.activeModel.desc : "Perfil no disponible"
    }

    // ── Los tres perfiles (SIN card: cada opción lleva su propia superficie) ─
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      anchors.topMargin: 136
      anchors.bottomMargin: 14

      Column {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        Repeater {
          model: PowerProfile.profiles
          delegate: Item {
            required property var modelData
            readonly property bool isActive: PowerProfile.active === modelData.id
            readonly property color tint: panel.profileColor(modelData.id)

            width: parent.width
            height: 56

            // Cada opción es su propia superficie (ya no hay card detrás): la
            // activa se tiñe del color del perfil y mantiene el borde como
            // marca de selección; las demás, superficie neutra.
            Rectangle {
              anchors.fill: parent
              radius: 18
              color: powerOpt.containsMouse
                ? panel.surfaceHover
                : (isActive ? Qt.alpha(tint, Theme.selectBg) : panel.surface)
              border.color: isActive
                ? Qt.alpha(tint, Theme.selectBorder)
                : "transparent"
              border.width: 1
              Behavior on color { ColorAnimation { duration: 140 } }
              Behavior on border.color { ColorAnimation { duration: 140 } }
            }

            MouseArea {
              id: powerOpt
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: PowerProfile.setProfile(modelData.id)
            }

            // Burbuja con el rayo del color del perfil.
            Rectangle {
              width: 34
              height: 34
              radius: 17
              anchors.left: parent.left
              anchors.leftMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              color: Qt.alpha(tint, Theme.selectBg)
              border.color: Qt.alpha(tint, Theme.selectBorder)
              border.width: 1

              Text {
                anchors.centerIn: parent
                text: Glyphs.lightning
                font.family: Theme.fontPhosphor
                font.pixelSize: 15
                color: tint
                textFormat: Text.PlainText
              }
            }

            Column {
              anchors.left: parent.left
              anchors.leftMargin: 56
              anchors.right: parent.right
              anchors.rightMargin: 44
              anchors.verticalCenter: parent.verticalCenter
              spacing: 2

              Text {
                width: parent.width
                text: modelData.name
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: isActive ? tint : Settings.foreground
                textFormat: Text.PlainText
              }
              Text {
                width: parent.width
                text: modelData.desc
                font.pixelSize: 11
                color: Settings.muted
                elide: Text.ElideRight
                textFormat: Text.PlainText
              }
            }

            // Marca de selección.
            Text {
              anchors.right: parent.right
              anchors.rightMargin: 14
              anchors.verticalCenter: parent.verticalCenter
              visible: isActive
              text: "✓"
              font.pixelSize: 15
              font.weight: Font.DemiBold
              color: tint
              textFormat: Text.PlainText
            }
          }
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  VISTA: VPN (hoja del clic derecho en su fila)
  //  - Cabecera: escudo + estado + interruptor (SheetHero).
  //  - Botón grande: dice en palabras qué va a pasar.
  //  - Grupo «Servidor» (solo con túnel) y grupo «Perfiles», cada perfil con su
  //    acción en la misma fila. Sin perfiles, la explicación de cómo importar.
  // ═══════════════════════════════════════════════════════════════════════════
  Item {
    anchors.fill: parent
    visible: panel.view === "vpn"

    PanelHeader {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      title: "VPN"
      showClose: true
      onBack: () => panel.host.setView("toggles")
      onClose: panel.host.collapse()
    }

    Flickable {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: 56
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.bottomMargin: 14
      clip: true
      contentHeight: vpnCol.implicitHeight
      boundsBehavior: Flickable.StopAtBounds

      Column {
        id: vpnCol
        width: parent.width
        spacing: 14

        SheetHero {
          glyph: Vpn.connected ? Glyphs.shieldCheck : Glyphs.shieldSlash
          glyphFont: Theme.fontPhosphor
          on: Vpn.connected
          tint: panel.ok
          title: "VPN"
          subtitle: {
            if (Vpn.viaProfile) return "Perfil " + Network.activeVpnProfile
            if (!Vpn.cliAvailable) return "Sin cliente de VPN"
            if (Vpn.busy) return Vpn.busyLabel
            if (Vpn.connected) return Vpn.server !== "" ? "Túnel por " + Vpn.server : "Conectado"
            return "Tráfico sin cifrar"
          }
          showSwitch: true
          switchChecked: Vpn.connected
          switchTint: panel.ok
          // Apagar vale con cualquier túnel; encender con el cliente de Proton.
          switchEnabled: Vpn.connected ? !Vpn.busy : (Vpn.cliAvailable && !Vpn.busy)
          onToggled: Vpn.toggle()
        }

        // Acción en palabras, para quien no lee el interruptor. Con túnel se
        // queda neutra (es la acción que se quiere menos).
        Item {
          id: vpnAction
          width: parent.width
          height: 46
          readonly property bool canAct: Vpn.connected
            ? !Vpn.busy
            : (Vpn.cliAvailable && !Vpn.busy)
          enabled: vpnAction.canAct
          opacity: enabled ? 1 : 0.5
          Behavior on opacity { NumberAnimation { duration: 150 } }
          readonly property bool disconnecting: Vpn.connected

          Rectangle {
            anchors.fill: parent
            radius: 23
            color: vpnAction.disconnecting
              ? Qt.alpha(Settings.foreground, vpnActionArea.containsMouse ? 0.13 : 0.08)
              : Qt.alpha(panel.ok, vpnActionArea.containsMouse ? 0.28 : Theme.selectBg)
            Behavior on color { ColorAnimation { duration: 140 } }
          }

          Text {
            anchors.centerIn: parent
            text: Vpn.busy
              ? Vpn.busyLabel
              : (vpnAction.disconnecting ? "Desconectar" : "Conectar")
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: vpnAction.disconnecting ? Settings.foreground : panel.ok
            textFormat: Text.PlainText
          }

          MouseArea {
            id: vpnActionArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Vpn.toggle()
          }
        }

        // ── Servidor (solo con túnel) ──────────────────────────────────────
        SheetGroup {
          visible: Vpn.connected
          label: Vpn.viaProfile ? "Perfil" : "Servidor"
          Repeater {
            model: panel.vpnInfoRows
            delegate: SheetRow {
              required property var modelData
              required property int index
              label: modelData.label
              value: modelData.value
              divider: index < panel.vpnInfoRows.length - 1
            }
          }
        }

        // ── Perfiles guardados (los importados con `nmcli con import`) ─────
        SheetGroup {
          visible: Network.vpnProfiles.count > 0
          label: Lang.tr("vpn.profiles")
          Repeater {
            model: Network.vpnProfiles
            delegate: SheetRow {
              id: vpnProfileRow
              required property string name
              required property string type
              required property bool up
              required property int index
              label: vpnProfileRow.name
              value: vpnProfileRow.up ? "Desconectar" : "Conectar"
              clickable: !Vpn.busy
              divider: index < Network.vpnProfiles.count - 1
              onActivated: Vpn.profileAction(vpnProfileRow.name, !vpnProfileRow.up)
            }
          }
        }

        Text {
          width: parent.width
          visible: Network.vpnProfiles.count > 0
          text: Lang.tr("vpn.killswitch")
          font.pixelSize: 11
          color: Settings.muted
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        // ── Cómo tener perfiles, si no hay ninguno ─────────────────────────
        // Necesario aunque la lista esté vacía: explica cómo se consigue la única
        // forma de elegir servidor con un plan gratis.
        SheetGroup {
          visible: Network.vpnProfiles.count === 0
          Item {
            width: parent.width
            height: hintCol.implicitHeight + 28

            Column {
              id: hintCol
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: 16
              spacing: 8

              Text {
                width: parent.width
                text: Lang.tr("vpn.noProfiles")
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Settings.foreground
                textFormat: Text.PlainText
              }

              Text {
                width: parent.width
                text: Lang.tr("vpn.freePlan")
                font.pixelSize: 11
                color: Settings.muted
                wrapMode: Text.WordWrap
                textFormat: Text.PlainText
              }

              Text {
                width: parent.width
                text: "nmcli con import type wireguard file NL-FREE.conf"
                font.pixelSize: 11
                font.family: "monospace"
                color: Qt.alpha(Settings.foreground, 0.85)
                wrapMode: Text.WrapAnywhere
                textFormat: Text.PlainText
              }
            }
          }
        }

        // Por qué no hay lista de países: el plan gratis no la deja elegir.
        Text {
          width: parent.width
          text: panel.vpnNote
          font.pixelSize: 11
          color: Settings.muted
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        // Error de la última acción: es un aviso, no un dato.
        Text {
          width: parent.width
          visible: Vpn.lastError !== ""
          text: Vpn.lastError
          font.pixelSize: 11
          color: Theme.danger
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }
      }
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  //  Lógica
  // ═══════════════════════════════════════════════════════════════════════════

  // Referencia única al adaptador (punto único de dependencia). El backend de
  // BlueZ lo adopta de forma asíncrona y puede volver a null si el adaptador
  // USB se reinicia (p. ej. autosuspend); todos los consumidores deben pasar
  // por aquí para no leer `Bluetooth.defaultAdapter` a pelo (TypeError).
  readonly property var bluetoothAdapter: Bluetooth.defaultAdapter

  readonly property bool bluetoothPresent: panel.bluetoothAdapter !== null
  readonly property bool bluetoothEnabled: panel.bluetoothAdapter !== null && panel.bluetoothAdapter.enabled

  readonly property bool anyBluetoothConnected: {
    var ad = panel.bluetoothAdapter
    if (ad === null) return false
    var vals = ad.devices.values
    for (var i = 0; vals && i < vals.length; i++) {
      if (vals[i] && vals[i].connected) return true
    }
    return false
  }

  readonly property string bluetoothStatusText: {
    if (!panel.bluetoothPresent) return Lang.tr("bt.noAdapter")
    var ad = panel.bluetoothAdapter
    if (!ad.enabled) return Lang.tr("tile.off")
    if (panel.anyBluetoothConnected) return Lang.tr("bt.connected")
    var n = ad.devices.values ? ad.devices.values.length : 0
    return n > 0 ? Lang.trf("bt.devicesN", { n: n }) : Lang.tr("bt.on")
  }

  readonly property string btStatusText: {
    if (btScan.scanning) return Lang.tr("bt.scanDevices")
    return Lang.tr("bt.devices")
  }

  function toggleBluetooth(): void {
    var ad = panel.bluetoothAdapter
    // BtState persiste el estado (Settings.btPower) y lo aplica al momento;
    // al arrancar lo reaplica y los scripts de init/cuidador lo respetan.
    if (ad !== null) BtState.setEnabled(!ad.enabled)
  }

  function deviceStateText(d: var): string {
    if (!d) return ""
    if (d.connected) return "Conectado"
    if (d.pairing) return "Vinculando…"
    if (d.paired) return "Pareado"
    return "Sin vincular"
  }

  function deviceButtonText(d: var): string {
    if (!d) return ""
    if (d.connected) return "Desconectar"
    if (d.pairing) return "Cancelar"
    if (d.paired) return "Conectar"
    return "Vincular"
  }

  // ── Colores por perfil de rendimiento (compartidos por tile y hoja) ────────
  // El verde de "va bien" está en `Theme.ok`, no aquí dentro: lo usan el perfil de
  // ahorro Y el túnel de la VPN arriba, y un color que significa lo mismo en dos
  // sitios es justo el que se desincroniza sin que nadie se entere.
  readonly property color ok: Theme.ok

  function profileColor(id: string): color {
    if (id === "power-saver") return panel.ok      // verde ahorro
    if (id === "performance") return "#e6ae4c"    // ámbar turbo
    return Settings.accent                         // normal
  }

  readonly property color powerTint:
    PowerProfile.active !== "" ? panel.profileColor(PowerProfile.active) : Settings.muted

  // El verde del túnel, no el acento. El acento dice "el color de tu tema", y en
  // la fila de la VPN eso no dice NADA: la pregunta es si el tráfico sale o no, y
  // el verde responde a eso igual que en el resto de la shell. Apagado se queda
  // en `muted` para que el gris siga significando lo mismo en todo el panel.
  readonly property color vpnTint: Vpn.connected ? panel.ok : Settings.muted

  // ── La tabla de lo que hay conectado. Cambia ENTERA según quién lo levantó: los
  //    datos de un servidor de Proton (nombre, ciudad, carga) no existen si el
  //    túnel viene de un perfil importado, y enseñar la tabla del cliente con el
  //    nombre vacío parecería que el panel no sabe lo que tiene delante.
  //    Cada dato se incluye solo si su dueño lo ha dicho: una fila de
  //    "Ubicación —" en un servidor que no la publica es ruido que parece un
  //    fallo.
  readonly property var vpnInfoRows: {
    if (!Vpn.connected) return []
    // Perfil importado: lo que hay es un nombre y un tipo, y nada más que
    // inventar, así que la tabla lo dice y se calla.
    if (Vpn.viaProfile) {
      var delPerfil = [{ label: Lang.tr("vpn.row.profile"), value: Network.activeVpnProfile }]
      if (Network.vpnType !== "") delPerfil.push({ label: Lang.tr("vpn.row.type"), value: Network.vpnType })
      if (Network.vpnDevice !== "") delPerfil.push({ label: Lang.tr("vpn.row.iface"), value: Network.vpnDevice })
      return delPerfil
    }
    // Cliente de Proton. El nombre del servidor cae al dispositivo si no ha
    // llegado todavía (los primeros segundos tras conectar), y es un "o" en el
    // MISMO valor y no una fila aparte: si la tabla cambiara de alto en esos
    // segundos, las filas saltarían bajo el dedo mientras se espera.
    var out = [{
      label: Lang.tr("vpn.row.server"),
      value: Vpn.server !== "" ? Vpn.server
        : (Network.vpnDevice !== "" ? Network.vpnDevice : "—")
    }]
    if (Vpn.location !== "") out.push({ label: Lang.tr("vpn.row.location"), value: Vpn.location })
    if (Vpn.protocol !== "") out.push({ label: Lang.tr("vpn.row.proto"), value: Vpn.protocol })
    if (Vpn.load >= 0) out.push({ label: Lang.tr("vpn.row.load"), value: Vpn.load + " %" })
    return out
  }

  // ── El texto que explica por qué no hay lista de países. El orden importa:
  // primero lo que IMPIDE usar el botón (no hay cliente, no hay sesión) y solo
  // después lo que limita lo que hace. Un aviso que empieza por "el plan gratis"
  // cuando el problema es que falta el binario manda al sitio equivocado.
  readonly property string vpnNote: {
    // El túnel actual manda sobre todo lo demás: si está levantado, el aviso
    // habla de lo que hay conectado, no de lo que habría que instalar.
    if (Vpn.viaProfile)
      return Lang.trf("vpn.note.profile", { p: Network.activeVpnProfile })
    if (!Vpn.cliAvailable)
      return Lang.tr("vpn.note.nocli") + "\nsudo pacman -S protonvpn-cli   ·   protonvpn signin"
    if (!Vpn.signedIn)
      return Lang.tr("vpn.note.nosession") + "\nprotonvpn signin"
    if (Vpn.connected)
      return Lang.tr("vpn.note.connected")
    return Lang.tr("vpn.note.free")
  }

  // ── Toggle "brillo mínimo" (clic en el icono del slider de brillo) ─────────
  // Un clic lleva la pantalla al mínimo guardando el nivel previo; otro clic
  // restaura ese nivel. Si el usuario arrastra la barra, el modo se desactiva
  // (toma el control manual). Volumen queda como silenciar/reactivar.
  property bool _minBrightness: false
  property int _brightnessPrev: 0

  // ── Glifos MD (Symbols Nerd Font, los mismos del OSD) para los sliders ─────
  // Viven en Glyphs: OsdIcon los necesita también, y antes cada uno tenía su
  // copia de los cinco.

  readonly property string volumeGlyph: {
    if (Audio.muted) return Glyphs.mdMute
    if (Audio.volumePct <= 0) return Glyphs.mdOff
    if (Audio.volumePct <= 33) return Glyphs.mdLow
    if (Audio.volumePct <= 66) return Glyphs.mdMedium
    return Glyphs.mdHigh
  }

  readonly property string brightnessGlyph: {
    var idx = Math.max(1, Math.min(7, Math.ceil(Brightness.level / 100 * 7)))
    return Glyphs.mdBrightness[idx - 1]
  }

  // Escala de superficies del panel. Ya NO hay "card": esto es lo que
  // sustituye al gris único que antes enmarcaba todo el contenido, para que
  // cada elemento se sostenga solo sobre la burbuja.
  //  - surface      → píldora/tarjeta en reposo (fila de slider, opción)
  //  - surfaceHover → la misma cosa al pasar el ratón
  //  - surfaceFaint → círculos de icono y chips mínimos
  //  - divider      → líneas separadoras de las listas
  // El reposo es bastante más alto que el 0.05 que se usara sobre el gris: sin
  // card detrás, la card era lo que hacía legible todo lo demás, así que ahora
  // cada superficie tiene que sostenerse sola contra la burbuja negra.
  readonly property color surface: Qt.alpha(Settings.foreground, 0.08)
  readonly property color surfaceHover: Qt.alpha(Settings.foreground, 0.13)
  readonly property color surfaceFaint: Qt.alpha(Settings.foreground, 0.09)
  readonly property color divider: Qt.alpha(Settings.foreground, 0.10)

  // Glifo del monitor para las cards de la hoja Pantalla.
  readonly property string monitorGlyph: Glyphs.monitor

  // Glifo de la fila "Avanzado" (md-tune) de las hojas de red.
  readonly property string advancedGlyph: Glyphs.mdTune

  // ── Filas de la sección «Guardadas» de la hoja de Wi‑Fi ─────────────────────
  // Perfiles wifi guardados que NO salen en el escaneo (fuera de alcance). Sin
  // esta sección solo se podían ajustar las redes a la vista, así que con el
  // Wi‑Fi lejos no había forma de poner la IP estática a ningún perfil guardado
  // (los «datos» de la hoja solo aparecen con conexión y el «Avanzado» pide
  // Wi‑Fi conectado; el engranaje solo salía en la lista de escaneo).
  //
  // Se descartan los que ya salen arriba: visible y guardada es la misma fila
  // de siempre, no hace falta duplicarla. Se repinta al cambiar los perfiles
  // guardados (`savedWifiProfiles`) o el conjunto de SSIDs visibles: dentro del
  // binding solo se leen `count` y los SSIDs del ListModel, así que una señal
  // que cambie no lo reevalúa — para eso está su propio modelo.
  readonly property var wifiSavedRows: {
    var out = []
    var vis = Network.networks
    var seen = {}
    for (var i = 0; vis && i < vis.count; i++) {
      var n = vis.get(i)
      if (n && n.ssid) seen[n.ssid] = true
    }
    for (var j = 0; j < Network.savedWifiProfiles.length; j++) {
      var s = Network.savedWifiProfiles[j]
      if (s === "" || seen[s]) continue
      out.push(s)
    }
    return out
  }

  // ── Filas de datos de la conexión activa (hoja de Red cableada) ─────────────
  // Solo se incluye lo que su dueño ha dicho: una fila "DNS —" cuando no hay
  // DNS es ruido que parece un fallo. En DHCP el perfil no guarda dirección, así
  // que manda la EN VIVO (`ipv4Live`, la que tiene la interfaz ahora); en manual
  // se enseña la guardada y, si la de ahora difiere (todavía no aplicada), las
  // dos.
  readonly property var netInfoRows: {
    var out = []
    // SIN conexión que editar no hay datos que enseñar. Sin esta salida el
    // bloque pintaba una fila fantasma "Método — Automático (DHCP)": el método
    // por defecto es DHCP (`ipv4Manual` arranca en false), así que con el Wi‑Fi
    // desconectado salía un "DHCP" que no era de nadie y encima sin el
    // «Avanzado» (que exige conexión) para poder cambiarlo.
    if (Network.activeConnection === "") return out
    if (Network.activeConnectionDevice !== "")
      out.push({ label: Lang.tr("net.info.device"), value: Network.activeConnectionDevice })
    if (Network.ipv4Manual) {
      if (Network.ipv4Address !== "")
        out.push({ label: Lang.tr("net.info.address"), value: Network.ipv4Address })
    } else if (Network.ipv4Loaded) {
      // Solo cuando la lectura terminó: antes de leer, "no manual" NO significa
      // DHCP, significa "aún no lo sé" — no hay que afirmarlo.
      out.push({ label: Lang.tr("net.info.method"), value: Lang.tr("ipv4.autoDhcp") })
    }
    if (Network.ipv4Live !== "" && Network.ipv4Live !== Network.ipv4Address)
      out.push({ label: Lang.tr("net.info.live"), value: Network.ipv4Live })
    if (Network.ipv4Gateway !== "")
      out.push({ label: Lang.tr("net.info.gateway"), value: Network.ipv4Gateway })
    if (Network.ipv4Dns !== "")
      out.push({ label: Lang.tr("net.info.dns"), value: Network.ipv4Dns })
    return out
  }

  // Glifos de las cards de la hoja Sonido.
  readonly property string speakerGlyph: String.fromCodePoint(0xF04C3)   // md-speaker
  readonly property string speakerBtGlyph: String.fromCodePoint(0xF09A2) // md-speaker-bluetooth
  readonly property string micGlyph: String.fromCodePoint(0xF036C)       // md-microphone

  // Formatea una escala para mostrarla: 1 → "1.0", 1.25 → "1.25".
  function fmtScale(s: real): string {
    return (Math.round(s * 100) % 100 === 0) ? s.toFixed(1) : String(s)
  }

  // Nombre del dispositivo activo para las cabeceras de la hoja de Sonido.
  readonly property string activeSinkLabel: {
    for (var i = 0; i < Audio.sinks.length; i++)
      if (Audio.sinks[i].name === Audio.defaultSinkName) return Audio.sinks[i].description
    return ""
  }
  readonly property string activeSourceLabel: {
    for (var i = 0; i < Audio.sources.length; i++)
      if (Audio.sources[i].name === Audio.defaultSourceName) return Audio.sources[i].description
    return ""
  }

  function stopScan(): void {
    btScan.stop()
  }

  // ── Escaneo Bluetooth a demanda ─────────────────────────────────────────────
  // La hoja NO escanea al abrirse: la radio queda libre hasta que se pulsa
  // "Buscar", que lanza un barrido de ~12 s que se detiene solo al acabar
  // ("Detener" lo corta antes). OJO: `bluetoothctl scan on` interactivo NO
  // arranca el discovery en este entorno (solo "SetDiscoveryFilter success");
  // con `--timeout N` arranca siempre. `exec` es imprescindible — Quickshell
  // mata solo al hijo directo; con un wrapper `sh`/`timeout` el cierre del
  // panel dejaría huérfanos escaneando para siempre.
  Item {
    id: btScan
    visible: false

    property bool scanning: false

    Process {
      id: scanProcess
      command: ["sh", "-c", "exec bluetoothctl --timeout 12 scan on 2>/dev/null"]
      onExited: (code, status) => {
        btScan.scanning = false
      }
    }

    function start(): void {
      if (scanProcess.running || btScan.scanning) return
      btScan.scanning = true
      scanProcess.running = true
    }

    function stop(): void {
      if (scanProcess.running) scanProcess.running = false
      btScan.scanning = false
    }

    function restart(): void {
      btScan.stop()
      btScan.start()
    }
  }
}
