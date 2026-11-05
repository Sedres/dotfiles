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
// El icono es SOLO de red: el aviso de carga vive en el módulo de batería. Antes
// este mismo hueco se convertía en un enchufe con rayo durante 3,5 s al
// conectar el cargador, y el crossfade se leía como un glifo superpuesto al
// wifi (o delante de él). La batería ya cambia a su glifo de carga, así que
// aquí no hace falta duplicarlo.
Item {
  id: root

  // Qué soporte manda lo decide la conexión PRIMARIA de NetworkManager (la de
  // la ruta por defecto, ver Network.primary): así, al compartir internet por
  // cable con el wifi todavía conectado, el icono se actualiza al cable en vez
  // de quedarse en wifi. `none` = no hay ni wifi ni ethernet activos.
  readonly property bool useEthernet: Network.primary === "ethernet"
  readonly property bool useWifi: Network.primary === "wifi"
  readonly property bool none: !Network.networkActive

  property string wifiLowGlyph: String.fromCodePoint(0xE4EC)   // ph-wifi-low (1 arco)
  property string wifiMediumGlyph: String.fromCodePoint(0xE4EE) // ph-wifi-medium (2 arcos)
  property string wifiHighGlyph: Glyphs.wifiHigh               // ph-wifi-high (3 arcos)
  property string ethernetGlyph: Glyphs.ethernet          // md-lan (red por cable)
  property string noConnGlyph: String.fromCodePoint(0xE286)    // ph-globe-x (sin red)

  // Glifo wifi según la intensidad de señal (read-only, sin polling extra:
  // Network.bars ya se recalcula en el refresco de 15 s existente). Escala
  // 0..4 (80/60/40/20) comprimida a los 3 glifos: 3-4 → alto, 2 → medio,
  // 0-1 → bajo. Solo se consulta cuando el wifi es la conexión PRIMARIA: sin
  // red manda noConnGlyph y con cable, ethernetGlyph (ver el `text` de abajo).
  readonly property string wifiGlyphForState: Network.bars >= 3
    ? root.wifiHighGlyph
    : (Network.bars === 2 ? root.wifiMediumGlyph : root.wifiLowGlyph)

  // Icono de red (wifi/ethernet). Sin red, atenuado.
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
      : Settings.foreground
    opacity: root.none ? 0.5 : 1.0
    visible: root.useEthernet || (root.useWifi || root.none)
    textFormat: Text.PlainText
    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: 160 } }
  }
}
