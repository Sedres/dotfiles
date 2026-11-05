import QtQuick
import QtQuick.Layouts
import qs.services

    Item {
  id: root
  property var island: null

  // Modo barra: en la barra extendida la hora YA está en la barra, así que el
  // contenido no reserva la banda superior del reloj. El alto de la tarjeta
  // (BarLayout) descuenta esos mismos píxeles, de modo que el carrusel sube y
  // el historial conserva el mismo sitio. En la isla no cambia nada.
  property bool barMode: false
anchors.fill: parent
visible: island.today && island.door
opacity: island.today && island.door ? 1 : 0
Behavior on opacity { NumberAnimation { duration: Theme.durFade } }

// Clic en la banda del reloj → recoge la vista (como el ✕ del panel). En la
// barra no hay banda: el clic en el reloj ya lo lleva BarClock.
MouseArea {
  anchors.top: parent.top
  anchors.left: parent.left
  anchors.right: parent.right
  height: root.barMode ? 0 : Settings.surfaceSizes.collapsed.height
  enabled: !root.barMode
  cursorShape: Qt.PointingHandCursor
  onClicked: Today.close()
}

// Carrusel de fechas: el diseño de siempre (rueda de cifras, chip del día
// centrado) y a la vez el SELECTOR DE DÍA de todo lo de abajo. Su alto lo
// pone Today (112 con el carrusel, la tarjeta de la previsualización + 36
// con ella abierta) y, como el de la banda, todo pasa por Today.openHeight.
DateWheel {
  id: dateWheel
  anchors.left: parent.left
  anchors.right: parent.right
  anchors.top: parent.top
  anchors.topMargin: root.barMode ? 6 : Settings.surfaceSizes.collapsed.height + 6
}

// BANDA del GESTOR: la agenda completa o el formulario. Se despliega con el
// clic DERECHO en el cuadro del día (o con [+ Nuevo] / Enter) y se recoge
// con el mismo clic o con Escape. Es un hueco exclusivo con la
// previsualización: solo hay una agenda en pantalla. Lo ÚNICO que, junto
// con la previsualización, cambia el alto de la cápsula, siempre en la
// misma medida (Today.bandHeight), así que la silueta del capturador de
// clics (que usa la misma Today.openHeight) sigue a la píldora.
CalendarCard {
  id: band
  anchors.left: parent.left
  anchors.right: parent.right
  anchors.top: dateWheel.bottom
  anchors.topMargin: 10
  height: Today.bandHeight
  visible: Today.bandOpen
  opacity: Today.bandOpen ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
  scale: Today.bandOpen ? 1 : 0.97
  transformOrigin: Item.Top
  Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
}

// Historial de notificaciones de la sesión. Su borde superior es el de lo
// que haya encima —carrusel o banda— con el mismo hueco en los dos casos,
// de modo que la banda de pulsación del historial coincide siempre con la
// silueta que PanelCatcher deja pasar.
NotifHistory {
  anchors.left: parent.left
  anchors.right: parent.right
  anchors.top: Today.bandOpen ? band.bottom : dateWheel.bottom
  anchors.topMargin: 10
  anchors.bottom: parent.bottom
  anchors.bottomMargin: 12
}
    }
