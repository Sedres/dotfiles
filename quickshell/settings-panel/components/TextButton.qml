import QtQuick
import qs.services

// Botón de texto de Material, con las tres variantes que hacen falta en un pie
// de panel de ajustes.
//
// Antes todos los botones eran la misma píldora con borde de acento, y los tres
// del pie —"Releer", "Abrir carpeta", "Deshacer"— quedaban igual de fuertes.
// Con el acento en la tinta, un botón de texto y el que de verdad aplica un
// cambio se ven igual, y en un pie donde "todo se guarda solo" eso confunde:
// parece que hay que darle a "Deshacer" para que el cambio cuente.
//
//   text    solo la tinta. Para lo que no aplica nada.
//   tonal    relleno suave de acento. Para lo secundario.
//   filled   relleno de acento plein. Para lo único que aplica cambios.
//
// La jerarquía la pone el `variant` de quien llama, no un número escrito a mano
// en el color.
Item {
  id: root

  signal clicked()
  property string text: ""
  property color color: Theme.accent
  property bool enabled: true
  property string variant: "text"

  // Sin `hint` ni globo. Antes cada botón llevaba un texto largo al pasar el
  // ratón —«vuelve a leer los archivos y da por buena la foto de valores…»— que
  // salía con el estilo por defecto de Qt: una caja gris con la fuente del
  // sistema, que no encaja con nada del panel y encima tapaba la fila de al
  // lado. Lo que esos textos decían se dice ahora en el sitio: la línea de
  // estado del pie («Los cambios se guardan solos») y el propio rótulo del
  // botón, que ya dice qué hace («Deshacer 3»).
  readonly property bool filled: variant === "filled"
  readonly property bool tonal: variant === "tonal"

  implicitWidth: label.implicitWidth + 32
  implicitHeight: 40

  Behavior on opacity { NumberAnimation { duration: Theme.motionShort } }

  Rectangle {
    anchors.fill: parent
    radius: Theme.pill(height)
    // Deshabilitado NO es «el mismo botón más transparente». Un relleno de
    // acento al 38% sobre negro sale casi negro, y un botón deshabilitado que
    // no se ve no es un botón deshabilitado: parece que no hay ninguno. Lo que
    // hace Material es cambiar el COLOR del contenedor, no su transparencia: un
    // `onSurface` al 12% en vez del acento, que se ve gris y se lee «apagado».
    color: {
      if (!root.enabled) return Theme.surface(Theme.sBase)
      if (root.filled) return area.pressed ? Qt.darker(Theme.accent, 1.15)
                            : area.containsMouse ? Qt.lighter(Theme.accent, 1.08)
                            : Theme.accent
      if (root.tonal) return area.containsMouse ? Theme.accentMild
                                               : Theme.accentSoft
      return area.containsMouse ? Theme.surface(Theme.sBase) : "transparent"
    }
    // Solo la variante «outlined» —que este componente no usa— lleva borde. La
    // «text» no: su delineado es el propio texto, y ponerle un contorno lo
    // convierte en un botón normal con el disfraz de etiqueta, que es
    // justo lo que la variante existe para no ser. En reposo se queda solo con
    // la tinta y se llena al pasar el ratón.
    border.color: "transparent"
    border.width: Theme.hairline
    Behavior on color { ColorAnimation { duration: Theme.motionShort } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionShort } }
  }

  Text {
    id: label
    anchors.centerIn: parent
    // El texto se ajusta a la píldora y se corta por el final si no cabe. Antes
    // tomaba su ancho natural y, con un rótulo largo en una columna estrecha, se
    // salía de la píldora por los dos lados. Con el ancho atado al padre el botón
    // ya no puede sobrepasar su caja, que es la norma del panel; y el corte solo
    // se ve si de verdad no cabe.
    width: Math.min(implicitWidth, Math.max(0, parent.width - 24))
    horizontalAlignment: Text.AlignHCenter
    elide: Text.ElideRight
    text: root.text
    color: {
      if (!root.enabled) return Qt.alpha(Theme.muted, 0.45)
      return root.filled ? Theme.onAccent : root.color
    }
    font.pixelSize: Theme.tLabelL
    font.weight: Font.DemiBold
    textFormat: Text.PlainText
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    enabled: root.enabled
    cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: root.clicked()
  }
}
