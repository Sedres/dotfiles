import QtQuick
import Qt5Compat.GraphicalEffects

import qs.services

// Previsualización de un fondo de pantalla (16:9): imagen recortada a las
// esquinas del radio (OpacityMask, porque `clip` de Rectangle no recorta al
// radio) con un anillo encima. Mismo lenguaje que la shell: borde tenue que
// se ilumina con el acento al hover ("el anillo"). Marcas de estado:
//  - current (fondo aplicado): anillo de acento permanente + punto de estado.
//  - highlighted (centrada en el carrusel): anillo de acento sin punto.
// El clic se propaga con la señal `clicked`: quien la recibe decide (en el
// carrusel: centrarla, o aplicarla si ya está centrada). La escala/posición
// la controla el carrusel (sin hover-scale aquí para no pelearse).
//
// `load` lo pone el carrusel y es lo que hace que esto cargue deprisa: los
// fondos de esta carpeta son JPEG de hasta 9830x5529 (54 Mpx), así que
// decodificarlos todos a la vez (y en el hilo de la GUI, que es el defecto
// de `Image`) congelaba la shell al abrir el selector. Con `load` solo se
// piden las miniaturas que están a la vista y la decodificación va en segundo
// plano: el panel aparece de inmediato y las piezas se van colocando.
Item {
  id: root

  property string file: ""          // ruta absoluta (para aplicar)
  property string path: ""          // file:// para la Image
  property bool current: false      // es el fondo aplicado ahora
  property bool highlighted: false  // es la marcada/centrada del carrusel
  property bool load: true          // el carrusel pide solo las piezas a la vista

  // Proporciones: las dimensiones las da el contenedor (carrusel 16:9).
  readonly property real radius: 14

  signal clicked()

  // Base: se ve mientras la imagen no está lista (respaldo discreto, con
  // latido para que se lea como "cargando" y no como miniatura rota).
  // `NumberAnimation` en bucle en vez de `Timer` por el mismo motivo que el
  // `Delayer`: los temporizadores de QML son poco fiables en QS 0.3.1.
  Rectangle {
    id: frame
    anchors.fill: parent
    radius: root.radius
    color: Qt.alpha(Settings.foreground, 0.08)
    visible: root.load && img.status !== Image.Ready

    SequentialAnimation on opacity {
      running: frame.visible
      loops: Animation.Infinite
      NumberAnimation {
        from: 1; to: 0.4
        duration: 620
        easing.type: Easing.InOutSine
      }
      NumberAnimation {
        from: 0.4; to: 1
        duration: 620
        easing.type: Easing.InOutSine
      }
    }
  }

  // Imagen redondeada (la capa la recorta a las esquinas del radio).
  Item {
    id: thumb
    anchors.fill: parent
    visible: img.status === Image.Ready
    // La capa (un render target aparte + una pasada de máscara por miniatura)
    // solo se activa cuando la imagen está en pantalla: con las 13 delegadas
    // vivas a la vez eran 13 FBO y 13 máscaras en cada frame, aunque estuvieran
    // ocultas.
    layer.enabled: root.load && img.status === Image.Ready
    layer.effect: OpacityMask {
      maskSource: Rectangle {
        width: thumb.width
        height: thumb.height
        radius: root.radius
      }
    }

    Image {
      id: img
      anchors.fill: parent
      source: root.load ? root.path : ""
      fillMode: Image.PreserveAspectCrop
      // Decodificación en segundo plano: en la GUI, abrir el selector con
      // fondos de 8K paralizaba el shell (y el panel "tardaba en aparecer").
      asynchronous: true
      // Se pide a la mitad de resolución lógica (~886x498), de sobra para
      // pintar la previsualización y mucho más barato que traer los 54 Mpx.
      sourceSize.width: root.width * 2
      sourceSize.height: root.height * 2
    }
  }

  // Anillo POR ENCIMA de la imagen (el borde de un Rectangle se dibuja debajo
  // de sus hijos; por eso va en su propia capa). Hover: se ilumina con el
  // acento; current/highlighted: anillo de acento permanente.
  Rectangle {
    id: ring
    anchors.fill: parent
    radius: root.radius
    color: "transparent"
    border.width: (marea.containsMouse || root.current || root.highlighted) ? 2 : 1
    border.color: (root.current || root.highlighted)
      ? Qt.alpha(Settings.accent, 0.95)
      : (marea.containsMouse
        ? Qt.alpha(Settings.accent, 0.75)
        : Qt.alpha(Settings.foreground, 0.16))
    Behavior on border.color { ColorAnimation { duration: 120 } }
    Behavior on border.width { NumberAnimation { duration: 120 } }
  }

  // Punto de estado: marca el fondo aplicado (independiente de la marcada).
  Rectangle {
    visible: root.current
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.rightMargin: 4
    anchors.bottomMargin: 4
    width: 11
    height: 11
    radius: 5.5
    color: Settings.accent
    border.color: Settings.background
    border.width: 2.5
  }

  MouseArea {
    id: marea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
