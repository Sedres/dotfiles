import QtQuick
import Qt5Compat.GraphicalEffects
import qs.services
import qs.components.island

// Tarjeta de medios de la pantalla de bloqueo: la misma figura que el
// MediaPanel del island (carátula con aro al reproducir, título/artista,
// barra de progreso y controles), reducida a una fila para que quepa en la
// caja central.
Item {
  id: root

  // Segunda línea: artista · reproductor, como en el MediaPanel.
  readonly property string artistLine: Media.artist !== ""
    ? (Media.identity !== "" ? Media.artist + " · " + Media.identity : Media.artist)
    : (Media.identity !== "" ? Media.identity : "")

  // ph-skip-back / ph-skip-forward (los mismos que MediaPanel).
  readonly property string skipBackGlyph: String.fromCodePoint(0xE5A4)
  readonly property string skipForwardGlyph: String.fromCodePoint(0xE5A6)

  // El alto cuenta con la barra de progreso a la MISMA altura que el resto del
  // sistema (`Theme.sliderThumbH`), no recortada a una tira fina.
  implicitHeight: 138 + (Theme.sliderThumbH - 16)
  visible: Media.available

  // ── Fondo de la tarjeta ────────────────────────────────────────────────────
  Rectangle {
    anchors.fill: parent
    radius: 18
    color: Qt.alpha(Settings.foreground, 0.05)
    border.color: Theme.silhouette(Settings.foreground)
    border.width: 1
  }

  // ── Carátula ───────────────────────────────────────────────────────────────
  Rectangle {
    id: artBox
    width: 42
    height: 42
    radius: 12
    anchors.left: parent.left
    anchors.leftMargin: 14
    anchors.top: parent.top
    anchors.topMargin: 13
    color: Qt.alpha(Settings.foreground, 0.06)
    border.color: Media.playing ? Qt.alpha(Settings.accent, 0.55) : Qt.alpha(Settings.foreground, 0.12)
    border.width: 1
    Behavior on border.color { ColorAnimation { duration: 160 } }

    Item {
      id: artMask
      anchors.fill: parent
      anchors.margins: 1
      visible: Media.artUrl !== ""
      layer.enabled: true
      layer.effect: OpacityMask {
        maskSource: Rectangle {
          width: artMask.width
          height: artMask.height
          radius: 11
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
      font.pixelSize: 18
      color: Qt.alpha(Settings.foreground, 0.85)
      visible: Media.artUrl === ""
      textFormat: Text.PlainText
    }
  }

  // ── Título / artista ───────────────────────────────────────────────────────
  Column {
    anchors.left: artBox.right
    anchors.leftMargin: 11
    anchors.right: parent.right
    anchors.rightMargin: 14
    anchors.top: parent.top
    anchors.topMargin: 16
    spacing: 3

    Text {
      width: parent.width
      text: Media.title
      font.pixelSize: 14
      font.weight: Font.DemiBold
      color: Settings.foreground
      elide: Text.ElideRight
      textFormat: Text.PlainText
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

  // ── Progreso: la MISMA LevelBar del resto de la shell ──────────────────────
  // A la MISMA altura que en el resto del sistema (`Theme.sliderThumbH`), no
  // recortada a una tira fina: la manija asoma igual que en los deslizadores del
  // panel, para que buscar en la pista se vea y se sienta como en ellos.
  Item {
    id: progressStrip
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: 14
    anchors.rightMargin: 14
    anchors.top: parent.top
    anchors.topMargin: 63
    height: Theme.sliderThumbH

    Text {
      id: elapsedText
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: 38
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

  // ── Controles ──────────────────────────────────────────────────────────────
  Row {
    id: controls
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 11
    spacing: 20

    CircleButton {
      diameter: 26
      glyph: root.skipBackGlyph
      glyphSize: 12
      onClicked: Media.previous()
    }
    CircleButton {
      diameter: 32
      glyph: Media.playing ? Glyphs.pause : Glyphs.play
      glyphSize: 17
      tint: Settings.accent
      color: Settings.accent
      onClicked: Media.playPause()
    }
    CircleButton {
      diameter: 26
      glyph: root.skipForwardGlyph
      glyphSize: 12
      onClicked: Media.next()
    }
  }

  // mm:ss / h:mm:ss (igual que MediaPanel).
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
