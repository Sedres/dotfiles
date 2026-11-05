import QtQuick
import Quickshell
import Quickshell.Wayland._WlrLayerShell

import qs.services

// Capturador de clics "fuera de la shell": ventana transparente a pantalla
// completa que solo existe mientras el menú de energía está abierto.
//   - La región de entrada (mask) con Intersection.Xor deja la cápsula del
//     menú fuera: los botones del island siguen recibiendo clics.
//   - Cualquier clic en el resto de la pantalla lo recibe este capturador y
//     cierra el menú ("clic fuera de la shell").
// El clic de cierre no se propaga a las ventanas de debajo (capa Overlay),
// como en los menús clásicos: se consume al cerrar.
//
// En el estilo EXTENDIDO el menú de energía es un popover de la barra y el
// capturador es PanelCatcher, que además excluye la barra y los toasts. Esta
// ventana se apaga para no duplicar el «clic fuera».
Scope {
  id: root

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: window
      required property var modelData
      screen: modelData

      visible: Power.menuActive && Settings.shellStyle !== "extended"
      color: "transparent"

      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }

      // No reserva espacio ni estorba al exclusiveZone del island.
      exclusionMode: ExclusionMode.Ignore
      exclusiveZone: 0

      // Encima del escritorio (el island, en la capa Top, queda debajo; su
      // zona sigue clickeable gracias al mask).
      WlrLayershell.layer: WlrLayer.Overlay

      // Región de entrada: toda la pantalla menos la cápsula del menú
      // (Xor invierte: lo que cae en islandArea no captura clics).
      mask: Region {
        item: islandArea
        intersection: Intersection.Xor
      }

      // Clic en cualquier sitio fuera de la cápsula → cierra el menú.
      MouseArea {
        anchors.fill: parent
        onClicked: Power.close()
      }

      // Rectángulo "fantasma" que marca la cápsula del menú en pantalla;
      // solo lo usa el mask para excluirla de la captura de clics.
      Rectangle {
        id: islandArea
        x: (parent.width - Settings.surfaceSizes.power.width) * (Settings.islandPositionX / 100)
        y: Settings.islandShape === "notch" ? 0 : Settings.islandTopMargin
        width: Settings.surfaceSizes.power.width
        height: Settings.surfaceSizes.power.height
        color: "transparent"
      }
    }
  }
}