import QtQuick
import qs.services

// Reloj de la barra EXTENDIDA.
//
// En la isla el reloj es parte del morph: vive dentro del pill, se recorta y se
// oculta cuando el pill se transforma. En una barra persistente eso no vale:
// tiene que quedarse quieto, siempre en el centro, y ser una pieza más del
// marco. Aquí se separa del motor de morphs sin duplicar las caras: reutiliza
// FaceBox (grabación y temporizador) mediante un adaptador que responde como lo
// que FaceBox espera de su «island», pero sin morphs ni puertas.
//
// - Cara de hora: hora + fecha corta. La fecha se cae si el hueco es estrecho.
// - Caras de grabación/temporizador: las mismas de la isla, para que la cuenta
//   se lea igual en los dos estilos.
// - Clic: abre/cierra «Hoy». Rueda: pasa de cara, igual que en la isla.
Item {
  id: root

  // 240 px es el ancho de referencia: cabe la hora con la fecha sin acercarse
  // al tray. ExtendedBar puede recortarlo en pantallas muy estrechas.
  implicitWidth: 240
  implicitHeight: BarMetrics.height
  width: implicitWidth
  height: implicitHeight

  readonly property bool faceOn: Faces.shown !== 0
  readonly property bool showDate: root.width >= 170

  // Adaptador mínimo para FaceBox. No es el island: no hay puerta, ni OSD, ni
  // superficies compitiendo. Solo las tres caras y su alto.
  QtObject {
    id: faceAdapter
    readonly property bool door: true
    readonly property bool osd: false
    readonly property bool wsIndicator: false
    readonly property bool power: false
    readonly property bool wallpaper: false
    readonly property bool launcherMorph: false
    readonly property bool clipboard: false
    readonly property bool emoji: false
    readonly property bool calc: false
    readonly property bool timer: false
    readonly property bool record: false
    readonly property bool keybinds: false
    readonly property bool faceOn: root.faceOn
    readonly property bool faceRec: Faces.shown === 1
    readonly property bool faceTime: Faces.shown === 2
    readonly property real height: root.height
  }

  // Fondo de hover y de módulo activo, con el mismo lenguaje que BarStatus.
  Rectangle {
    anchors.fill: parent
    anchors.leftMargin: 4
    anchors.rightMargin: 4
    radius: height / 2
    color: Surfaces.active === "today"
      ? Qt.alpha(Settings.accent, 0.16)
      : (clockArea.containsMouse ? Qt.alpha(Settings.foreground, 0.08) : "transparent")
    Behavior on color { ColorAnimation { duration: 140 } }
  }

  // Cara de la hora: hora + fecha. Es la única que no se reutiliza de FaceBox
  // porque en la barra lleva la fecha al lado y en el pill no.
  Row {
    id: hourFace
    anchors.centerIn: parent
    spacing: 8
    visible: !root.faceOn

    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: Time.time
      color: Settings.foreground
      font.pixelSize: Math.min(17, BarMetrics.height * 0.44)
      font.weight: Font.DemiBold
      textFormat: Text.PlainText
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: root.showDate
      text: Time.dateBar
      color: Settings.muted
      font.pixelSize: 11
      textFormat: Text.PlainText
    }
  }

  // Grabación y temporizador: la misma pieza que la isla, en modo barra.
  FaceBox {
    id: faces
    island: faceAdapter
    barMode: true
    visible: root.faceOn
  }

  MouseArea {
    id: clockArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: Today.toggle()
    onWheel: wheel => Faces.move(wheel.angleDelta.y > 0 ? 1 : -1)
  }
}
