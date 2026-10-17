import QtQuick
import QtQuick.Window
import QtQuick.Effects

// El fondo: EXACTAMENTE la receta de la pantalla de bloqueo de la shell.
//
//   · la foto, recortada a llenar y decodificada al tamaño que se ve (una de
//     8192×4560 a pantalla completa son ~140 MB de textura que aquí no sirven);
//   · `MultiEffect` desenfocándola (blur 64, el que usa el lock);
//   · un velo oscuro suave encima, para que el panel NEGRO y su filo contrasten
//     sin que el fondo desaparezca (el del lock es 0.22).
//
// El velo va DENTRO de la capa desenfocada, con la foto: así la capa es opaca de
// borde a borde y el desenfoque no deja las esquinas transparentes.
Item {
    id: root

    Theme { id: theme }

    // Tinte de respaldo: cubre el primer fotograma y el caso de no haber foto.
    // Es el mismo truco del lock (el acento muy oscurecido).
    Rectangle {
        anchors.fill: parent
        visible: theme.wallpaperUrl === ""
        color: { var a = theme.accent; return Qt.darker(a, 8) }
    }

    Item {
        id: blurred
        anchors.fill: parent
        // Con `blur = 0` no se activa la capa: la foto se pinta nítida. Se deja
        // como interruptor porque el desenfoque es caro y en un equipo sin GPU
        // (o en una previsualización por software) conviene poder apagarlo.
        layer.enabled: theme.wallpaperUrl !== "" && theme.blur > 0
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: theme.blur
            blurMultiplier: 1
        }

        Image {
            anchors.fill: parent
            source: theme.wallpaperUrl
            fillMode: theme.wallpaperCrop ? Image.PreserveAspectCrop : Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
            sourceSize.width: Math.max(1, Math.ceil(width * Screen.devicePixelRatio))
            sourceSize.height: Math.max(1, Math.ceil(height * Screen.devicePixelRatio))
        }

        // El velo. Mismo tinte y misma fuerza que el del lock (0.22).
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.03, 0.02, 0.05, theme.veil / 100)
        }
    }
}
