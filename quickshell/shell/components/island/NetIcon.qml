import QtQuick
import qs.services

// Icono central de la burbuja. Wi‑Fi: el glifo refleja la intensidad real de la
// señal (ph-wifi-low/medium/high según Network.bars, 0..4 → 3 glifos: ≥3 alto,
// =2 medio, ≤1 bajo) sin coste extra:
// reusa el refresco de 15 s que Network ya ejecuta. Ethernet:
// md-lan (tres ordenadores en red, Material): el símbolo clásico de "red por
// cable", legible a tamaño pequeño (sustituye a md-ethernet, el puerto RJ45,
// que aquí se confundía con el propio conector). Sin conexión:
// ph-globe-x, un globo con una X que no se confunde con el wifi ni con el cable
// (red-x y md-lan se parecían demasiado a este tamaño). Qué soporte manda con
// wifi y cable a la vez lo decide la conexión PRIMARIA de NetworkManager
// (Network.primary): al compartir internet por cable, manda el cable aunque el
// wifi siga conectado. Conectado → blanco (foreground); sin red → atenuado.
//
// FLASH DE CARGA: al conectar el cargador (AC online 0→1, o battery.charging
// 0→1 si el AC no se detecta por nombre) el icono de red se convierte en un
// enchufe con rayo (ph-plug-charging, en acento) durante 3,5 s —entra con
// crossfade y un pequeño zoom— y luego vuelve solo al icono de red. Si se
// desenchufa antes, vuelve al momento.
Item {
  id: root

  // Qué soporte manda lo decide la conexión PRIMARIA de NetworkManager (la de
  // la ruta por defecto, ver Network.primary): así, al compartir internet por
  // cable con el wifi todavía conectado, el icono se actualiza al cable en vez
  // de quedarse en wifi. `none` = no hay ni wifi ni ethernet activos.
  readonly property bool useEthernet: Network.primary === "ethernet"
  readonly property bool useWifi: Network.primary === "wifi"
  readonly property bool none: !Network.networkActive

  // Hay túnel VPN levantado (lo dice `Network`, no un proceso aparte: una VPN de
  // NetworkManager sale en el mismo `nmcli dev status` que el wifi y el cable).
  // El aviso del túnel es PURO COLOR: el icono de red entero se tiñe de
  // `Theme.ok` (el verde de la VPN) SIN cambiar ni su forma ni su trazado fue
  // el ganador de las iteraciones anteriores (escudo/candado encima del icono,
  // glifos con candado integrado — siempre chocaban con el anillo o rompían el
  // estilo de las rallas). Vale igual para wifi y para cable; sin red, el icono
  // queda atenuado como siempre.
  readonly property bool vpn: Network.vpnActive

  property string wifiLowGlyph: String.fromCodePoint(0xE4EC)   // ph-wifi-low (1 arco)
  property string wifiMediumGlyph: String.fromCodePoint(0xE4EE) // ph-wifi-medium (2 arcos)
  property string wifiHighGlyph: Glyphs.wifiHigh               // ph-wifi-high (3 arcos)
  property string ethernetGlyph: String.fromCodePoint(0xF0317) // md-lan (red por cable)
  property string noConnGlyph: String.fromCodePoint(0xE286)    // ph-globe-x (sin red)
  property string plugGlyph: String.fromCodePoint(0xEB5C)     // ph-plug-charging

  // Glifo wifi según la intensidad de señal (read-only, sin polling extra:
  // Network.bars ya se recalcula en el refresco de 15 s existente). Escala
  // 0..4 (80/60/40/20) comprimida a los 3 glifos: 3-4 → alto, 2 → medio,
  // 0-1 → bajo. Solo se consulta cuando el wifi es la conexión PRIMARIA: sin
  // red manda noConnGlyph y con cable, ethernetGlyph (ver el `text` de abajo).
  readonly property string wifiGlyphForState: Network.bars >= 3
    ? root.wifiHighGlyph
    : (Network.bars === 2 ? root.wifiMediumGlyph : root.wifiLowGlyph)

  // ── Flash del enchufe: 3,5 s al conectar el cargador ───────────────────────
  property bool chargingFlash: false

  Timer {
    id: plugTimer
    interval: 3500
    onTriggered: root.chargingFlash = false
  }

  // Se dispara con el flanco de AC online (el cable ya está puesto, al
  // instante) y también con el de charging por si el adaptador no se detecta
  // por nombre (p. ej. CROS_*); sea cual sea, el flash es de 3,5 s.
  function flashOn(): void {
    root.chargingFlash = true
    plugTimer.restart()
  }
  function flashOff(): void {
    plugTimer.stop()
    root.chargingFlash = false
  }

  Connections {
    target: Battery
    function onAcOnlineChanged() {
      if (Battery.acOnline) root.flashOn()
      else root.flashOff()
    }
    function onChargingChanged() {
      if (Battery.charging) root.flashOn()
      else root.flashOff()
    }
  }

  // Icono de red (wifi/ethernet) — se desvanece y encoge al entrar el enchufe.
  // La forma NO cambia nunca: la señal del túnel VPN se comunica SOLO por color
  // (el icono se tiñe de `Theme.ok`), igual tanto para wifi como para cable.
  // Sin red, atenuado.
  Text {
    id: netText
    anchors.centerIn: parent
    text: root.useEthernet
      ? root.ethernetGlyph
      : root.none ? root.noConnGlyph
      : root.wifiGlyphForState
    font.family: root.useEthernet ? Theme.fontSymbols : Theme.fontPhosphor
    font.pixelSize: 16
    color: root.none
      ? Qt.alpha(Settings.muted, 0.8)
      : (root.vpn ? Theme.ok : Settings.foreground)
    opacity: root.chargingFlash ? 0 : (root.none ? 0.5 : 1.0)
    scale: root.chargingFlash ? 0.8 : 1
    visible: root.useEthernet || (root.useWifi || root.none)
    textFormat: Text.PlainText
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: 160 } }
  }

  // Enchufe con rayo (feedback de carga), solo durante el flash.
  Text {
    anchors.centerIn: parent
    anchors.verticalCenterOffset: -0.5
    text: root.plugGlyph
    font.family: Theme.fontPhosphor
    font.pixelSize: 16
    color: Settings.accent
    opacity: root.chargingFlash ? 1 : 0
    scale: root.chargingFlash ? 1 : 0.75
    textFormat: Text.PlainText
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
  }
}