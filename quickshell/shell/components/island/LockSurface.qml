import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.components.island

// Superficie de la pantalla de bloqueo (ext-session-lock-v1). `shell.qml` la
// instancia una vez por pantalla cuando `Lock.locked` está puesto.
//
// FONDO = TU ESCRITORIO REAL Y BORROSO (versión niri del truco de caelestia):
//   - caelestia usa `ScreencopyView` (captura en vivo por wlr-screencopy) + blur.
//     En niri eso NO funciona: estando bloqueado devuelve un frame negro, así
//     que el equivalente es capturar el escritorio justo ANTES de bloquear con
//     grim, a `/tmp/quickshell-lock-bg.png` (lo hace `Lock.lock()`).
//   - Aquí se pinta esa imagen a pantalla completa, se pasa por `MultiEffect`
//     (blur 64, el que usa caelestia) y se apaga con un velo oscuro para que el
//     contenido se lea. Si no hay captura, se usa el wallpaper de reserva.
//
// PANEL = RECTÁNGULO APAISADO CON EL LENGUAJE DEL PANEL DEL ISLAND:
//   - Negro `Settings.background` + filo de silueta a 1px + radio 28 (igual que
//     la cápsula del island), centrado y más ANCHO que alto.
//   - Dentro, dos columnas separadas por un filo vertical: a la izquierda la
//     identidad (avatar, reloj, fecha y media) y a la derecha la autenticación
//     (contraseña/error) con el chip de red/batería al pie.
//   - SIN botones de energía: desde el bloqueo se entra, no se apaga (el login
//     de SDDM sí los tiene, que ahí apagar tiene sentido). Por eso el panel es
//     un poco más BAJO que antes: sin la fila de energía no hace falta tanto.
//
// ANIMACIÓN = EL CUADRO SALE DEL CENTRO Y SE DESPLIEGA:
//   - El cuadro (`lockContent`) nace encogido y translúcido en el centro.
//   - Luego SE DESPLIEGA hasta el panel: ancho y alto crecen, el radio se
//     asienta y el contenido se compone escalonado con los `Stage`. Sin giro: ya
//     no hay candado que girar y el filo de acento marca el origen.
//   - Al desbloquear hace todo lo inverso y solo entonces baja `locked`.
WlSessionLockSurface {
  id: surface

  // Color de respaldo bajo el fondo (tinte muy oscuro del accent): cubre el
  // primer fotograma y el caso raro de que no haya ni captura ni wallpaper.
  readonly property color lockBackdrop: {
    var a = Settings.accent
    return Qt.darker(Qt.rgba(a.r, a.g, a.b, 1), 8)
  }
  color: surface.lockBackdrop

  // ── Geometría del morph ───────────────────────────────────────────────────
  // El panel final imita los paneles anchos del island: un rectángulo APAISADO.
  readonly property real startSize: 132          // cuadrado inicial (candado)
  readonly property real startRadius: startSize / 4
  readonly property real panelW: Math.min(720, Math.max(420, surface.width - 160))
  // El alto del panel crece con el reproductor (la barra de `LockMedia` va a la
  // altura del resto del sistema). Sin la fila de energía el mínimo baja: la
  // columna de autenticación ya no necesita esos ~70px de más.
  readonly property real panelH: Media.available ? 380 + (Theme.sliderThumbH - 16) : 260
  readonly property real panelRadius: 28

  // Saludo según la hora y inicial del usuario (recuperados del diseño
  // anterior): el avatar es la inicial dentro de un círculo de acento.
  readonly property string greeting: {
    var h = new Date().getHours()
    if (h < 6) return Lang.tr("lock.greet.night")
    if (h < 13) return Lang.tr("lock.greet.morning")
    if (h < 20) return Lang.tr("lock.greet.afternoon")
    return Lang.tr("lock.greet.night")
  }
  readonly property string initial: Lock.user !== ""
    ? Lock.user.charAt(0).toUpperCase() : "?"

  // La foto de perfil del usuario: el MISMO `~/.face.icon` que pinta el login
  // de SDDM, así el lock y el greeter muestran la misma cara. Si no existe, el
  // `Image` se queda en `Null` y reaparece la inicial. `Quickshell.env` puede
  // devolver la cadena "null" (no vacía) si `$HOME` no tiene valor.
  readonly property string faceUrl: {
    var home = String(Quickshell.env("HOME") || "")
    if (home === "" || home === "null")
      return ""
    return "file://" + home + "/.face.icon"
  }

  readonly property string wallpaperUrl: {
    var w = Settings.wallpaper
    if (w !== "" && w !== undefined)
      return "file://" + w
    return ""
  }

  // Fondo: el escritorio real capturado justo antes de bloquear (Lock lo toma
  // con grim mientras aún se ve); si no hay captura, el wallpaper.
  readonly property string bgSource: {
    if (Lock.lockBgPath !== "")
      return "file://" + Lock.lockBgPath
    return surface.wallpaperUrl
  }

  // ── Estado ────────────────────────────────────────────────────────────────
  property bool started: false      // ha arrancado la entrada
  property bool contentIn: false    // los bloques del panel pueden componerse
  property bool leaving: false      // desbloqueando

  // La superficie nace SIN tamaño (0×0): la entrada no arranca hasta tener
  // tamaño real (para que el anclaje al centro sea correcto).
  Timer {
    id: enterTimer
    interval: 90
    running: !surface.started && !surface.leaving && surface.width > 400 && surface.height > 300
    onTriggered: surface.start()
  }

  function start(): void {
    if (surface.started) return
    surface.started = true
    bgIn.restart()
    enterAnim.restart()
    growTimer.restart()
  }

  function grow(): void {
    surface.contentIn = true
    growAnim.restart()
  }

  function leave(): void {
    if (surface.leaving) return
    surface.leaving = true
    surface.contentIn = false
    growTimer.stop()
    growAnim.stop()
    bgIn.stop()
    shrinkAnim.restart()
  }

  // ── Fondo: escritorio capturado + blur ────────────────────────────────────
  Item {
    id: background
    anchors.fill: parent
    opacity: 0
    layer.enabled: true
    layer.effect: MultiEffect {
      autoPaddingEnabled: false
      blurEnabled: true
      blur: 1
      blurMax: 64
      blurMultiplier: 1
    }

    // El escritorio real, capturado justo antes de bloquear (Lock.lockBgPath);
    // si no hay captura, el wallpaper de reserva.
    Image {
      id: bgImg
      anchors.fill: parent
      source: surface.bgSource
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      smooth: true
      visible: surface.bgSource !== ""
    }

    // Velo suave: el panel del island es NEGRO, así que el fondo no puede quedar
    // tan oscuro o el panel desaparece; con este velo el escritorio borroso aún
    // se ve (contexto) pero el panel negro y su filo contrastan.
    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0.03, 0.02, 0.05, 0.22)
    }
  }

  NumberAnimation {
    id: bgIn
    target: background
    property: "opacity"
    to: 1
    duration: 320
    easing.type: Easing.OutCubic
  }

  // Clic en cualquier sitio (fuera de los botones): al campo de contraseña.
  MouseArea {
    anchors.fill: parent
    onClicked: pin.forceActiveFocus()
  }

  Connections {
    target: Lock
    function onClosingChanged() { if (Lock.closing) surface.leave() }
    function onFailedChanged() {
      if (Lock.failed > 0) {
        pin.text = ""
        shakeAnim.restart()
        pin.forceActiveFocus()
      }
    }
  }

  // ── El cuadro que sale del medio ──────────────────────────────────────────
  Item {
    id: lockContent

    anchors.centerIn: parent
    implicitWidth: surface.startSize
    implicitHeight: surface.startSize
    width: implicitWidth
    height: implicitHeight
    scale: 0
    opacity: 0

    // Fondo del cuadro/panel: MISMO lenguaje que la cápsula del island
    // (negro de fondo + filo de silueta a 1px), sin sombra. Mientras nace lleva
    // el filo teñido de acento —para que se vea de dónde sale— y al desplegarse
    // se relaja al filo de silueta.
    Rectangle {
      id: lockBg
      anchors.fill: parent
      radius: surface.startRadius
      color: Settings.background
      border.color: surface.contentIn ? Theme.silhouette(Settings.foreground) : Qt.alpha(Settings.accent, 0.5)
      border.width: surface.contentIn ? 1 : 1.5
      Behavior on border.color { ColorAnimation { duration: 220 } }
      Behavior on border.width { NumberAnimation { duration: 220 } }
    }

    // Contenido, recortado a la caja: conforme esta crece, va DESTAPÁNDOSE.
    Item {
      id: clipBox
      anchors.fill: parent
      clip: true

      Item {
        id: content
        anchors.centerIn: parent
        width: surface.panelW
        height: surface.panelH

        // ── Columna izquierda: identidad (reloj / fecha / media) ────────────
        Column {
          id: leftCol
          anchors.left: parent.left
          anchors.leftMargin: 34
          anchors.right: sep.left
          anchors.rightMargin: 26
          anchors.verticalCenter: parent.verticalCenter
          spacing: 12

          // Avatar + saludo (recuperados del diseño anterior: la inicial del
          // usuario en un círculo de acento y "Buenos días, usuario").
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 100
            Item {
              width: parent.width
              height: 52
              Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 52
                height: 52

                // Anillo/fondo de acento: detrás de la foto, y lo que se ve
                // cuando no hay foto.
                Rectangle {
                  anchors.fill: parent
                  radius: width / 2
                  color: Qt.alpha(Settings.accent, 0.18)
                  border.color: Qt.alpha(Settings.accent, 0.45)
                  border.width: 1
                }

                // La foto de perfil, recortada en círculo con una máscara (el
                // `clip` de un rectángulo no redondea las esquinas). Sin foto,
                // queda oculta y se ve la inicial.
                Image {
                  id: face
                  anchors.fill: parent
                  source: surface.faceUrl
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  smooth: true
                  mipmap: true
                  visible: false
                }
                Item {
                  id: faceMask
                  anchors.fill: parent
                  visible: false
                  layer.enabled: true
                  Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "white"
                  }
                }
                MultiEffect {
                  anchors.fill: parent
                  source: face
                  maskEnabled: true
                  maskSource: faceMask
                  visible: face.status === Image.Ready
                }

                Text {
                  anchors.centerIn: parent
                  visible: face.status !== Image.Ready
                  text: surface.initial
                  font.pixelSize: 22
                  font.weight: Font.DemiBold
                  color: Settings.accent
                  textFormat: Text.PlainText
                }
              }
            }
          }

          // Saludo + usuario
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 120
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: surface.greeting + (Lock.user !== "" ? ", " + Lock.user : "")
              font.pixelSize: 13
              color: Settings.muted
              textFormat: Text.PlainText
            }
          }

          // Hora
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 150
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: Time.time
              font.pixelSize: 62
              font.weight: Font.Light
              color: Settings.foreground
              textFormat: Text.PlainText
            }
          }

          // Fecha
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 195
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: Time.date
              font.pixelSize: 14
              font.capitalization: Font.AllUppercase
              color: Settings.accent
              textFormat: Text.PlainText
            }
          }

          // Media (solo si hay reproductor; colapsa si no)
          Stage {
            width: parent.width
            height: Media.available ? childrenRect.height : 0
            visible: Media.available
            pop: surface.contentIn
            exit: surface.leaving
            delay: 245
            LockMedia {
              width: parent.width
            }
          }
        }

        // Filo vertical que separa identidad y autenticación.
        Rectangle {
          id: sep
          anchors.right: rightCol.left
          anchors.rightMargin: 26
          anchors.verticalCenter: parent.verticalCenter
          width: 1
          height: parent.height - 58
          color: Theme.silhouette(Settings.foreground)
        }

        // ── Columna derecha: autenticación (contraseña / error / estado) ────
        Column {
          id: rightCol
          anchors.right: parent.right
          anchors.rightMargin: 34
          anchors.verticalCenter: parent.verticalCenter
          width: 300
          spacing: 14

          // Etiqueta de la sección (como las cabeceras del panel del island).
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 180
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: Lang.tr("lock.password")
              font.pixelSize: 12
              color: Qt.alpha(Settings.muted, 0.9)
              textFormat: Text.PlainText
            }
          }

          // Contraseña (acción principal)
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 230
            Item {
              id: pinRow
              width: parent.width
              height: 54

              property real shake: 0

              Rectangle {
                id: pinBox
                anchors.fill: parent
                transform: Translate { x: pinRow.shake }
                radius: Theme.pill(height)
                color: pin.activeFocus ? Qt.alpha(Settings.accent, 0.16) : Qt.alpha(Settings.foreground, 0.07)
                border.color: pin.activeFocus ? Qt.alpha(Settings.accent, 0.9) : Qt.alpha(Settings.foreground, 0.28)
                border.width: pin.activeFocus ? 1.5 : 1
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on border.color { ColorAnimation { duration: 140 } }
                Behavior on border.width { NumberAnimation { duration: 140 } }

                Text {
                  anchors.left: parent.left
                  anchors.leftMargin: 18
                  anchors.verticalCenter: parent.verticalCenter
                  text: String.fromCodePoint(0xF023)    // fa-lock
                  font.family: Theme.fontSymbols
                  font.pixelSize: 15
                  color: pin.activeFocus ? Qt.alpha(Settings.accent, 0.9) : Qt.alpha(Settings.muted, 0.9)
                  Behavior on color { ColorAnimation { duration: 140 } }
                  textFormat: Text.PlainText
                }

                TextInput {
                  id: pin
                  anchors.left: parent.left
                  anchors.leftMargin: 46
                  anchors.right: goBtn.left
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  echoMode: TextInput.Password
                  passwordCharacter: "•"
                  passwordMaskDelay: 0
                  font.pixelSize: 15
                  color: Settings.foreground
                  cursorVisible: activeFocus
                  selectionColor: Qt.alpha(Settings.accent, 0.5)
                  selectedTextColor: Settings.foreground
                  selectByMouse: true
                  clip: true
                  onAccepted: surface.submitPassword()
                  Keys.onEscapePressed: (e) => { e.accepted = true; pin.text = "" }
                }

                Text {
                  anchors.left: pin.left
                  anchors.verticalCenter: parent.verticalCenter
                  text: "••••••••"
                  font.pixelSize: 15
                  color: Qt.alpha(Settings.muted, 0.5)
                  visible: pin.text === ""
                  textFormat: Text.PlainText
                }

                Rectangle {
                  id: goBtn
                  width: 38
                  height: 38
                  radius: 19
                  anchors.right: parent.right
                  anchors.rightMargin: 8
                  anchors.verticalCenter: parent.verticalCenter
                  color: goHover.containsMouse || goHover.containsPress
                    ? Qt.alpha(Settings.accent, 0.38) : Qt.alpha(Settings.accent, 0.2)
                  border.color: Qt.alpha(Settings.accent, 0.5)
                  border.width: 1
                  Behavior on color { ColorAnimation { duration: 120 } }

                  Text {
                    anchors.centerIn: parent
                    text: Lock.busy ? "…" : Glyphs.check
                    font.family: Theme.fontPhosphor
                    font.pixelSize: 16
                    color: Settings.accent
                    textFormat: Text.PlainText
                  }
                  MouseArea {
                    id: goHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: surface.submitPassword()
                  }
                }
              }

              SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: pinRow; property: "shake"; to: -9; duration: 45 }
                NumberAnimation { target: pinRow; property: "shake"; to: 8; duration: 60 }
                NumberAnimation { target: pinRow; property: "shake"; to: -6; duration: 60 }
                NumberAnimation { target: pinRow; property: "shake"; to: 5; duration: 60 }
                NumberAnimation { target: pinRow; property: "shake"; to: 0; duration: 60 }
              }
            }
          }

          // Error de autenticación (colapsa si no hay)
          Stage {
            width: parent.width
            height: Lock.error !== "" ? childrenRect.height : 0
            pop: surface.contentIn
            exit: surface.leaving
            delay: 270
            Text {
              width: parent.width
              height: 16
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              text: Lock.error
              font.pixelSize: 12
              color: Theme.danger
              visible: Lock.error !== ""
              textFormat: Text.PlainText
            }
          }

          // Estado: red y batería en el MISMO chip circular de la burbuja de
          // estado del island. El anillo `BatteryArc` (nivel) rodea al icono de
          // red `NetIcon` (señal real / cable / sin red, con el color del túnel
          // VPN) y, si hay corriente, el rayo asoma en el hueco inferior del
          // anillo. A la derecha va el porcentaje, en el color del nivel.
          //
          // Sustituye a la fila vieja (glifo Phosphor de tres barras + "NN %"):
          // aquel redondeaba el nivel a bajo/medio/alto y no compartía figura
          // con el island; ahora los dos hablan el mismo idioma.
          Stage {
            width: parent.width
            pop: surface.contentIn
            exit: surface.leaving
            delay: 290
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: 10

              // El chip: disco tenue + anillo + icono. El disco es la misma
              // "tapa" del panel y da cuerpo a la pieza cuando no hay batería
              // (sin anillo, el icono quedaría suelto sobre el negro del panel).
              Item {
                width: 36
                height: 36
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                  anchors.fill: parent
                  radius: width / 2
                  color: Qt.alpha(Settings.foreground, 0.07)
                }

                BatteryArc {
                  anchors.fill: parent
                  z: 1
                  visible: Battery.present
                }

                NetIcon {
                  anchors.centerIn: parent
                  width: 20
                  height: 20
                  z: 2
                }

                // Rayo de carga, en el hueco que el anillo abre abajo (ver
                // `BatteryArc`). Sin contorno: al caer en el hueco no hay línea
                // debajo que lo cruce.
                Text {
                  visible: Battery.present
                  anchors.horizontalCenter: parent.horizontalCenter
                  anchors.bottom: parent.bottom
                  font.family: Theme.fontPhosphor
                  font.pixelSize: 9
                  text: Glyphs.lightning
                  color: Settings.foreground
                  z: 3
                  opacity: (Battery.acOnline || Battery.charging) ? 1 : 0
                  Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
              }

              // El porcentaje: la lectura en número, en el color del nivel
              // (verde/acento/ámbar/rojo), el mismo del anillo. Sin batería, se
              // calla y el chip queda solo con el icono de red.
              Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: Battery.present
                text: Battery.level + " %"
                font.pixelSize: 20
                font.weight: Font.Bold
                color: Theme.batteryColor(Battery.level)
                textFormat: Text.PlainText
                Behavior on color { ColorAnimation { duration: 350; easing.type: Easing.OutCubic } }
              }
            }
          }
        }
      }
    }
  }

  // El campo de contraseña es lo único que recibe teclado: se re-afirma solo
  // (la (re)activación de la ventana al tomar el teclado pisa el foco).
  Timer {
    interval: 100
    repeat: true
    running: surface.contentIn && !surface.leaving
    onTriggered: if (!pin.activeFocus) pin.forceActiveFocus()
  }

  // ── Animaciones ───────────────────────────────────────────────────────────
  // 1) Nacimiento: el cuadro brota del centro (encogido y translúcido) con un
  //    levísimo rebote. Sin giro: sin el candado, girar un cuadro vacío no
  //    aporta; el filo de acento marca el origen.
  ParallelAnimation {
    id: enterAnim
    NumberAnimation { target: lockContent; property: "scale"; from: 0; to: 1; duration: 340; easing.type: Easing.OutBack }
    NumberAnimation { target: lockContent; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
  }

  Timer {
    id: growTimer
    interval: 280
    onTriggered: surface.grow()
  }

  // 2) Despliegue: el cuadro se estira hasta el panel ancho. La anchura tira
  //    primero (se abre a lo ancho) y la altura la sigue para asentarse, con el
  //    radio relajándose. El contenido entra escalonado con los `Stage`.
  ParallelAnimation {
    id: growAnim
    NumberAnimation { target: lockContent; property: "implicitWidth"; to: surface.panelW; duration: 500; easing.type: Easing.OutCubic }
    NumberAnimation { target: lockContent; property: "implicitHeight"; to: surface.panelH; duration: 560; easing.type: Easing.OutCubic }
    NumberAnimation { target: lockBg; property: "radius"; to: surface.panelRadius; duration: 500; easing.type: Easing.OutCubic }
  }

  // 3) Salida: lo inverso; el cuadro se recoge al centro, se apaga y solo
  //    entonces se baja el bloqueo.
  ParallelAnimation {
    id: shrinkAnim
    NumberAnimation { target: lockContent; property: "implicitWidth"; to: surface.startSize; duration: 360; easing.type: Easing.InCubic }
    NumberAnimation { target: lockContent; property: "implicitHeight"; to: surface.startSize; duration: 360; easing.type: Easing.InCubic }
    NumberAnimation { target: lockBg; property: "radius"; to: surface.startRadius; duration: 360; easing.type: Easing.InCubic }
    NumberAnimation { target: lockContent; property: "opacity"; to: 0; duration: 280; easing.type: Easing.InCubic }
    NumberAnimation { target: background; property: "opacity"; to: 0; duration: 420; easing.type: Easing.InCubic }
    onFinished: Lock.finishUnlock()
  }

  // ── Autenticación ─────────────────────────────────────────────────────────
  function submitPassword(): void {
    if (Lock.busy || Lock.closing) return
    var pw = pin.text
    if (pw === "") return
    pin.text = ""
    Lock.submit(pw)
  }
}
