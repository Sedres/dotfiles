import QtQuick
import Qt5Compat.GraphicalEffects
import qs.services

// Módulo de medios de la barra EXTENDIDA.
//
// En la isla los medios son una burbuja circular al lado del pill que se
// transforma en el panel. En una barra eso no encaja: la burbuja flotando en el
// centro de la nada se lee mal. Aquí es una pieza más del extremo derecho, a la
// izquierda del tray: miniatura circular con el anillo de progreso (la MISMA
// MediaArc de la burbuja), título elidido y artista debajo.
//
// - Sin reproductor no ocupa sitio (`shown`): el tray se queda solo.
// - Clic: abre/cierra el panel de medios, que cae bajo la barra.
// - El panel NO vive aquí: lo pinta ExtendedSurfaces. Este módulo es solo la
//   entrada, como los de BarStatus.
Item {
  id: root

  // Se oculta entero cuando no hay nada sonando. El ancho acompaña para que
  // ExtendedBar pueda reservarle hueco sin dejar un agujero a la izquierda del
  // tray. `clip` es clave: al pasar a 0 de ancho, el contenido (miniatura y
  // texto) se recorta en vez de quedarse pintado por encima del tray/wifi.
  readonly property bool shown: Media.available
  implicitWidth: root.shown ? 190 : 0
  implicitHeight: BarMetrics.height
  width: implicitWidth
  height: implicitHeight
  clip: true

  // Clic sobre el módulo: el mismo toggle que la burbuja de la isla.
  readonly property bool active: Surfaces.active === "media"

  Rectangle {
    anchors.fill: parent
    anchors.leftMargin: 4
    anchors.rightMargin: 4
    radius: height / 2
    visible: root.shown
    color: root.active
      ? Qt.alpha(Settings.accent, 0.16)
      : (mediaArea.containsMouse ? Qt.alpha(Settings.foreground, 0.08) : "transparent")
    Behavior on color { ColorAnimation { duration: 140 } }
  }

  Row {
    anchors.fill: parent
    anchors.leftMargin: 12
    anchors.rightMargin: 12
    spacing: 9
    visible: root.shown

    // Miniatura circular con el anillo de progreso alrededor, como el disco en
    // reposo de MediaBubble. El `Image` no se recorta a círculo con `clip`
    // (recorta al cuadrado), así que se usa la misma OpacityMask.
    Item {
      anchors.verticalCenter: parent.verticalCenter
      width: 24
      height: 24

      MediaArc {
        anchors.fill: parent
        fraction: Media.progress
        visible: Media.available
      }

      Rectangle {
        anchors.centerIn: parent
        width: 18
        height: 18
        radius: 9
        color: Qt.alpha(Settings.foreground, 0.06)
      }

      Item {
        anchors.centerIn: parent
        width: 18
        height: 18
        visible: Media.artUrl !== ""
        layer.enabled: true
        layer.effect: OpacityMask {
          maskSource: Rectangle {
            width: 18
            height: 18
            radius: 9
          }
        }
        Image {
          anchors.fill: parent
          source: Media.artUrl
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
      }

      Text {
        anchors.centerIn: parent
        visible: Media.artUrl === ""
        text: Glyphs.music
        font.family: Theme.fontPhosphor
        font.pixelSize: 11
        color: Qt.alpha(Settings.foreground, 0.85)
        textFormat: Text.PlainText
      }
    }

    Column {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width - 24 - 9
      spacing: 1

      Text {
        width: parent.width
        elide: Text.ElideRight
        text: Media.title !== "" ? Media.title : Media.artist
        color: Settings.foreground
        font.pixelSize: 12
        font.weight: Font.DemiBold
        textFormat: Text.PlainText
        maximumLineCount: 1
      }

      Text {
        width: parent.width
        visible: Media.title !== "" && Media.artist !== ""
        elide: Text.ElideRight
        text: Media.artist
        color: Settings.muted
        font.pixelSize: 10
        textFormat: Text.PlainText
        maximumLineCount: 1
      }
    }
  }

  MouseArea {
    id: mediaArea
    anchors.fill: parent
    visible: root.shown
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: Media.toggle()
  }
}
