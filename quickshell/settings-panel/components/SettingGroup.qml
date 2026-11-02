import QtQuick
import qs.services
import qs.components
import qs.components.controls

// La tarjeta de un grupo de ajustes ACOPLADOS.
//
// ── Qué es un grupo ─────────────────────────────────────────────────────────
// Un conjunto de ajustes que de verdad van juntos: el ancho y el alto de la
// misma pieza, los tres números de la misma sombra, los cuatro comandos del
// mismo menú. La tabla está en `ConfigPanel.clusters` y es la única fuente: aquí
// solo se pinta.
//
// Antes cada ajuste era una fila con su propia tarjeta y su propio fondo, así
// que un conjunto que solo tiene sentido junto ocupaba 68 px de alto cada uno
// con un borde de por medio, y se leía como decisiones independientes. En una
// tarjeta, la relación se ve: están en el mismo trozo de superficie, bajo un
// título que los nombra juntos.
//
// Y que el conjunto lleve tarjeta NO quiere decir que sus números lleven
// deslizador. El botón del enlace solo sale en los grupos que además lo tienen:
// aquí el enlace es la excepción, no la regla.
//
// ── La forma ───────────────────────────────────────────────────────────────
// Radio `radiusXxl` (28), que es donde la escala de Material pone las tarjetas
// grandes —los grupos de Ajustes de Android—. La de la ficha de "tarjeta" es 12
// para una tarjeta dentro de una pantalla; 28 es el valor de la familia
// "extra large" de la escala, que es la que usa este tipo de pieza.
Rectangle {
  id: root

  // `modelData` lo pasa el Repeater solo, porque la fila lo declara required.
  required property var modelData
  readonly property string groupId: String(modelData.id)
  readonly property bool linkable: modelData.link === true
  readonly property bool compact: modelData.compact === true

  radius: Theme.radiusXxl
  color: Theme.surface(Theme.sBase)
  // La altura suma TODOS los huecos que están anclados explícitamente: margen
  // superior, cabecera, separación cabecera→miembros, filas y margen inferior.
  // Antes faltaba `bodyGap` en la suma: las filas terminaban 8 px antes del
  // borde y la tarjeta se veía cargada arriba.
  readonly property int padY: root.compact ? 10 : Theme.cardPadY
  readonly property int bodyGap: root.compact ? 6 : 12
  implicitHeight: root.padY + head.height + root.bodyGap
                  + body.implicitHeight + root.padY
  width: parent ? parent.width : 0

  // ── Cabecera ────────────────────────────────────────────────────────────
  Item {
    id: head
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: Theme.cardPadX
    anchors.rightMargin: Theme.cardPadX
    anchors.topMargin: root.padY
    height: Math.max(root.compact ? 32 : 40, headCol.implicitHeight)

    // El icono en un cuadrado redondeado de 40 px. Antes el icono iba suelto en
    // la barra lateral y suelto en la fila; en un cuadrado con su propia
    // superficie es una ficha, y dice "esto es un grupo" con la misma fuerza que
    // dice "esto es un ajuste" la tarjeta de la fila suelta.
    Rectangle {
      id: iconBox
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: root.compact ? 32 : 40
      height: root.compact ? 32 : 40
      radius: Theme.radiusM
      color: Theme.surface(Theme.sHigh)

      Icon {
        anchors.centerIn: parent
        kind: root.modelData.icon
        size: root.compact ? 17 : 20
        color: Theme.accent
      }
    }

    Column {
      id: headCol
      anchors.left: iconBox.right
      anchors.leftMargin: root.compact ? 10 : 14
      anchors.right: linkBtn.visible ? linkBtn.left : parent.right
      anchors.rightMargin: linkBtn.visible ? 12 : 0
      anchors.verticalCenter: parent.verticalCenter
      spacing: Theme.labelGap

      Text {
        width: parent.width
        text: root.modelData.title
        color: Theme.foreground
        font.pixelSize: root.compact ? Theme.tLabelL : Theme.tTitleM
        font.weight: Font.DemiBold
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        visible: root.modelData.desc !== undefined && root.modelData.desc !== ""
        text: root.modelData.desc || ""
        color: Qt.alpha(Theme.muted, 0.9)
        font.pixelSize: Theme.tBodyM
        elide: Text.ElideRight
      }
    }

    // ── El enlace de proporción ───────────────────────────────────────────
    // Un botón de 40×40 con el icono del eslabón. Apagado es solo un contorno, y
    // encendido se rellena de acento y cambia al glifo de intercambio: son dos
    // señales a la vez —forma y color— y es lo que hace que se lea sin rótulo.
    //
    // Antes llevaba un globo que decía si estaba puesto. Fuera, y con el
    // relleno de acento del estado encendido como respuesta: un botón de 40 px
    // en una cabecera no tiene sitio para una etiqueta, y el globo además salía
    // con el estilo por defecto de Qt, que no encaja con nada del panel.
    Rectangle {
      id: linkBtn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Theme.touchTarget
      height: Theme.touchTarget
      radius: Theme.pill(width)
      visible: root.linkable
      color: ConfigPanel.isLinked(root.groupId)
        ? (linkArea.containsMouse ? Theme.accentMild : Theme.accentSoft)
        : (linkArea.containsMouse ? Theme.surface(Theme.sBase) : "transparent")
      border.color: ConfigPanel.isLinked(root.groupId)
        ? "transparent"
        : Qt.alpha(Theme.foreground, linkArea.containsMouse ? Theme.outline : Theme.outlineVariant)
      border.width: Theme.hairline
      Behavior on color { ColorAnimation { duration: Theme.motionShort } }
      Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }

      Icon {
        anchors.centerIn: parent
        kind: ConfigPanel.isLinked(root.groupId) ? "swap" : "link-simple"
        size: 18
        color: ConfigPanel.isLinked(root.groupId)
          ? Theme.accent
          : (linkArea.containsMouse ? Theme.foreground : Qt.alpha(Theme.muted, 0.95))
        Behavior on color { ColorAnimation { duration: Theme.motionShort } }
      }

      MouseArea {
        id: linkArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ConfigPanel.toggleLink(root.groupId)
      }
    }
  }

  // ── Los miembros ─────────────────────────────────────────────────────────
  Column {
    id: body
    anchors.top: head.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: root.bodyGap
    spacing: root.compact ? 2 : Theme.rowGap

    Repeater {
      model: root.modelData.members

      delegate: SettingRow {
        // Sin `required property var modelData`: ya lo declara SettingRow, y
        // redeclararlo aquí deja una required sin rellenar y el delegate no se
        // crea. `grouped` quita la tarjeta propia: dentro de un grupo, la
        // superficie es la del grupo. Dos tarjetas anidadas (la del grupo y la
        // de cada fila) son dos bordes y dos sombras por lo mismo.
        grouped: true
        width: parent ? parent.width : 0
      }
    }
  }
}
