import QtQuick
// Necesario para `ColorOverlay` (el icono de la luna teñido del color del
// estado, más abajo). NO se puede quitar aunque no haya `layer.effect` ni
// efectos: ColorOverlay es un tipo de este módulo.
import Qt5Compat.GraphicalEffects
import qs.services

// Tile de ajuste rápido estilo Android 16/17 (Quick Settings) para la
// cuadrícula 2×2 de la vista principal: cuerpo tipo píldora con el ICONO en un
// CÍRCULO a la izquierda y etiqueta/estado a la derecha (el tile 2×1 de
// Android 12–17).
//
// Rediseño: la tarjeta gris que los envolvía desaparece, así que CADA tile
// lleva su propia superficie y el peso visual lo dan los propios botones:
//  - Apagado: relleno neutro plano (fg 0.08), sin borde, círculo del icono
//    algo más claro y glifo en fg. El hover sube la superficie, no la
//    delinea.
//  - Encendido: el CUERPO se tiñe del color del tile, el glifo pasa a ese
//    color a pleno y el CÍRCULO se queda OSCURO en ambos estados. Rellenar el
//    círculo obligaba a un glifo casi-negro sobre un panel sin carta detrás
//    (todo negro) → icons que no se leían; así el icono siempre es color
//    sobre fondo oscuro, legible con cualquier acento claro u oscuro.
//  - Sin bordes en ningún estado: Android rellena superficies, no las
//    contornea. Un contorno además duplicaba la forma del círculo interior.
//  - kind "wifi"/"bluetooth": activo = encendido → cuerpo+círculo accent.
//  - kind "ethernet": cable (md-lan de la Nerd Font). `active` = cable
//    levantado; cambia también la FAMILIA del glifo, no solo la forma.
//  - kind "power": el perfil es permanente; `tint` refleja el perfil activo
//    (verde ahorro / accent normal / ámbar turbo) y `active` va en on.
//  - kind "night": luna (moon-stars.svg) tintada con ColorOverlay.
//  - kind "vpn": escudo con check si hay túnel, escudo tachado si no lo hay
//    (la misma pareja on/off que usa Android). El color lo pone quien lo usa:
//    verde con el túnel arriba, no el acento, porque el acento no dice nada
//    sobre si el tráfico sale o no.
//  - kind "screen": monitor (md-monitor de la Nerd Font). No es un interruptor:
//    se usa como fila-botón que abre la hoja «Pantalla» (con `active` en off, la
//    fila queda neutra). Vive aquí para reutilizar el mismo cuerpo de fila
//    completa que la VPN.
//  - Clic izquierdo = acción principal (toggled); clic derecho = hoja de
//    ajustes (settingsRequested), como recuerda el badge › de la esquina.
Item {
  id: root

  implicitWidth: 165
  implicitHeight: 74

  property string kind: "wifi"            // "wifi" | "ethernet" | "bluetooth" | "power" | "night" | "vpn" | "screen"
  property bool active: false
  property bool available: true
  property bool connected: false
  property color tint: Settings.accent    // color del tile (power/vpn: el del estado)
  property string label: ""
  property string status: ""

  // Margen derecho del rótulo. El badge › de la esquina ocupa 22 px a 10 del
  // borde, así que un tile de ancho COMPLETO (el de la VPN) deja el texto a 12
  // y lo pasa por debajo del chevron; ahí se le da 34 y se aparta. En los
  // tiles de media anchura el 12 de serie basta: las etiquetas son cortas.
  property int textRightMargin: 12

  readonly property bool on: root.active
  readonly property bool usesMoon: root.kind === "night"

  // Los glifos viven en Glyphs: bluetooth y wifi los pintan también
  // BluetoothGlyph, NetIcon y QuickSettingsPanel, y el rayo StatusBubble.
  readonly property string glyph: {
    if (root.kind === "bluetooth")
      return root.connected ? Glyphs.bluetoothConnected : Glyphs.bluetooth
    if (root.kind === "ethernet") return Glyphs.ethernet
    if (root.kind === "power") return Glyphs.lightning
    if (root.kind === "screen") return Glyphs.monitor
    if (root.kind === "vpn")
      return root.on ? Glyphs.shieldCheck : Glyphs.shieldSlash
    return Glyphs.wifiHigh
  }

  // El glifo de cable (md-lan) y el de monitor (md-monitor) son de la Nerd Font
  // de símbolos; el resto son Phosphor. Se elige aquí para que el `Text` del
  // círculo no tenga que saberlo.
  readonly property string glyphFamily: (root.kind === "ethernet" || root.kind === "screen")
    ? Theme.fontSymbols : Theme.fontPhosphor

  // Tinta del glifo con el tile ENCENDIDO: el color del propio tile a pleno
  // sobre el círculo oscuro. Si un acento fuera tan oscuro que no se
  // distingriera del círculo (o del cuerpo teñido), cae al foreground claro.
  // Nunca a negro: el glifo sobre el círculo tiene que leerse siempre.
  readonly property color onInk: {
    var c = Qt.alpha(root.tint, 1)
    var lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
    return lum < 0.32 ? Settings.foreground : root.tint
  }

  signal toggled()
  signal settingsRequested()

  // Cuerpo tipo píldora: radio generoso y SIN borde. Con la card eliminada el
  // relleno es lo único que define el tile, así que apagado es una superficie
  // presente (fg 0.08) y encendido se tiñe del color (Material You); el hover
  // sube la superficie, nunca la delinea.
  Rectangle {
    id: body
    anchors.fill: parent
    radius: 26
    color: root.on
      ? Qt.alpha(root.tint, tileArea.containsMouse ? 0.32 : 0.24)
      : Qt.alpha(Settings.foreground, tileArea.containsMouse ? 0.13 : 0.08)
    Behavior on color { ColorAnimation { duration: 180 } }
  }

  // Sin hardware (adaptador de BT, cliente de VPN) → se atenúa y el clic no hace
  // nada. `available` lo pone quien usa el tile, no se deduce aquí.
  opacity: root.available ? 1 : 0.5
  Behavior on opacity { NumberAnimation { duration: 150 } }

  // ── Círculo del icono (izquierda) + etiqueta/estado (derecha) ─────────────
  // El círculo es OSCURO siempre, encendido o no: es el fondo estable sobre el
  // que se lee el glifo. Encendido lo que cambia es el glifo (pasa a `onInk`,
  // el color del tile) y el cuerpo, que se tiñe. Rellenar el círculo con el
  // tinete obligaba a un glifo casi-negro que, sin la card gris detrás, quedaba
  // negro sobre negro.
  Rectangle {
    id: bubble
    anchors.left: parent.left
    anchors.leftMargin: 12
    anchors.verticalCenter: parent.verticalCenter
    width: 44
    height: 44
    radius: 22
    // Relleno del "off", no la silueta: por eso NO es `Theme.silhouette()`,
    // que es el pelo de 1 px de las superficies. Comparte el 0.14 de casualidad.
    color: Qt.alpha(Settings.foreground, 0.14)

    // Luna (modo noche), tintada para adaptarse al estado.
    Image {
      id: moonImg
      visible: root.usesMoon
      anchors.centerIn: parent
      width: 18
      height: 18
      source: "moon-stars.svg"
      sourceSize.width: 18
      sourceSize.height: 18
      smooth: true
    }
    ColorOverlay {
      visible: root.usesMoon
      anchors.fill: moonImg
      source: moonImg
      color: root.on ? root.onInk : Settings.foreground
    }

    // Glifo Phosphor (wifi / bluetooth / power).
    Text {
      visible: !root.usesMoon
      anchors.centerIn: parent
      text: root.glyph
      color: root.on
        ? root.onInk
        : (root.connected ? Settings.accent : Settings.foreground)
      font.family: root.glyphFamily
      font.pixelSize: 21
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 180 } }
    }
  }

  Column {
    anchors.left: bubble.right
    anchors.leftMargin: 12
    anchors.right: parent.right
    anchors.rightMargin: root.textRightMargin
    anchors.verticalCenter: parent.verticalCenter
    spacing: 2

    Text {
      width: parent.width
      elide: Text.ElideRight
      text: root.label
      font.pixelSize: 12
      font.weight: Font.DemiBold
      color: Settings.foreground
      textFormat: Text.PlainText
    }

    Text {
      width: parent.width
      elide: Text.ElideRight
      text: root.status
      font.pixelSize: 10
      color: root.on ? Qt.alpha(root.tint, 0.95) : Qt.alpha(Settings.muted, 0.85)
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 150 } }
    }
  }

  // ── Ajustes con clic derecho: chevron › ────────────────────────────────────
  // Pequeño distintivo en la esquina superior derecha del tile, misma lengua
  // que los chips › de las filas de slider: un círculo con un chevron = "esto
  // abre una hoja". Deliberadamente visible SIN hover (descubrible de entrada)
  // y se enciende al pasar el ratón. El clic derecho en CUALQUIER punto abre
  // la hoja.
  // La tinta del chevron sigue al glifo: encendido se pone en el color del
  // tile para que el "on" se lea entero (el cuerpo teñido a 0.24 ya es un
  // telón demasiado claro para un gris a 0.09), y en reposo/hover el gris de
  // siempre.
  Rectangle {
    id: chevronBadge
    anchors.top: parent.top
    anchors.topMargin: 10
    anchors.right: parent.right
    anchors.rightMargin: 10
    width: 22
    height: 22
    radius: 11
    color: root.on
      ? Qt.alpha(root.onInk, tileArea.containsMouse ? 0.22 : 0.14)
      : Qt.alpha(Settings.foreground, tileArea.containsMouse ? 0.16 : 0.09)
    Behavior on color { ColorAnimation { duration: 140 } }

    Text {
      anchors.centerIn: parent
      text: "›"
      font.pixelSize: 14
      color: root.on
        ? Qt.alpha(root.onInk, tileArea.containsMouse ? 0.95 : 0.7)
        : (tileArea.containsMouse
            ? Qt.alpha(Settings.foreground, 0.9)
            : Qt.alpha(Settings.muted, 0.7))
      textFormat: Text.PlainText
      Behavior on color { ColorAnimation { duration: 140 } }
    }
  }

  MouseArea {
    id: tileArea
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true
    cursorShape: root.available ? Qt.PointingHandCursor : Qt.ArrowCursor
    property int lastButton: Qt.LeftButton
    onPressed: (mouse) => { tileArea.lastButton = mouse.button }
    onClicked: {
      if (!root.available) return
      if (tileArea.lastButton === Qt.RightButton) root.settingsRequested()
      else root.toggled()
    }
  }
}
