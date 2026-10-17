import QtQuick
import Qt5Compat.GraphicalEffects
import qs.services

// Panel del reproductor (contenido expandido de la burbuja de medios),
// alineado con el lenguaje del resto del shell (Material You / Android 16):
//  - Cabecera: chip del reproductor activo (selector si hay >1, pill con tinte
//    accent y borde — el MISMO idioma que el chip de perfil de rendimiento en
//    la hoja "Rendimiento"). Sin ✕: se cierra con clic fuera (PanelCatcher) o
//    Escape (MediaBubble).
//  - Héroe: carátula circular con aro accent al reproducir y el texto al lado
//    (título 14 DemiBold / artista·app 11 muted), como los héroes del panel.
//  - Progreso: la MISMA LevelBar compartida del OSD/brillo/volumen/noche —
//    track fino de 6 px, relleno accent, manija rectangular 8×22 con glow al
//    arrastrar, y seek EN VIVO (igual que los sliders del panel).
//  - Controles centrados: anterior / play‑pausa (accent) / siguiente.
//  - Fondo: portada desenfocada de forma artística (blur barato sin
//    dependencias) ENCUADRADA con un margen (`artInset`) sobre el fondo base
//    de la burbuja, con velo oscuro y tinte del acento — el mismo patrón que
//    el disco en reposo (borde + miniatura dentro), así el borde de la burbuja
//    pequeña se mantiene visible durante la expansión.
//  - Sin reproductor (Media.available=false): aviso + botón cerrar.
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

  // El panel entero se recorta DE VERDAD a ese radio: `clip` de Rectangle
  // recorta al cuadrado (las esquinas de la portada desenfocada y los velos se
  // verían cuadradas fuera del radio). Con OpacityMask sí se redondea.
  layer.enabled: true
  layer.effect: OpacityMask {
    maskSource: Rectangle {
      width: root.width
      height: root.height
      radius: root.radius
    }
  }

  // ── Glifos Phosphor-Bold ───────────────────────────────────────────────────
  // play/pausa y música viven en Glyphs (los usan tres paneles); skip-back y
  // skip-forward son de este panel y se quedan aquí.
  readonly property string skipBackGlyph: String.fromCodePoint(0xE5A4)    // ph-skip-back
  readonly property string skipForwardGlyph: String.fromCodePoint(0xE5A6) // ph-skip-forward

  // Línea secundaria: artista + identidad del reproductor (si los hay).
  readonly property string artistLine: Media.artist !== "" ? (Media.identity !== "" ? Media.artist + " · " + Media.identity : Media.artist) : (Media.identity !== "" ? Media.identity : "")

  // ── Fondo: portada desenfocada ENCUADRADA + velos ─────────────────────────
  // La portada NO llega al borde del panel: vive dentro de `artFill`, un
  // marco inseteado `artInset` px sobre el fondo base de la burbuja (el
  // Rectangle `shell` de MediaBubble, con su borde). Así la expansión es
  // continua con el reposo: como el disco pequeño (borde + miniatura dentro),
  // el panel grande conserva su fondo y borde visibles alrededor de la
  // portada. El marco se recorta a un radio paralelo al del panel
  // (root.radius - inset) para que siga el morph sin separarse.
  //
  // Desenfoque "artístico" barato: la imagen se decodifica a 40×40 y se
  // reescala al marco con suavizado (smooth) → manchas de color suaves
  // (cuanto menor el sourceSize, más fuerte el blur), sin imports extra.
  readonly property real artInset: 8
  Item {
    id: artFill
    anchors.fill: parent
    anchors.margins: root.artInset
    visible: Media.artUrl !== ""       // sin portada: fondo base limpio
    layer.enabled: true
    layer.effect: OpacityMask {
      maskSource: Rectangle {
        width: artFill.width
        height: artFill.height
        radius: Math.max(0, root.radius - root.artInset)
      }
    }

    Image {
      id: artBg
      anchors.fill: parent
      source: Media.artUrl
      fillMode: Image.PreserveAspectCrop
      sourceSize: Qt.size(40, 40)
      smooth: true
      asynchronous: true
    }
    // Velo oscuro translúcido: la portada se intuye pero el contenido respira.
    Rectangle {
      anchors.fill: parent
      color: Qt.alpha(Settings.background, 0.76)
    }
    // Tinte sutil del acento para dar color y que el texto se lea bien sobre
    // cualquier portada (más presencia hacia la zona de controles).
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop {
          position: 0.0
          color: Qt.alpha(Settings.accent, 0.05)
        }
        GradientStop {
          position: 0.65
          color: Qt.alpha(Settings.accent, 0.12)
        }
        GradientStop {
          position: 1.0
          color: Qt.alpha(Settings.accent, 0.28)
        }
      }
    }
    // Oscurecido extra en la zona inferior (barra y controles).
    Rectangle {
      anchors.fill: parent
      gradient: Gradient {
        GradientStop {
          position: 0.0
          color: "transparent"
        }
        GradientStop {
          position: 0.5
          color: "transparent"
        }
        GradientStop {
          position: 1.0
          color: Qt.alpha(Qt.color("#000000"), 0.40)
        }
      }
    }
    // Borde interior sutil ENCUADRANDO la portada (antes llegaba al borde
    // del panel; ahora marca el marco de la portada, dentro del margen).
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

    // Chip del reproductor activo (selector si hay más de uno): pill con
    // tinte accent y borde, punto de estado y caret que baja el desplegable.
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
          ColorAnimation {
            duration: 120
          }
        }
        Behavior on border.color {
          ColorAnimation {
            duration: 120
          }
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
      }
      MouseArea {
        id: chipBtn
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.selectorOpen = !root.selectorOpen
      }
    }

    // Sin ✕: se cierra con clic fuera (PanelCatcher) o Escape (MediaBubble).
  }

  // ── Héroe: carátula circular + título/artista ──────────────────────────────
  Item {
    id: hero
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.topMargin: 40
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    height: 46
    visible: Media.available

    // Carátula circular con aro accent al reproducir (como los héroes del
    // panel de ajustes: burbuja con borde de estado).
    Rectangle {
      id: artBox
      width: 46
      height: 46
      radius: width / 2
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      color: Qt.alpha(Settings.foreground, 0.06)
      border.color: Media.playing ? Qt.alpha(Settings.accent, 0.55) : Qt.alpha(Settings.foreground, 0.12)
      border.width: 1
      Behavior on border.color {
        ColorAnimation {
          duration: 160
        }
      }

      // Portada recortada a círculo de verdad (OpacityMask — `clip` recorta
      // al cuadrado).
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
          asynchronous: true
        }
      }
      Text {
        anchors.centerIn: parent
        text: Glyphs.music
        font.family: Theme.fontPhosphor
        font.pixelSize: 20
        color: Qt.alpha(Settings.foreground, 0.85)
        visible: Media.artUrl === ""
        textFormat: Text.PlainText
      }
    }

    Column {
      anchors.left: artBox.right
      anchors.leftMargin: 12
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: 3

      Text {
        width: parent.width
        text: Media.title
        font.pixelSize: 14
        font.weight: Font.DemiBold
        color: Settings.foreground
        elide: Text.ElideRight
        textFormat: Text.PlainText
        // Sombra suave para que el título se lea sobre la portada borrosa.
        layer.enabled: true
        layer.effect: DropShadow {
          radius: 10
          samples: 20
          color: Qt.rgba(0, 0, 0, 0.5)
          horizontalOffset: 0
          verticalOffset: 1
        }
      }
      Text {
        width: parent.width
        text: root.artistLine
        font.pixelSize: 11
        color: Settings.muted
        elide: Text.ElideRight
        textFormat: Text.PlainText
        visible: root.artistLine !== ""
        layer.enabled: true
        layer.effect: DropShadow {
          radius: 8
          samples: 16
          color: Qt.rgba(0, 0, 0, 0.45)
          horizontalOffset: 0
          verticalOffset: 1
        }
      }
    }
  }

  // ── Progreso: la MISMA LevelBar del OSD / brillo / volumen / noche ────────
  // A la MISMA altura que en el resto del sistema (`Theme.sliderThumbH`), no
  // recortada a una tira fina: la manija asoma igual que en los deslizadores del
  // panel, para que buscar en la pista se vea y se sienta como en ellos. El
  // seek es EN VIVO —changed() durante el arrastre—.
  Item {
    id: progressStrip
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: hero.bottom
    anchors.topMargin: 4
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    height: Theme.sliderThumbH
    visible: Media.available

    Text {
      id: elapsedText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      // Sigue al dedo mientras se arrastra (bar.display) y a la reproducción
      // si no, igual que el % de los sliders del panel.
      text: root.fmt(Math.round(bar.display / 100 * Media.lengthMs))
      font.pixelSize: 11
      color: Settings.muted
      textFormat: Text.PlainText
    }
    Text {
      id: remainText
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: 38
      horizontalAlignment: Text.AlignRight
      text: "-" + root.fmt(Math.max(0, Math.round((100 - bar.display) / 100 * Media.lengthMs)))
      font.pixelSize: 11
      color: Settings.muted
      textFormat: Text.PlainText
    }

    LevelBar {
      id: bar
      anchors.left: elapsedText.right
      anchors.right: remainText.left
      anchors.leftMargin: 8
      anchors.rightMargin: 8
      // Se estira a la tira en vez de medir su alto natural: la tira ya tiene
      // el alto que le corresponde en su panel, y así la barra no lo decide.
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
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: progressStrip.bottom
    anchors.topMargin: 6
    spacing: 26
    visible: Media.available

    CircleButton {
      diameter: 28
      glyph: root.skipBackGlyph
      glyphSize: 13
      onClicked: Media.previous()
    }
    CircleButton {
      diameter: 34
      glyph: Media.playing ? Glyphs.pause : Glyphs.play
      glyphSize: 18
      tint: Settings.accent
      color: Settings.accent
      onClicked: Media.playPause()
    }
    CircleButton {
      diameter: 28
      glyph: root.skipForwardGlyph
      glyphSize: 13
      onClicked: Media.next()
    }
  }

  // ── Selector de reproductor (visible solo con >1) ──────────────────────────
  // Fondo modal: con el desplegable abierto, un clic dentro del panel lo
  // cierra (el desplegable va por encima: z 14 vs 13).
  MouseArea {
    anchors.fill: parent
    z: 13
    visible: root.selectorOpen
    onClicked: root.selectorOpen = false
  }

  // Desplegable con todos los reproductores MPRIS activos.
  Rectangle {
    id: selectorPop
    z: 14
    visible: root.selectorOpen && Media.players.length > 1
    x: 14
    width: 264
    radius: 16
    color: Qt.alpha(Settings.background, 0.97)
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
    clip: true

    readonly property int popH: Media.players.length * 40 + 12
    height: Math.min(popH, root.height - 24)
    y: (playerChip.y + playerChip.height + 6 + height <= root.height) ? playerChip.y + playerChip.height + 6 : Math.max(6, root.height - 6 - height)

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
              ColorAnimation {
                duration: 120
              }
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
    spacing: 12
    visible: !Media.available

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Glyphs.music
      font.family: Theme.fontPhosphor
      font.pixelSize: 28
      color: Qt.alpha(Settings.foreground, 0.45)
      textFormat: Text.PlainText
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
