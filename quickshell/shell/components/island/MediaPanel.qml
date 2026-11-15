import QtQuick
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import qs.components.widgets
import qs.services

// Panel del reproductor (contenido expandido de la burbuja de medios),
// alineado con el lenguaje del resto del shell (Material You / Android 16):
//  - Cabecera: chip del reproductor activo (selector si hay >1, pill con tinte
//    accent y borde). Sin ✕: se cierra con clic fuera (PanelCatcher) o Escape.
//  - Héroe: carátula circular con halo accent que respira con los graves,
//    etiqueta de la fuente en versalitas, título con marquesina si no cabe,
//    artista · app y espectro en vivo a la derecha.
//  - Progreso: la MISMA LevelBar compartida del OSD/brillo/volumen/noche, con
//    los tiempos resaltados y un brillo bajo el tramo reproducido al pasar el
//    ratón o arrastrar. Seek EN VIVO.
//  - Controles centrados: anterior / play‑pausa (con halo que late) / siguiente.
//  - Fondo: portada desenfocada de verdad (MultiEffect) con crossfade al cambiar
//    de pista, velos y lavado del acento. El marco conserva el margen `artInset`
//    para que la expansión siga siendo continua con el disco en reposo.
Item {
  id: root

  // Radio de las esquinas del panel: sigue el MORPH de la burbuja con la
  // misma curva que el shell, para que la máscara y la silueta no se separen
  // ni un píxel durante la expansión.
  property int radius: 32
  Behavior on radius {
    NumberAnimation {
      duration: 380
      easing.type: Easing.OutCubic
    }
  }

  // Selector de reproductor: desplegable abierto.
  property bool selectorOpen: false

  // El panel entero se recorta DE VERDAD a ese radio.
  layer.enabled: true
  layer.effect: OpacityMask {
    maskSource: Rectangle {
      width: root.width
      height: root.height
      radius: root.radius
    }
  }

  // ── Glifos Phosphor-Bold ───────────────────────────────────────────────────
  readonly property string skipBackGlyph: String.fromCodePoint(0xE5A4)    // ph-skip-back
  readonly property string skipForwardGlyph: String.fromCodePoint(0xE5A6) // ph-skip-forward

  // Línea secundaria: artista + identidad del reproductor (si los hay).
  readonly property string artistLine: Media.artist !== "" ? (Media.identity !== "" ? Media.artist + " · " + Media.identity : Media.artist) : (Media.identity !== "" ? Media.identity : "")

  // Graves para el halo de la carátula y del play. Cava ya entrega el array
  // suavizado; aquí solo se mezclan las tres primeras bandas.
  readonly property real bass: {
    var s = Cava.smooth
    if (!s || s.length < 3) return 0
    return Math.min(1, (s[0] + s[1] + s[2]) / 1.8)
  }

  // El ratón sobre la tira de progreso resalta los tiempos y enciende el brillo.
  readonly property bool progressHot: progressHover.hovered || bar.dragging

  // ── Fondo: portada desenfocada ENCUADRADA + velos ─────────────────────────
  readonly property real artInset: 8
  Item {
    id: artFill
    anchors.fill: parent
    anchors.margins: root.artInset

    // Crossfade al cambiar de pista: la portada anterior se desvanece mientras
    // entra la nueva. Sin portada, el fondo base de la burbuja se queda limpio.
    property string shownArt: ""
    property string prevArt: ""
    property real swap: 1
    readonly property string wantArt: Media.artUrl
    onWantArtChanged: {
      if (artFill.shownArt === artFill.wantArt) return
      artFill.prevArt = artFill.shownArt
      artFill.shownArt = artFill.wantArt
      artFill.swap = 0
      artSwap.restart()
    }
    Component.onCompleted: artFill.shownArt = artFill.wantArt

    visible: artFill.shownArt !== "" || artFill.prevArt !== ""
    layer.enabled: true
    layer.effect: OpacityMask {
      maskSource: Rectangle {
        width: artFill.width
        height: artFill.height
        radius: Math.max(0, root.radius - root.artInset)
      }
    }

    NumberAnimation {
      id: artSwap
      target: artFill
      property: "swap"
      from: 0
      to: 1
      duration: 900
      easing.type: Easing.InOutCubic
      onFinished: artFill.prevArt = ""
    }

    Image {
      id: prevImg
      anchors.fill: parent
      visible: false
      source: artFill.prevArt
      fillMode: Image.PreserveAspectCrop
      sourceSize: Qt.size(128, 128)
      asynchronous: true
    }
    MultiEffect {
      anchors.fill: parent
      source: prevImg
      visible: artFill.prevArt !== "" && artFill.swap < 0.999
      opacity: 1 - artFill.swap
      blurEnabled: true
      blur: 1.0
      blurMax: 48
      saturation: 0.55
      autoPaddingEnabled: false
    }

    Image {
      id: nextImg
      anchors.fill: parent
      visible: false
      source: artFill.shownArt
      fillMode: Image.PreserveAspectCrop
      sourceSize: Qt.size(128, 128)
      asynchronous: true
    }
    MultiEffect {
      anchors.fill: parent
      source: nextImg
      opacity: artFill.swap
      blurEnabled: true
      blur: 1.0
      blurMax: 48
      saturation: 0.55
      autoPaddingEnabled: false
    }

    // Velo oscuro translúcido: la portada se intuye pero el contenido respira.
    // Con cristal el velo es más ligero: si tapa casi todo, el cristal no se ve.
    Rectangle {
      anchors.fill: parent
      color: Qt.alpha(Settings.background, Settings.glassActive ? 0.45 : 0.72)
    }
    // Oscurecido hacia la derecha, donde viven el título y el artista: la
    // portada se ve a la izquierda y el texto se lee sobre cualquier imagen.
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.45; color: Qt.alpha(Settings.background, 0.12) }
        GradientStop { position: 1.0; color: Qt.alpha(Settings.background, 0.55) }
      }
    }
    // Tinte sutil del acento, con más presencia hacia la zona de controles.
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.alpha(Settings.accent, 0.04) }
        GradientStop { position: 0.65; color: Qt.alpha(Settings.accent, 0.10) }
        GradientStop { position: 1.0; color: Qt.alpha(Settings.accent, 0.22) }
      }
    }
    // Oscurecido extra en la zona inferior (barra y controles).
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.55; color: "transparent" }
        GradientStop { position: 1.0; color: Qt.alpha(Qt.color("#000000"), 0.38) }
      }
    }
    // Brillo de cristal en el borde superior.
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop { position: 0.0; color: Qt.alpha(Settings.foreground, 0.07) }
        GradientStop { position: 0.22; color: "transparent" }
      }
    }
    // Borde interior sutil ENCUADRANDO la portada.
    Rectangle {
      anchors.fill: parent
      color: "transparent"
      radius: Math.max(0, root.radius - root.artInset)
      border.color: Qt.alpha(Settings.foreground, 0.10)
      border.width: 1
    }
  }

  // ── Cabecera: chip del reproductor (sin ✕; clic fuera o Escape cierran) ──
  Item {
    id: header
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    anchors.topMargin: 12
    height: 24

    Item {
      id: playerChip
      visible: Media.players.length > 1
      width: chipLabel.width + 38
      height: 24
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: chipBtn.containsMouse || root.selectorOpen ? Qt.alpha(Settings.accent, 0.20) : Qt.alpha(Settings.accent, 0.10)
        border.color: Qt.alpha(Settings.accent, 0.35)
        border.width: 1
        Behavior on color {
          ColorAnimation { duration: 120 }
        }
        Behavior on border.color {
          ColorAnimation { duration: 120 }
        }
      }
      Rectangle {
        width: 6
        height: 6
        radius: 3
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        color: Media.playing ? Settings.accent : Settings.muted
      }
      Text {
        id: chipLabel
        anchors.left: parent.left
        anchors.leftMargin: 20
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 110)
        elide: Text.ElideRight
        text: Media.identity !== "" ? Media.identity : Media.playerName
        font.pixelSize: 11
        font.weight: Font.DemiBold
        color: Settings.foreground
        textFormat: Text.PlainText
      }
      Text {
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: "▾"
        font.pixelSize: 9
        color: Settings.muted
        textFormat: Text.PlainText
        rotation: root.selectorOpen ? 180 : 0
        Behavior on rotation {
          NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
      }
      MouseArea {
        id: chipBtn
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.selectorOpen = !root.selectorOpen
      }
    }
  }

  // ── Héroe: carátula + fuente / título / artista + espectro ─────────────────
  Item {
    id: hero
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.topMargin: 40
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    height: 56
    visible: Media.available

    // Halo de la carátula: sombra del acento que crece con los graves.
    RectangularShadow {
      anchors.centerIn: artBox
      width: artBox.width
      height: artBox.height
      radius: artBox.radius
      blur: 22 + 16 * root.bass
      spread: 1 + 2 * root.bass
      color: Qt.alpha(Settings.accent, 0.18 + 0.32 * root.bass)
      opacity: Media.playing ? 1 : 0.35
      visible: Media.available
      Behavior on opacity {
        NumberAnimation { duration: 220 }
      }
    }

    Rectangle {
      id: artBox
      width: 54
      height: 54
      radius: width / 2
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      color: Qt.alpha(Settings.foreground, 0.06)
      border.color: Media.playing ? Qt.alpha(Settings.accent, 0.55) : Qt.alpha(Settings.foreground, 0.12)
      border.width: 1
      // Respiración muy leve con la música: no gira (el texto debe seguir
      // derecho), solo late un poco como el halo.
      scale: Media.playing ? 1 + 0.025 * root.bass : 1
      Behavior on scale {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
      }
      Behavior on border.color {
        ColorAnimation { duration: 160 }
      }

      Item {
        id: artMask
        anchors.fill: parent
        anchors.margins: 1.5
        visible: Media.artUrl !== ""
        layer.enabled: true
        layer.effect: OpacityMask {
          maskSource: Rectangle {
            width: artMask.width
            height: artMask.height
            radius: width / 2
          }
        }
        Image {
          anchors.fill: parent
          source: Media.artUrl
          fillMode: Image.PreserveAspectCrop
          sourceSize: Qt.size(108, 108)
          asynchronous: true
        }
      }
      Text {
        anchors.centerIn: parent
        text: Glyphs.music
        font.family: Theme.fontPhosphor
        font.pixelSize: 22
        color: Qt.alpha(Settings.foreground, 0.85)
        visible: Media.artUrl === ""
        textFormat: Text.PlainText
      }
      // Destello corto al cambiar de pista (la portada entra de golpe; esto
      // suaviza el cambio sin montar dos imágenes más en la miniatura).
      Rectangle {
        id: artFlash
        anchors.fill: parent
        radius: width / 2
        color: Settings.foreground
        opacity: 0
      }
      NumberAnimation {
        id: artFlashRun
        target: artFlash
        property: "opacity"
        from: 0.32
        to: 0
        duration: 480
        easing.type: Easing.OutCubic
      }
      Connections {
        target: Media
        function onArtUrlChanged() { artFlashRun.restart() }
      }
    }

    Column {
      anchors.left: artBox.right
      anchors.leftMargin: 12
      anchors.right: spectrum.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2

      // Fuente / reproductor en versalitas, como la cabecera de una ficha.
      Text {
        width: parent.width
        text: Media.identity
        visible: Media.identity !== ""
        elide: Text.ElideRight
        font.pixelSize: 9
        font.weight: Font.DemiBold
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
        color: Qt.alpha(Settings.accent, 0.85)
        textFormat: Text.PlainText
      }

      MarqueeText {
        width: parent.width
        height: 20
        text: Media.title !== "" ? Media.title : Media.artist
        color: Settings.foreground
        pixelSize: 15
        fontWeight: Font.DemiBold
        running: Media.expanded
      }

      Text {
        width: parent.width
        text: root.artistLine
        font.pixelSize: 11
        color: Settings.muted
        elide: Text.ElideRight
        visible: root.artistLine !== ""
        textFormat: Text.PlainText
      }
    }

    // Espectro en vivo (Cava). En pausa se queda como puntos.
    MediaSpectrum {
      id: spectrum
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 30
      height: 28
      tint: Settings.accent
      count: 6
      active: Media.expanded
      visible: Media.available
    }
  }

  // ── Progreso: la MISMA LevelBar del OSD / brillo / volumen / noche ────────
  Item {
    id: progressStrip
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: hero.bottom
    anchors.topMargin: 2
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    height: Theme.sliderThumbH
    visible: Media.available

    HoverHandler {
      id: progressHover
    }

    Text {
      id: elapsedText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      text: root.fmt(Math.round(bar.display / 100 * Media.lengthMs))
      font.pixelSize: 11
      color: root.progressHot ? Settings.foreground : Settings.muted
      textFormat: Text.PlainText
      Behavior on color {
        ColorAnimation { duration: 140 }
      }
    }
    Text {
      id: remainText
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      horizontalAlignment: Text.AlignRight
      text: "-" + root.fmt(Math.max(0, Math.round((100 - bar.display) / 100 * Media.lengthMs)))
      font.pixelSize: 11
      color: root.progressHot ? Settings.foreground : Settings.muted
      textFormat: Text.PlainText
      Behavior on color {
        ColorAnimation { duration: 140 }
      }
    }

    // Brillo bajo el tramo ya reproducido, solo al interactuar. Se dibuja con
    // la MISMA geometría que la pista activa de LevelBar (que arranca en 0 y
    // termina en `frac * travel`, no en `pad`) y se asoma justo debajo de la
    // pista, donde el resplandor no queda tapado por ella.
    Rectangle {
      id: seekGlow
      x: bar.x
      width: Math.max(0, bar.frac * bar.travel)
      anchors.verticalCenter: bar.verticalCenter
      anchors.verticalCenterOffset: Theme.sliderTrackH / 2 + 2
      height: 4
      radius: 2
      opacity: (root.progressHot && Media.lengthMs > 0) ? 0.50 : 0
      Behavior on opacity {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
      }
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Settings.accent }
        GradientStop { position: 1.0; color: Qt.lighter(Settings.accent, 1.4) }
      }
    }
    RectangularShadow {
      anchors.fill: seekGlow
      radius: 2
      blur: 10
      color: Qt.alpha(Settings.accent, 0.55)
      visible: seekGlow.opacity > 0.01
    }

    LevelBar {
      id: bar
      anchors.left: elapsedText.right
      anchors.right: remainText.left
      anchors.leftMargin: 8
      anchors.rightMargin: 8
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      value: Math.round(Media.progress * 100)
      barColor: Settings.accent
      interactive: Media.lengthMs > 0
      onChanged: v => {
        if (Media.lengthMs > 0)
          Media.seekTo(Math.round(v / 100 * Media.lengthMs));
      }
    }
  }

  // ── Controles centrados (Android 16) ───────────────────────────────────────
  Row {
    id: ctrlRow
    anchors.top: progressStrip.bottom
    anchors.topMargin: 4
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: 24
    visible: Media.available

    // Los botones laterales son más pequeños que el de play: se envuelven en
    // una celda de la misma altura para que la fila los centre en vertical
    // (un Row alinea sus hijos arriba, no al centro).
    Item {
      width: 30
      height: 46

      CircleButton {
        anchors.centerIn: parent
        diameter: 30
        glyph: root.skipBackGlyph
        glyphSize: 13
        grow: true
        growScale: 1.10
        onClicked: Media.previous()
      }
    }

    // Play/pausa con halo que late con los graves (el mismo gesto que el
    // "kicked" de la tarjeta de referencia, pero en Material).
    Item {
      width: 46
      height: 46

      Rectangle {
        anchors.centerIn: parent
        width: parent.width * (0.86 + 0.22 * root.bass)
        height: width
        radius: width / 2
        color: Qt.alpha(Settings.accent, 0.06 + 0.14 * root.bass)
        border.width: 1
        border.color: Qt.alpha(Settings.accent, 0.16 + 0.45 * root.bass)
        opacity: Media.playing ? 1 : 0.45
        Behavior on opacity {
          NumberAnimation { duration: 180 }
        }
      }

      CircleButton {
        anchors.centerIn: parent
        diameter: 36
        glyph: Media.playing ? Glyphs.pause : Glyphs.play
        glyphSize: 18
        tint: Settings.accent
        color: Settings.accent
        grow: true
        growScale: 1.08
        onClicked: Media.playPause()
      }
    }

    Item {
      width: 30
      height: 46

      CircleButton {
        anchors.centerIn: parent
        diameter: 30
        glyph: root.skipForwardGlyph
        glyphSize: 13
        grow: true
        growScale: 1.10
        onClicked: Media.next()
      }
    }
  }

  // ── Selector de reproductor (visible solo con >1) ──────────────────────────
  MouseArea {
    anchors.fill: parent
    z: 13
    visible: root.selectorOpen
    onClicked: root.selectorOpen = false
  }

  Rectangle {
    id: selectorPop
    z: 14
    visible: opacity > 0.01 && Media.players.length > 1
    opacity: root.selectorOpen ? 1 : 0
    x: 14
    width: 264
    radius: 16
    color: Qt.alpha(Settings.background, 0.97)
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
    clip: true
    scale: root.selectorOpen ? 1 : 0.98
    transformOrigin: Item.TopLeft
    Behavior on opacity {
      NumberAnimation { duration: 140 }
    }
    Behavior on scale {
      NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    readonly property int popH: Media.players.length * 40 + 12
    readonly property int popY: header.y + playerChip.y + playerChip.height + 6
    height: Math.min(popH, root.height - 24)
    y: (popY + height <= root.height) ? popY : Math.max(6, root.height - 6 - height)

    Column {
      anchors.top: parent.top
      anchors.topMargin: 6
      anchors.left: parent.left
      anchors.leftMargin: 6
      width: parent.width - 12
      spacing: 0

      Repeater {
        model: Media.players
        delegate: Item {
          required property var modelData
          readonly property bool active: modelData.player === Media.selectedPlayer
          width: parent.width
          height: 40

          Rectangle {
            anchors.fill: parent
            radius: 10
            color: parent.active ? Qt.alpha(Settings.accent, 0.18) : (rowHover.containsMouse ? Qt.alpha(Settings.foreground, 0.09) : "transparent")
            Behavior on color {
              ColorAnimation { duration: 120 }
            }
          }
          Column {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 34
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Text {
              width: parent.width
              text: modelData.identity
              font.pixelSize: 13
              font.weight: Font.DemiBold
              color: parent.parent.active ? Settings.accent : Settings.foreground
              elide: Text.ElideRight
              textFormat: Text.PlainText
            }
            Text {
              width: parent.width
              text: modelData.title
              font.pixelSize: 11
              color: Settings.muted
              elide: Text.ElideRight
              textFormat: Text.PlainText
              visible: modelData.title !== ""
            }
          }
          Rectangle {
            width: 7
            height: 7
            radius: 3.5
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            color: modelData.status === "playing" ? Settings.accent : (modelData.status === "paused" ? Qt.alpha(Settings.foreground, 0.5) : Settings.muted)
          }
          MouseArea {
            id: rowHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              Media.selectPlayer(modelData.player);
              root.selectorOpen = false;
            }
          }
        }
      }
    }
  }

  // ── Sin reproductor ─────────────────────────────────────────────────────────
  Column {
    anchors.centerIn: parent
    spacing: 10
    visible: !Media.available

    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      width: 48
      height: 48
      radius: 24
      color: Qt.alpha(Settings.accent, 0.10)
      border.color: Qt.alpha(Settings.accent, 0.25)
      border.width: 1
      Text {
        anchors.centerIn: parent
        text: Glyphs.music
        font.family: Theme.fontPhosphor
        font.pixelSize: 24
        color: Qt.alpha(Settings.foreground, 0.65)
        textFormat: Text.PlainText
      }
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Lang.tr("media.none")
      font.pixelSize: 12
      color: Settings.muted
      textFormat: Text.PlainText
    }
    TextButton {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Lang.tr("media.close")
      color: Settings.accent
      onClicked: Media.close()
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────
  function fmt(ms: int): string {
    var total = Math.max(0, Math.round(ms / 1000));
    var h = Math.floor(total / 3600);
    var m = Math.floor((total % 3600) / 60);
    var s = total % 60;
    var mm = m < 10 ? "0" + m : String(m);
    var ss = s < 10 ? "0" + s : String(s);
    return h > 0 ? h + ":" + mm + ":" + ss : mm + ":" + ss;
  }
}
