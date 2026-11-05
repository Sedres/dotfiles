import QtQuick
import qs.services

// Banner/toast de una notificación.
//
// Es el mismo contenido en los dos estilos: dentro de la cápsula de la isla y
// como tarjeta suelta bajo la barra extendida. Se extrajo de Island.qml para no
// tener dos versiones del icono circular, el anillo de cuenta atrás y los dos
// textos; el fondo lo pone quien lo aloja (la cápsula o la tarjeta del toast).
//
// - Clic en cualquier punto: cierra el banner.
// - Sin fondo propio: así sirve igual sobre la cápsula que sobre una tarjeta.
Item {
  id: root

  // Lo enciende el dueño: `island.notif && island.door` en la isla,
  // `Notifications.osdActive` en la barra.
  property bool shown: false
  // Datos opcionales: en la barra extendida se congelan al llegar la
  // notificación, para que una pila de toasts no se reescriba con la última.
  property string appName: Notifications.appName
  property string appIcon: Notifications.appIcon
  property string appIconPath: Notifications.appIconPath
  property string summary: Notifications.summary
  property string body: Notifications.body
  property int urgency: Notifications.urgency
  property color stripeColor: Notifications.stripeColor
  property real bannerProgress: Notifications.bannerProgress
  // En la pila de la barra extendida cada aviso cuenta su propio tiempo.
  property bool selfProgress: false
  property int duration: Settings.notifyDuration
  NumberAnimation on bannerProgress {
    from: 1
    to: 0
    duration: root.duration
    running: root.shown && root.selfProgress
  }
  // Duración del fundido. En la barra extendida se pone a 0 para que un aviso
  // se retire al instante cuando otro lo sustituye (OSD o notificación) y no
  // se solapen durante el fundido.
  property int fadeDuration: Theme.durFade

  anchors.fill: parent
  visible: opacity > 0.01
  opacity: root.shown ? 1 : 0
  Behavior on opacity { NumberAnimation { duration: root.fadeDuration } }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: Notifications.closeCurrent()
    cursorShape: Qt.PointingHandCursor
  }

  // Contenido: icono redondo (40 px) con el anillo de urgencia a su alrededor
  // + columna título/body. Si la app manda una imagen como icono (la captura de
  // selección pasa el PNG guardado) el círculo muestra la previsualización de la
  // captura en vez del chip con la inicial.
  Item {
    anchors.fill: parent
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    anchors.topMargin: 7
    anchors.bottomMargin: 7

    // Caja del icono: 48×48 (el anillo queda concéntrico alrededor del círculo
    // de 40 px, con 1 px de aire entre trazo e icono).
    Item {
      id: notifIconBox
      width: 48
      height: 48
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter

      // Icono de la app si viene como ruta (o URL file:// de apps que la mandan
      // así p. ej. vía D-Bus).
      Image {
        id: appIconImage
        anchors.centerIn: parent
        width: 40
        height: 40
        source: root.appIconPath
        sourceSize.width: 80
        sourceSize.height: 80
        fillMode: Image.PreserveAspectCrop
        visible: source !== "" && status === Image.Ready
      }

      // Recortado a círculo pintando las esquinas con el color del fondo (el
      // `clip` de Rectangle no recorta al radio y los Shape/ShapePath no trazan
      // bien en esta build de Qt — ver NotifRing, que por eso usa Canvas). La
      // máscara pinta SIEMPRE: sobre la cápsula es invisible, sobre el icono
      // pinta las esquinas. Rectángulo 42×42 con agujero circular de radio 20
      // (relleno evenodd, 1 px más grande que el icono). Sin gate de
      // visibilidad: un Canvas creado oculto no repinta al mostrarse.
      Canvas {
        id: appIconMask
        anchors.centerIn: parent
        x: -1; y: -1
        width: 42; height: 42
        antialiasing: true
        onPaint: {
          var ctx = getContext("2d")
          ctx.clearRect(0, 0, 42, 42)
          ctx.beginPath()
          ctx.rect(0, 0, 42, 42)
          ctx.moveTo(41, 21)
          ctx.arc(21, 21, 20, 0, Math.PI * 2, false)
          ctx.fillStyle = Settings.background
          ctx.fill("evenodd")
        }
      }

      // Un Canvas solo repinta cuando alguien se lo pide, y su `onPaint` lee
      // `Settings.background`. Sin esto, cambiar el fondo en caliente dejaba la
      // máscara recortando contra el color viejo (halo claro alrededor).
      Connections {
        target: Settings
        ignoreUnknownSignals: true
        function onBackgroundChanged() {
          appIconMask.requestPaint()
        }
      }

      // Chip circular con la inicial si la app no manda icono.
      Rectangle {
        id: iconChip
        anchors.centerIn: parent
        width: 40
        height: 40
        radius: 20
        color: Qt.alpha(root.stripeColor, 0.25)
        visible: !appIconImage.visible

        Text {
          anchors.centerIn: parent
          text: root.appName.length > 0
            ? root.appName.charAt(0).toUpperCase() : "!"
          color: Settings.foreground
          font.pixelSize: 17
          font.weight: Font.DemiBold
        }
      }

      // Anillo de cuenta atrás alrededor del icono (se vacía en sentido horario
      // durante la duración del banner).
      NotifRing {
        anchors.fill: parent
        progress: root.bannerProgress
        strokeColor: root.stripeColor
      }
    }

    Column {
      anchors.left: notifIconBox.right
      anchors.leftMargin: 10
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2

      Text {
        width: parent.width
        elide: Text.ElideRight
        text: root.summary
        color: Settings.foreground
        font.pixelSize: 13
        font.weight: Font.DemiBold
      }

      Text {
        width: parent.width
        visible: root.body !== ""
        elide: Text.ElideRight
        text: root.body
        color: Settings.muted
        font.pixelSize: 11
      }
    }
  }
}
