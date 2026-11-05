import QtQuick
import QtQuick.Layouts
import qs.services

// «Tray» de la barra EXTENDIDA: los módulos del extremo derecho.
//
// En estilo isla el estado es UNA sola burbuja (red + anillo de batería) que se
// transforma en el panel. En una barra eso no se lee: se separa en módulos, como
// en el resto de shells. Orden de izquierda a derecha:
//
//   red · volumen · batería (icono + %) · ajustes rápidos
//
//  - Red: el MISMO NetIcon de la isla (wifi/cable/sin red, con su flash de
//    carga). Clic → hoja de Wi‑Fi.
//  - Volumen: glifo con las mismas ondas que el OSD. Clic → hoja de Sonido;
//    la rueda sube/baja el volumen con el OSD de siempre.
//  - Batería: glifo por tramo del 10 % + porcentaje, teñidos con
//    `Theme.batteryColor` (el mismo color del arco de la isla). Es una LECTURA,
//    no un botón: no abre nada. Si no hay batería (sobremesa), el módulo no
//    ocupa sitio.
//  - Ajustes rápidos: md-tune; abre/cierra el panel y se queda iluminado con el
//    panel desplegado.
//
// El ancho de cada módulo es FIJO a propósito: IslandWindow coloca la burbuja
// de medios a la izquierda del tray y necesita una medida estable, y el texto
// del porcentaje (9 % … 100 %) no puede mover el resto de la fila.
Item {
  id: root

  readonly property int moduleH: BarMetrics.moduleHeight
  readonly property int gap: BarMetrics.trayGap
  readonly property int simpleW: BarMetrics.simpleW
  readonly property int batteryW: BarMetrics.batteryW
  readonly property bool showBattery: BarMetrics.showBattery

  // Ancho total del tray. La batería ocupa su hueco solo si existe. Sale de
  // BarMetrics para que IslandWindow, ExtendedSurfaces y PanelCatcher puedan
  // colocar el panel de medios a su izquierda sin medir nada en caliente.
  readonly property int trayWidth: BarMetrics.trayWidth

  implicitWidth: trayWidth
  implicitHeight: moduleH
  width: trayWidth
  height: moduleH

  readonly property color hoverFill: Qt.alpha(Settings.foreground, 0.08)

  // Mismos tramos que el OSD y el slider del panel: una sola regla para el
  // glifo de volumen en toda la shell.
  readonly property string volumeGlyph: {
    if (Audio.muted) return Glyphs.mdMute
    if (Audio.volumePct <= 0) return Glyphs.mdOff
    if (Audio.volumePct <= 33) return Glyphs.mdLow
    if (Audio.volumePct <= 66) return Glyphs.mdMedium
    return Glyphs.mdHigh
  }

  readonly property int batteryStep: Math.max(0, Math.min(10,
    Math.floor(Battery.level / 10)))

  Row {
    anchors.fill: parent
    spacing: root.gap

    // ── Red ────────────────────────────────────────────────────────────────
    Rectangle {
      id: net
      width: root.simpleW
      height: root.moduleH
      radius: height / 2
      color: netArea.containsMouse ? root.hoverFill : "transparent"
      Behavior on color { ColorAnimation { duration: 120 } }

      NetIcon {
        anchors.centerIn: parent
        width: 18
        height: 18
      }

      MouseArea {
        id: netArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Panel.open("wifi")
      }
    }

    // ── Volumen ────────────────────────────────────────────────────────────
    Rectangle {
      id: vol
      width: root.simpleW
      height: root.moduleH
      radius: height / 2
      color: volArea.containsMouse ? root.hoverFill : "transparent"
      Behavior on color { ColorAnimation { duration: 120 } }

      Text {
        anchors.centerIn: parent
        text: root.volumeGlyph
        font.family: Theme.fontSymbols
        font.pixelSize: 16
        color: Audio.muted ? Settings.muted : Settings.foreground
        textFormat: Text.PlainText
        Behavior on color { ColorAnimation { duration: 160 } }
      }

      MouseArea {
        id: volArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Panel.open("sonido")
        onWheel: wheel => Audio.setVolumeRel(wheel.angleDelta.y > 0 ? 0.05 : -0.05)
      }
    }

    // ── Batería (icono + porcentaje) ───────────────────────────────────────
    Rectangle {
      id: bat
      visible: root.showBattery
      width: root.showBattery ? root.batteryW : 0
      height: root.moduleH
      radius: height / 2
      color: "transparent"

      RowLayout {
        anchors.centerIn: parent
        spacing: 5

        Text {
          Layout.alignment: Qt.AlignVCenter
          text: (Battery.acOnline || Battery.charging)
            ? Glyphs.mdBatteryCharging[root.batteryStep]
            : Glyphs.mdBattery[root.batteryStep]
          font.family: Theme.fontSymbols
          font.pixelSize: 17
          color: Theme.batteryColor(Battery.level)
          textFormat: Text.PlainText
          Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
        }

        Text {
          Layout.alignment: Qt.AlignVCenter
          text: Battery.level + " %"
          font.pixelSize: 12
          font.weight: Font.DemiBold
          color: Theme.batteryColor(Battery.level)
          textFormat: Text.PlainText
          Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
        }
      }
    }

    // ── Ajustes rápidos ────────────────────────────────────────────────────
    Rectangle {
      id: tune
      width: root.simpleW
      height: root.moduleH
      radius: height / 2
      color: Panel.expanded
        ? Qt.alpha(Settings.accent, 0.20)
        : (tuneArea.containsMouse ? root.hoverFill : "transparent")
      Behavior on color { ColorAnimation { duration: 140 } }

      Text {
        anchors.centerIn: parent
        text: Glyphs.mdTune
        font.family: Theme.fontSymbols
        font.pixelSize: 16
        color: Panel.expanded ? Settings.accent : Settings.foreground
        textFormat: Text.PlainText
        Behavior on color { ColorAnimation { duration: 140 } }
      }

      MouseArea {
        id: tuneArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Panel.toggle()
      }
    }
  }
}
